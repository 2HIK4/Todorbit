package io.github.hik4.todorbit

/**
 * Validates biometric authentication callback state against session lifecycle invariants.
 *
 * Enforces strict runtime checks to prevent authentication bypasses:
 * 1. Monotonic session ID matching (rejects superseded or stale callbacks).
 * 2. Active CancellationSignal identity (rejects signals from previous sessions).
 * 3. Signal cancellation status (rejects callbacks if cancellation was triggered).
 * 4. Activity visibility (rejects callbacks arriving while backgrounded/paused).
 */
object BiometricSessionValidator {
    fun isValidSession(
        callbackSessionId: Long,
        currentSessionId: Long,
        signalMatches: Boolean,
        isCanceled: Boolean,
        activityVisible: Boolean
    ): Boolean {
        return (callbackSessionId == currentSessionId) &&
            signalMatches &&
            !isCanceled &&
            activityVisible
    }
}
