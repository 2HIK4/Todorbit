package io.github.hik4.todorbit

import org.junit.Assert.*
import org.junit.Test

/**
 * Runtime behavioral tests for Android biometric authentication session validation.
 * Exercises callback verification under active, superseded, cancelled, and backgrounded states.
 */
class BiometricSessionBehaviorTest {
    @Test
    fun activeVisibleSessionSucceeds() {
        assertTrue(
            "Valid active session when visible must be accepted",
            BiometricSessionValidator.isValidSession(
                callbackSessionId = 42L,
                currentSessionId = 42L,
                signalMatches = true,
                isCanceled = false,
                activityVisible = true
            )
        )
    }

    @Test
    fun supersededSessionIsRejected() {
        assertFalse(
            "Stale callback from superseded session (id=41 while current=42) must be rejected",
            BiometricSessionValidator.isValidSession(
                callbackSessionId = 41L,
                currentSessionId = 42L,
                signalMatches = true,
                isCanceled = false,
                activityVisible = true
            )
        )
    }

    @Test
    fun mismatchedSignalIsRejected() {
        assertFalse(
            "Callback referencing a replaced or unassociated signal must be rejected",
            BiometricSessionValidator.isValidSession(
                callbackSessionId = 42L,
                currentSessionId = 42L,
                signalMatches = false,
                isCanceled = false,
                activityVisible = true
            )
        )
    }

    @Test
    fun canceledSignalIsRejected() {
        assertFalse(
            "Callback arriving after cancellation signal was tripped must be rejected",
            BiometricSessionValidator.isValidSession(
                callbackSessionId = 42L,
                currentSessionId = 42L,
                signalMatches = true,
                isCanceled = true,
                activityVisible = true
            )
        )
    }

    @Test
    fun backgroundedOrPausedSessionIsRejected() {
        assertFalse(
            "Callback arriving when activity is paused or backgrounded must be rejected",
            BiometricSessionValidator.isValidSession(
                callbackSessionId = 42L,
                currentSessionId = 42L,
                signalMatches = true,
                isCanceled = false,
                activityVisible = false
            )
        )
    }

    @Test
    fun compoundFailureStateIsRejected() {
        assertFalse(
            "Stale, canceled, and invisible callback must be rejected",
            BiometricSessionValidator.isValidSession(
                callbackSessionId = 1L,
                currentSessionId = 2L,
                signalMatches = false,
                isCanceled = true,
                activityVisible = false
            )
        )
    }
}
