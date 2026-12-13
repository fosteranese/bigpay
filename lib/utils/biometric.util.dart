import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'package:bigpay/logger.dart';
import 'package:bigpay/utils/app_state.util.dart';

/// Outcome of a biometric prompt — lets callers tell a user cancel/failure
/// apart from the device having no biometrics set up.
enum BiometricResult { success, failed, unavailable }

/// Device biometrics plus the persisted "biometric enabled" settings.
///
/// The flags live in [AppState.db] (an encrypted Hive box). The actual secrets
/// — the login password and the transaction PIN — live in a **biometric-gated**
/// store ([_secrets]) instead:
///
/// * iOS: a Keychain item with `biometryCurrentSet`, read only after Face ID /
///   Touch ID, invalidated if the enrolled biometrics change.
/// * Android: a Keystore-backed store that requires user authentication per
///   operation.
///
/// So the password/PIN cannot be decrypted merely because the app (or a rooted
/// device with file access) can open the Hive box — a live biometric is
/// required. This is the app-side mitigation for storing credentials locally.
class BiometricUtil {
  BiometricUtil._();

  static final _auth = LocalAuthentication();

  static const _loginKey = 'biometric-login';
  static const _transactionKey = 'biometric-transaction';
  static const _pinKey = 'biometric-pin';
  static const _passwordKey = 'biometric-password';

  static final _secrets = FlutterSecureStorage(
    iOptions: const IOSOptions(
      // Inaccessible without the passcode, non-migrating, and gated by the
      // currently enrolled biometrics.
      accessibility: KeychainAccessibility.passcode,
      accessControlFlags: [AccessControlFlag.biometryCurrentSet],
    ),
    aOptions: const AndroidOptions.biometric(
      enforceBiometrics: true,
      requireBiometricsPerOperation: true,
      biometricPromptTitle: 'Unlock BigPay',
    ),
  );

  /// Whether the device can authenticate at all. Lenient (OR) — the real gate
  /// is [authenticate], which reports whether biometrics are actually enrolled.
  static Future<bool> get isAvailable async {
    try {
      return await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Prompts the device biometric (Face ID / fingerprint).
  ///
  /// Returns [BiometricResult.success] when the user authenticates,
  /// [BiometricResult.unavailable] when the device has no biometrics set up
  /// (so the caller can tell them to enrol), and [BiometricResult.failed] for a
  /// cancel or a mismatch. This is the authoritative check — a pre-flight
  /// `canCheckBiometrics` is unreliable and wrongly blocks enrolled devices.
  static Future<BiometricResult> authenticate(String reason) async {
    try {
      final result = await _auth.isDeviceSupported();
      if (!result) {
        return BiometricResult.unavailable;
      }

      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        sensitiveTransaction: false,
      );
      return ok ? BiometricResult.success : BiometricResult.failed;
    } on LocalAuthException catch (e) {
      switch (e.code) {
        case LocalAuthExceptionCode.noCredentialsSet:
        case LocalAuthExceptionCode.noBiometricsEnrolled:
        case LocalAuthExceptionCode.noBiometricHardware:
        case LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable:
          return BiometricResult.unavailable;
        default:
          return BiometricResult.failed;
      }
    } catch (_) {
      return BiometricResult.failed;
    }
  }

  // --- persisted settings (encrypted Hive box) ---

  static Future<bool> _flag(String key) async {
    final record = await AppState.db.read(key);
    return (record?['status'] as bool?) ?? false;
  }

  static Future<bool> get isLoginEnabled => _flag(_loginKey);
  static Future<bool> get isTransactionEnabled => _flag(_transactionKey);

  static Future<void> setLoginEnabled(bool value) =>
      AppState.db.add(key: _loginKey, payload: {'status': value});

  static Future<void> setTransactionEnabled(bool value) =>
      AppState.db.add(key: _transactionKey, payload: {'status': value});

  // --- secrets (biometric-gated store) ---

  static Future<String?> _readSecret(String key) async {
    try {
      final value = await _secrets.read(key: key);
      return (value == null || value.isEmpty) ? null : value;
    } catch (e) {
      // Prompt cancelled, biometrics unavailable, or the key was invalidated by
      // a biometric-enrolment change. Treat as "no stored secret" so the caller
      // falls back to manual entry.
      logger.e('Biometric secret read failed', error: e);
      return null;
    }
  }

  static Future<void> _writeSecret(String key, String value) async {
    try {
      if (value.isEmpty) {
        await _secrets.delete(key: key);
      } else {
        await _secrets.write(key: key, value: value);
      }
    } catch (e) {
      logger.e('Biometric secret write failed', error: e);
    }
  }

  static Future<void> savePin(String pin) => _writeSecret(_pinKey, pin);

  /// Reading the PIN requires a biometric prompt; `null` if the user cancels,
  /// biometrics is unavailable, or nothing is stored.
  static Future<String?> readPin() => _readSecret(_pinKey);

  /// The login password captured for biometric sign-in (bigpay logs in with a
  /// password, not the PIN — so login and transaction biometrics store
  /// different secrets).
  static Future<void> saveLoginPassword(String password) =>
      _writeSecret(_passwordKey, password);

  /// Reading the password requires a biometric prompt; `null` if the user
  /// cancels, biometrics is unavailable, or nothing is stored.
  static Future<String?> readLoginPassword() => _readSecret(_passwordKey);

  /// One-time cleanup on launch: older builds kept the PIN/password in the
  /// general Hive box, readable whenever the app ran. Remove those copies now
  /// that secrets live in the biometric-gated store, and drop the matching
  /// "enabled" flag if a legacy secret existed so the UI doesn't claim
  /// biometrics is set up when the secret is gone (the user re-enables once).
  static Future<void> purgeLegacySecrets() async {
    try {
      if (await AppState.db.read(_pinKey) != null) {
        await AppState.db.delete(_pinKey);
        await setTransactionEnabled(false);
      }
      if (await AppState.db.read(_passwordKey) != null) {
        await AppState.db.delete(_passwordKey);
        await setLoginEnabled(false);
      }
    } catch (_) {}
  }

  /// Clears the biometric settings and the stored secrets (e.g. on logout).
  static Future<void> clear() async {
    await AppState.db.delete(_loginKey);
    await AppState.db.delete(_transactionKey);
    await _writeSecret(_pinKey, '');
    await _writeSecret(_passwordKey, '');
    AppState.pendingLoginPassword = null;
  }
}
