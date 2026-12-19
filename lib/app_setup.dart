import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_libphonenumber/flutter_libphonenumber.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'package:bigpay/app.dart';
import 'package:bigpay/data/database/db.dart';
import 'package:bigpay/logger.dart';
import 'package:bigpay/utils/app.util.dart';
import 'package:bigpay/utils/app_state.util.dart';
import 'package:bigpay/utils/biometric.util.dart';
import 'package:bigpay/utils/connectivity.util.dart';
import 'package:bigpay/utils/security.util.dart';
import 'package:bigpay/ui/components/history/receipt_pdf.dart';

void bootstrap() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);

      await Hive.initFlutter();
      await Database.init();
      // Independent DB reads — load them concurrently instead of serially.
      await Future.wait([
        AppState.loadTheme(),
        AppState.loadLocale(),
        AppState.loadDefaultSource(),
      ]);
      // Purge any PIN/password older builds left in the Hive box — secrets now
      // live in biometric-gated storage.
      await BiometricUtil.purgeLegacySecrets();
      // Remove receipt PDFs a previous share left in the temp directory.
      unawaited(ReceiptPdf.cleanupStale());
      ConnectivityUtil.init();

      // Runtime app self-protection (root/jailbreak, hooks, tampering, …).
      // Started without awaiting so a slow SDK check never delays first paint;
      // threats surface through SecurityGate.
      unawaited(SecurityUtil.checkSecurity());

      await init();

      try {
        await AppUtil.getInfo();
      } catch (ex, stack) {
        logger.e(
          'Failed to resolve device details',
          error: ex,
          stackTrace: stack,
        );
      }

      runApp(const BigPayApp());
    },
    (Object error, StackTrace stack) {
      logger.e(
        'Something went wrong!',
        error: error,
        stackTrace: stack,
      );
    },
  );
}
