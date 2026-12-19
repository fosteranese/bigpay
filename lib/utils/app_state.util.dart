import 'dart:ui' as ui;

import 'package:bigpay/data/cache/process_store.dart';
import 'package:bigpay/data/database/db.dart';
import 'package:bigpay/data/models/auth_data/auth_data.dart';
import 'package:bigpay/data/models/initialization_data/initialization_data.dart';
import 'package:bigpay/models/actions/startup_action.dart';
import 'package:bigpay/models/device_info.dart';
import 'package:bigpay/utils/biometric.util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_libphonenumber/flutter_libphonenumber.dart';
import 'package:package_info_plus/package_info_plus.dart' as pip;

class AppState {
  static DeviceInfo? device;
  static DeviceInfo details = const DeviceInfo();
  static pip.PackageInfo? appPackage;
  static List<CountryWithPhoneCode> countries = [];
  static late CountryWithPhoneCode currentCountry;
  static late CountryWithPhoneCode gh;
  static InitializationData? data;
  static AuthData? currentUser;

  /// Whether the user has an *authenticated* session this launch.
  ///
  /// Distinct from [currentUser]: that is also populated from the cached
  /// startup response and is kept after logout for the unlock-screen greeting,
  /// so `currentUser != null` does NOT mean "signed in". Route guards and the
  /// idle timer must use this flag, which is set only on a fresh login and
  /// cleared on sign-out / account switch.
  ///
  /// Backed by a notifier so the idle timer can start/stop with the session
  /// instead of ticking while signed out.
  static final authNotifier = ValueNotifier<bool>(false);
  static bool get isAuthenticated => authNotifier.value;
  static set isAuthenticated(bool value) => authNotifier.value = value;

  /// The password from this session's password sign-in, held **in memory only**
  /// so enabling biometric login can seed the biometric-gated store immediately
  /// (no second password prompt). Never persisted; cleared on sign-out, account
  /// switch, and once written to the gated store.
  static String? pendingLoginPassword;

  static final db = Database();
  static final store = ProcessStore.of(db);
  static bool isLinkedMoMoWalletClosed = false;

  static const _themeKey = 'theme-mode';
  static final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.system);

  /// True while a [MasterDetailLayout]'s split is actually showing a detail
  /// pane (book mode or a wide screen, with something selected) — [MainShell]
  /// listens to this to collapse the sidebar/rail while it's active, so a
  /// tab-root split-view page (Services, Wallets, History) reads the same
  /// way a pushed one already does (Complaints, Beneficiaries — full-width
  /// master+detail, no competing nav chrome). Purely in-memory UI state, not
  /// persisted — [MasterDetailLayout] itself keeps this in sync as its own
  /// `detail` prop changes.
  static final splitDetailOpenNotifier = ValueNotifier<bool>(false);

  /// Bumped whenever an action elsewhere completes in a way that should
  /// invalidate a tab-root page's own list (a wallet linked, a transaction
  /// processed) — those pages (Dashboard, Wallets, History) live in separate
  /// [StatefulShellBranch] navigators from the process-flow pages that
  /// trigger this, so they can't rely on a same-navigator pop/[RouteAware]
  /// to know to refresh. Each listens in `initState` and re-loads its own
  /// data when this changes, rather than trying to target one specific page
  /// — cheap to over-refresh, not safe to miss one.
  static final dataChangedNotifier = ValueNotifier<int>(0);

  static void notifyDataChanged() {
    dataChangedNotifier.value++;
  }

  /// Wipes everything stored about the previous user before a different one
  /// signs in or registers on this device: cached responses (accounts,
  /// history, profile, beneficiaries…), the saved login and phone number,
  /// biometric settings and secrets, notifications and saved form inputs.
  /// Keeps only device-level state: theme, language, and the cached startup
  /// response (launch routing relies on it being cached — see app.dart).
  static Future<void> clearUserData() async {
    // The password/PIN live in the biometric keychain/keystore, not the Hive
    // box, so deleteAllExcept below would leave them for the next user.
    await BiometricUtil.clear();
    final keep = {
      _themeKey,
      _localeKey,
      ...await store.cache.latestKeysFor([StartupAction.path]),
    };
    await db.deleteAllExcept(keep);
    store.cache.clearMemory();
    store.inputs.clear();
    currentUser = null;
    savedPhoneNumber = null;
    pendingLoginPassword = null;
    isAuthenticated = false;
  }

  static const _phoneKey = 'auth-phone-number';

  /// The phone number this device last logged in with, persisted so the
  /// existing-device unlock screen has one to send on a fresh app launch —
  /// before that, it was read off [User.shortName], which is a display
  /// name, not a phone number, and stopped working once the backend
  /// actually started returning one there.
  static String? savedPhoneNumber;

  static Future<void> loadPhoneNumber() async {
    try {
      savedPhoneNumber = await db.readRaw(_phoneKey);
    } catch (_) {}
  }

  static Future<void> savePhoneNumber(String phone) async {
    if (phone.isEmpty) return;
    savedPhoneNumber = phone;
    try {
      await db.add(key: _phoneKey, payload: phone);
    } catch (_) {}
  }

  static Future<void> loadTheme() async {
    try {
      final raw = await db.readRaw(_themeKey);
      if (raw == null) return;
      final mode = int.tryParse(raw);
      if (mode == null) return;
      themeNotifier.value = ThemeMode.values[mode];
    } catch (_) {}
  }

  static Future<void> setTheme(ThemeMode mode) async {
    themeNotifier.value = mode;
    try {
      await db.add(key: _themeKey, payload: mode.index);
    } catch (_) {}
  }

  /// The user's preferred default payment source (a `Source.value`), shown as
  /// the selected radio in the wallets list.
  ///
  /// Persisted locally for now: the wallets API neither returns nor accepts a
  /// "default" flag yet, so this is the single source of truth until a backend
  /// endpoint lands — at which point [setDefaultSource] gains a network call
  /// and [loadDefaultSource] reads the server value.
  static final defaultSourceNotifier = ValueNotifier<String?>(null);
  static const _defaultSourceKey = 'default-source';

  static Future<void> loadDefaultSource() async {
    try {
      final raw = await db.readRaw(_defaultSourceKey);
      defaultSourceNotifier.value = (raw == null || raw.isEmpty) ? null : raw;
    } catch (_) {}
  }

  static Future<void> setDefaultSource(String? value) async {
    defaultSourceNotifier.value = value;
    try {
      if (value == null || value.isEmpty) {
        await db.delete(_defaultSourceKey);
      } else {
        await db.add(key: _defaultSourceKey, payload: value);
      }
    } catch (_) {}
  }

  static const _localeKey = 'app-locale';
  static const supportedLocales = [
    Locale('en'),
    Locale('de'),
    Locale('es'),
    Locale('fr'),
    Locale('ar'),
    Locale('pcm'),
  ];
  static final localeNotifier = ValueNotifier<Locale?>(null);

  static Future<void> loadLocale() async {
    try {
      final raw = await db.readRaw(_localeKey);
      if (raw == null) return;
      if (!supportedLocales.any((locale) => locale.languageCode == raw)) {
        return;
      }
      localeNotifier.value = Locale(raw);
    } catch (_) {}
  }

  static Future<void> setLocale(Locale? locale) async {
    localeNotifier.value = locale;
    try {
      if (locale == null) {
        await db.delete(_localeKey);
      } else {
        await db.add(key: _localeKey, payload: locale.languageCode);
      }
    } catch (_) {}
  }

  /// The language code actually in effect — the user's explicit choice, or
  /// (when they've left it on "Auto") whichever of [supportedLocales] best
  /// matches the device's system locale, the same fallback `MaterialApp`
  /// applies when `locale` is null. Used to tell the backend what language
  /// the app is rendered in, independent of any widget/BuildContext.
  static String get effectiveLocaleCode {
    final selected = localeNotifier.value;
    if (selected != null) return selected.languageCode;

    final systemLanguageCode =
        ui.PlatformDispatcher.instance.locale.languageCode;
    final match = supportedLocales.firstWhere(
      (locale) => locale.languageCode == systemLanguageCode,
      orElse: () => supportedLocales.first,
    );
    return match.languageCode;
  }
}
