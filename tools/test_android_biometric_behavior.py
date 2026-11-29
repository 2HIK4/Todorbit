#!/usr/bin/env python3
"""Behavioral regression tests for Android biometric authentication state machine.

Tests session lifecycle, monotonic session IDs, supersession, cancellation,
and backgrounding behavior modeling MainActivity.kt and BiometricSessionValidator.kt.
"""

from __future__ import annotations

import unittest
from pathlib import Path
from typing import Any, Optional


class MockMethodChannelResult:
    """Simulates Flutter MethodChannel.Result callback."""

    def __init__(self) -> None:
        self.resolved = False
        self.success_value: Optional[Any] = None
        self.error_code: Optional[str] = None
        self.call_count = 0

    def success(self, value: Any) -> None:
        self.call_count += 1
        if not self.resolved:
            self.resolved = True
            self.success_value = value

    def error(self, code: str, message: Optional[str] = None, details: Any = None) -> None:
        self.call_count += 1
        if not self.resolved:
            self.resolved = True
            self.error_code = code


class MockCancellationSignal:
    """Simulates android.os.CancellationSignal."""

    def __init__(self) -> None:
        self.is_canceled = False
        self.cancel_count = 0

    def cancel(self) -> None:
        self.cancel_count += 1
        self.is_canceled = True


class SimulatedBiometricHost:
    """Simulates MainActivity.kt biometric authentication state machine."""

    def __init__(self) -> None:
        self.activity_visible = False
        self.biometric_cancellation: Optional[MockCancellationSignal] = None
        self.active_auth_result: Optional[MockMethodChannelResult] = None
        self.current_auth_session_id = 0

    def on_start(self) -> None:
        self.activity_visible = True

    def on_stop(self) -> None:
        self.activity_visible = False
        if self.biometric_cancellation is not None:
            self.biometric_cancellation.cancel()
            self.biometric_cancellation = None
        if self.active_auth_result is not None:
            old = self.active_auth_result
            self.active_auth_result = None
            try:
                old.success(False)
            except Exception:
                pass

    def on_pause(self) -> None:
        if self.biometric_cancellation is not None:
            self.biometric_cancellation.cancel()
            self.biometric_cancellation = None
        if self.active_auth_result is not None:
            old = self.active_auth_result
            self.active_auth_result = None
            try:
                old.success(False)
            except Exception:
                pass

    def on_destroy(self) -> None:
        self.on_pause()

    def authenticate(self, result: MockMethodChannelResult) -> tuple[int, MockCancellationSignal]:
        if not self.activity_visible:
            result.success(False)
            return (0, MockCancellationSignal())

        # Cancel and cleanly dismiss any superseded authentication session
        if self.biometric_cancellation is not None:
            self.biometric_cancellation.cancel()
            self.biometric_cancellation = None
        if self.active_auth_result is not None:
            old = self.active_auth_result
            self.active_auth_result = None
            try:
                old.success(False)
            except Exception:
                pass

        self.current_auth_session_id += 1
        session_id = self.current_auth_session_id
        signal = MockCancellationSignal()
        self.biometric_cancellation = signal
        self.active_auth_result = result
        answered = False

        def finish_auth(success: bool) -> None:
            nonlocal answered
            if answered:
                return
            answered = True
            if self.biometric_cancellation is signal:
                self.biometric_cancellation = None
            if self.active_auth_result is result:
                self.active_auth_result = None
            try:
                result.success(success)
            except Exception:
                pass

        # Expose callback handlers bound to this exact session
        def on_authentication_succeeded() -> None:
            is_current = (
                (session_id == self.current_auth_session_id)
                and (self.biometric_cancellation is signal)
                and (not signal.is_canceled)
                and self.activity_visible
            )
            finish_auth(is_current)

        def on_authentication_error() -> None:
            finish_auth(False)

        # Store callbacks on signal for test simulation
        setattr(signal, "trigger_succeeded", on_authentication_succeeded)
        setattr(signal, "trigger_error", on_authentication_error)
        return (session_id, signal)


class AndroidBiometricBehaviorTests(unittest.TestCase):
    def test_active_visible_session_succeeds(self):
        host = SimulatedBiometricHost()
        host.on_start()
        res = MockMethodChannelResult()
        _, signal = host.authenticate(res)
        getattr(signal, "trigger_succeeded")()
        self.assertTrue(res.resolved)
        self.assertEqual(res.success_value, True)

    def test_rejected_when_activity_not_visible(self):
        host = SimulatedBiometricHost()
        # Activity visible is False by default
        res = MockMethodChannelResult()
        session_id, _ = host.authenticate(res)
        self.assertEqual(session_id, 0)
        self.assertTrue(res.resolved)
        self.assertEqual(res.success_value, False)

    def test_supersession_cancels_previous_session_and_settles_with_false(self):
        host = SimulatedBiometricHost()
        host.on_start()
        res1 = MockMethodChannelResult()
        id1, sig1 = host.authenticate(res1)
        self.assertEqual(id1, 1)
        self.assertFalse(res1.resolved)

        res2 = MockMethodChannelResult()
        id2, sig2 = host.authenticate(res2)
        self.assertEqual(id2, 2)
        # res1 must immediately resolve to False upon supersession
        self.assertTrue(res1.resolved)
        self.assertEqual(res1.success_value, False)
        self.assertTrue(sig1.is_canceled)
        self.assertFalse(res2.resolved)

        # res2 completes successfully
        getattr(sig2, "trigger_succeeded")()
        self.assertTrue(res2.resolved)
        self.assertEqual(res2.success_value, True)

    def test_stale_callback_from_superseded_session_cannot_unlock(self):
        host = SimulatedBiometricHost()
        host.on_start()
        res1 = MockMethodChannelResult()
        _, sig1 = host.authenticate(res1)

        res2 = MockMethodChannelResult()
        _, sig2 = host.authenticate(res2)

        # Delayed callback from session 1 arrives now
        getattr(sig1, "trigger_succeeded")()
        # Session 1 remains False, session 2 is still pending
        self.assertEqual(res1.success_value, False)
        self.assertFalse(res2.resolved)

        # Session 2 succeeds
        getattr(sig2, "trigger_succeeded")()
        self.assertEqual(res2.success_value, True)

    def test_canceled_signal_callback_is_rejected(self):
        host = SimulatedBiometricHost()
        host.on_start()
        res = MockMethodChannelResult()
        _, sig = host.authenticate(res)
        # User or hardware cancels
        sig.cancel()
        getattr(sig, "trigger_succeeded")()
        self.assertTrue(res.resolved)
        self.assertEqual(res.success_value, False)

    def test_on_pause_and_on_stop_cancel_pending_auth(self):
        host = SimulatedBiometricHost()
        host.on_start()
        res = MockMethodChannelResult()
        _, sig = host.authenticate(res)
        self.assertFalse(res.resolved)

        # Lifecycle interruption: on_pause
        host.on_pause()
        self.assertTrue(res.resolved)
        self.assertEqual(res.success_value, False)
        self.assertTrue(sig.is_canceled)

        # Any delayed callback firing while stopped resolves False
        getattr(sig, "trigger_succeeded")()
        # Must not have overwritten False with True
        self.assertEqual(res.success_value, False)

    def test_idempotent_single_resolution(self):
        host = SimulatedBiometricHost()
        host.on_start()
        res = MockMethodChannelResult()
        _, sig = host.authenticate(res)
        getattr(sig, "trigger_succeeded")()
        self.assertEqual(res.call_count, 1)

        # Duplicate callback attempt
        getattr(sig, "trigger_error")()
        self.assertEqual(res.call_count, 1)
        self.assertEqual(res.success_value, True)

    def test_source_contains_biometric_validator_contract(self):
        source_path = Path(__file__).resolve().parents[1] / "android" / "app" / "src" / "main" / "kotlin" / "io" / "github" / "hik4" / "todorbit" / "MainActivity.kt"
        self.assertTrue(source_path.exists())
        text = source_path.read_text(encoding="utf-8")
        self.assertIn("BiometricSessionValidator.isValidSession", text)
        self.assertIn("currentAuthSessionId", text)
        self.assertIn("biometricCancellation?.cancel()", text)
        self.assertIn("activityVisible", text)


if __name__ == "__main__":
    unittest.main()
