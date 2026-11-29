# Proposal: Android App Lock & Biometric Authentication Architecture

**Document ID**: PROP-SEC-2026-01  
**Status**: Proposal / Accepted Limitation Documented  
**Scope**: Android BiometricPrompt, Keystore CryptoObject, UI Privacy vs Cryptographic Storage  
**Affects**: `android/app/src/main/kotlin/io/github/hik4/todorbit/MainActivity.kt`, `lib/app/privacy_manager.dart`

---

## 1. Context and Objective

[CodeQL alert #4](https://github.com/2HIK4/Todorbit/security/code-scanning/4)
is open at Medium severity on Experimental in `MainActivity.kt`, confirmed
through GitHub and by the owner on 2026-11-29. This corrects the earlier report
of zero open Experimental alerts. Track the finding under PROP-SEC-2026-01.

Static analysis with GitHub CodeQL flags the invocation of Android's `BiometricPrompt.authenticate(...)` without a `BiometricPrompt.CryptoObject` as alert `java/android/insecure-local-authentication`.

CodeQL's security rationale states:
> *"Using local biometric authentication without a cryptographic object means that an attacker who can alter the code or runtime environment of the application can bypass the authentication check."*

This document provides a technical security evaluation of this finding against Todorbit's documented App Lock architecture, examines the risks and trade-offs of introducing Android Keystore `CryptoObject` binding, documents the accepted security boundary for current releases, and outlines a comprehensive architectural proposal for owner review before any cryptographic storage migration is initiated.

---

## 2. Todorbit App Lock Threat Model

Todorbit's App Lock feature is explicitly documented across `docs/RELEASE.md`, `docs/PRIVACY.md`, and `docs/ANDROID.md` as a **UI privacy gate**, not storage encryption at rest:

1. **Purpose**:
   - Protects the user's immediate visual task data and editor screens from casual observation or shoulder surfing when the device is momentarily handed to someone else or left unlocked.
   - Locks the user interface after a configured inactivity timeout or when returning from a background lifecycle transition.
   - Suppresses task details in notifications and native widgets while locked.

2. **Underlying Data Storage**:
   - The user's active database (`planner.db`, SQLite schema 29) is stored in the app's internal sandbox (`/data/data/io.github.hik4.todorbit/databases/planner.db`).
   - SQLite file protection relies on Android OS File-Based Encryption (FBE) under `Credential Encrypted` (CE) storage.
   - The database engine (`sqlite3` / Drift) operates directly against the local filesystem.

3. **Remote Sync & Backup Encryption**:
   - Todorbit's private cloud synchronization and backup export subsystems use independent cryptographic protection: Argon2id / PBKDF2-HMAC-SHA256 key derivation with AES-256-GCM authenticated encryption.
   - Sync keys and recovery proofs are managed independently of device biometrics.

---

## 3. Analysis of `CryptoObject` Implementation

In standard Android security guidelines, `BiometricPrompt` can be passed a `CryptoObject` wrapping an Android Keystore `Cipher`, `Signature`, or `Mac` initialized with a key configured via `KeyGenParameterSpec.Builder.setUserAuthenticationRequired(true)`.

When evaluating this mechanism for Todorbit:

### 3.1. The "Security Theater" Risk
If a `CryptoObject` is introduced without full database encryption:
- The Keystore key would only encrypt an ephemeral unlock token in memory.
- However, the underlying SQLite database file `planner.db` remains unencrypted in the app sandbox.
- Any attacker capable of runtime hooking (e.g., Frida / Xposed on a rooted device) or memory inspection can directly access the SQLite database file or hook Flutter's in-memory `PrivacyManager.locked = false` flag.
- Therefore, wrapping an arbitrary Keystore cipher without encrypting the persistent database would satisfy the static analyzer while providing zero actual security improvement against the threat model CodeQL aims to mitigate.

### 3.2. User Lockout & Biometric Invalidation
- Android Keystore keys generated with `setUserAuthenticationRequired(true)` are permanently invalidated by the Android Keystore subsystem whenever the user enrolls a new biometric credential (e.g., adding a new fingerprint) or removes one (`KeyPermanentlyInvalidatedException`).
- If app unlock relies strictly on this cryptographic key, any change in system biometric enrollment renders the app unopenable unless a robust recovery fallback exists.

### 3.3. Device Credential (PIN / Pattern / Password) Fallback
- Todorbit configures `BiometricPrompt` with `BIOMETRIC_STRONG or DEVICE_CREDENTIAL` to allow users without fingerprint sensors, or those experiencing biometric recognition failures, to unlock with their device screen lock.
- On Android 9 (API 28) and Android 10 (API 29), `BiometricPrompt` does not support `DEVICE_CREDENTIAL` when a `CryptoObject` is passed (it throws an `IllegalArgumentException`).
- On Android 11+ (API 30+), `CryptoObject` with `DEVICE_CREDENTIAL` requires distinct Keystore authentication parameters (`AUTH_BIOMETRIC_STRONG | AUTH_DEVICE_CREDENTIAL`) with specific timeout constraints.

### 3.4. Background Services and Widget Synchronization
- Background alarm dispatchers (`AlarmDelivery`), desktop/mobile companion sync, and notification managers need to read pending tasks when reminders fire.
- A database locked behind hardware Keystore authentication cannot be accessed by background workers when the user is not actively interacting with the device.

---

## 4. Focused Hardening Implemented

Rather than introducing artificial cryptographic wrapping or fake suppressions, the following focused, non-breaking safety improvements have been applied to `MainActivity.kt`:

1. **Lifecycle-Aware Cancellation**:
   - `MainActivity.kt` now maintains an explicit `biometricCancellation: CancellationSignal?`.
   - In `onPause()` and `onDestroy()`, any active biometric authentication prompt is cancelled immediately.
   - Prevents dangling dialogs, memory leaks, and post-destruction callbacks when the app is backgrounded.

2. **Clean Cancellation Dismissal**:
   - In-flight cancellations cleanly release the prompt reference without hanging the Flutter MethodChannel result.

---

## 5. Architectural Proposal for Future Database Encryption (Owner Review Required)

If the project owner decides to elevate App Lock from **UI Privacy** to **Hardware-Backed Data-at-Rest Encryption**, the following end-to-end architecture must be implemented:

```mermaid
flowchart TD
    A["User Enrolls App Lock"] --> B["Generate Master Key in Android Keystore"]
    B --> C["Encrypt SQLite Database via SQLCipher"]
    C --> D["Store Sealed Recovery Key"]
    
    E["Biometric Authentication"] --> F["CryptoObject unlocks Keystore Key"]
    F --> G["Derive SQLCipher Database Key"]
    G --> H["Open Encrypted planner.db"]
    
    I["Biometric Invalidation / New Fingerprint"] --> J["Keystore Key Permanently Invalidated"]
    J --> K["Prompt for Master Password / Recovery Key"]
    K --> L["Re-seal Database with New Keystore Key"]
```

### Requirements for Cryptographic Storage Migration:
1. **Database Engine**: Replace standard SQLite engine with SQLCipher / Drift encrypted driver.
2. **Key Lifecycle Management**:
   - Device master key generated in Android Keystore (StrongBox where available).
   - Recovery key export workflow allowing users to recover database access if Keystore keys are invalidated.
3. **Background Companion Strategy**:
   - Provide an unencrypted ephemeral reminder cache for background alarms, isolated from the encrypted main journal.
4. **Owner Approval Gate**:
   - This change fundamentally alters data format, performance, backup compatibility, and disaster recovery. It must not be introduced automatically.

---

## 6. Accepted Limitation Summary

| Aspect | Current Architecture | Cryptographic Storage Model |
| :--- | :--- | :--- |
| **Security Boundary** | UI Privacy (shoulder-surfing protection) | Hardware Data-at-Rest Encryption |
| **Attacker with Device Root/ADB** | Can read unencrypted `planner.db` | Cannot read database without Keystore authorization |
| **Attacker with Runtime Hooking** | Can bypass UI gate callback | Cannot decrypt database without hardware authentication |
| **Biometric Enrollment Change** | Unaffected (PIN / credential fallback works) | Key invalidated; requires recovery passphrase |
| **API Compatibility** | API 26–36 universal compatibility | API-specific Keystore behaviors |
| **CodeQL Alert** | Documented accepted design limitation | Resolved via `CryptoObject` |

**Conclusion**: The CodeQL finding `java/android/insecure-local-authentication` is an acknowledged design limitation consistent with Todorbit's public UI-privacy model. It is documented without evasion, and the codebase has been hardened against lifecycle and concurrency flaws.
