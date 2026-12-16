import 'package:flutter/foundation.dart';
import 'package:freerasp/freerasp.dart';

import 'package:bigpay/env/env.dart';
import 'package:bigpay/logger.dart';

/// Runtime application self-protection (RASP), ported from UMB's FreeRASP
/// (Talsec) setup.
///
/// Detects devices that can't be trusted with a banking session — rooted or
/// jailbroken, hooked (Frida/Xposed), debugged, tampered with, running on an
/// emulator, installed from an unofficial store, or carrying malware — and,
/// in release builds, blocks the UI via [compromisedMessage].
///
/// In debug builds threats are only logged: simulators, emulators and attached
/// debuggers trip these checks by design, so blocking there would make the
/// app impossible to develop against.
class SecurityUtil {
  SecurityUtil._();

  /// A user-facing blocking message once the device is deemed compromised;
  /// `null` while it is clean.
  static final compromisedMessage = ValueNotifier<String?>(null);

  static bool _started = false;

  /// Starts FreeRASP. Safe to call more than once — only the first call starts
  /// the SDK.
  static Future<void> checkSecurity() async {
    if (_started) return;
    _started = true;

    final config = TalsecConfig(
      androidConfig: AndroidConfig(
        packageName: Env.androidBundleId,
        certificateHashes: [
          if (Env.androidSigningCertHashes.isNotEmpty)
            Env.androidSigningCertHashes,
          if (Env.androidSigningCertHashUpload.isNotEmpty)
            Env.androidSigningCertHashUpload,
          // Debug keystore is trusted in debug builds only. There `isProd`
          // is false so this list never blocks; listing it in release would
          // let a debug-signed copy pass the production integrity check.
          // Release builds must carry the upload key or Play's app-signing key.
          if (kDebugMode && Env.androidSigningCertHashDebug.isNotEmpty)
            Env.androidSigningCertHashDebug,
        ],
      ),
      iosConfig: IOSConfig(
        appBundleIds: [Env.iosBundleId],
        appTeamId: Env.appleTeam,
      ),
      watcherMail: Env.watchEmail,
      isProd: kReleaseMode,
    );

    final callback = ThreatCallback(
      onAppIntegrity: () => _report('app-integrity'),
      onObfuscationIssues: () => _report('obfuscation'),
      onDebug: () => _report('debugger'),
      onDeviceBinding: () => _report('device-binding'),
      onHooks: () => _report('hooks'),
      onPrivilegedAccess: () => _report('privileged-access'),
      onSimulator: () => _report('simulator'),
      onUnofficialStore: () => _report('unofficial-store'),
      onMalware: (_) => _report('malware'),
      onMultiInstance: () => _report('multi-instance'),
    );

    Talsec.instance.attachListener(callback);
    await Talsec.instance.start(config);
  }

  static void _report(String threat) {
    logger.e('Security threat detected: $threat');

    // Only release builds block — see the class doc.
    if (!kReleaseMode) return;

    compromisedMessage.value ??=
        'This device cannot run BigPay securely. For your protection the app '
        'has been disabled here. Please continue on a trusted, unmodified '
        'phone with the official app installed from your app store.';
  }
}
