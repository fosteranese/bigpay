import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPage;
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:bigpay/routes/auth_routes.dart';
import 'package:bigpay/routes/kyc_routes.dart';
import 'package:bigpay/routes/main_shell_routes.dart';
import 'package:bigpay/routes/root_routes.dart';
import 'package:bigpay/ui/pages/app_error.pg.dart';
import 'package:bigpay/ui/pages/auth/signin/existing_login.pg.dart';
import 'package:bigpay/ui/pages/splash_screen.pg.dart';
import 'package:bigpay/ui/pages/walkthrough.pg.dart';
import 'package:bigpay/utils/app_state.util.dart';

final appRouteObserver = RouteObserver<PageRoute<dynamic>>();

/// The app's top-level navigator — the one the bottom-nav shell lives inside.
/// A route pushed onto it (via `rootNavigator: true`) covers the shell, so it
/// shows full-screen with no bottom nav bar.
final rootNavigatorKey = GlobalKey<NavigatorState>();

class AppRouter {
  AppRouter._();

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: SplashScreenPage.route.path,
    observers: [appRouteObserver],
    redirect: _authGuard,
    routes: [
      ...rootRoutes,
      authRoute,
      kycRoute,
      mainShellRoute,
    ],
  );

  /// Paths reachable without a signed-in session.
  static final Set<String> _publicExact = {
    SplashScreenPage.route.path,
    WalkthroughPage.route.path,
    AppErrorPage.route.path,
  };

  /// `/auth/*` (sign in, sign up, forgot) and `/kyc/*` (signup KYC) are public.
  static const List<String> _publicPrefixes = ['/auth', '/kyc'];

  /// Centralized auth guard.
  ///
  /// Only blocks **unauthenticated** users from protected screens, so it can't
  /// interfere with the splash → walkthrough → auth → logout flow. Signed-in
  /// users are left to the app's explicit navigation (auth pages stay reachable
  /// for "use a different account"). No deep-link schemes are registered, so
  /// this is defense-in-depth against a programmatic navigation to a protected
  /// route without a session.
  static String? _authGuard(BuildContext context, GoRouterState state) {
    if (AppState.currentUser != null) return null;

    final path = state.matchedLocation;
    final isPublic =
        _publicExact.contains(path) ||
        _publicPrefixes.any((p) => path == p || path.startsWith('$p/'));
    if (isPublic) return null;

    return ExistingDeviceLoginPage.route.path;
  }
}

extension AppRouterNavigation on GoRouter {
  void popUntilNamed(String name) {
    while (name != AppRouter.router.state.name && AppRouter.router.canPop()) {
      AppRouter.router.pop();
    }
  }

  void popUntilNamedRoutes(List<String> paths) {
    while (!paths.contains(AppRouter.router.state.path) &&
        AppRouter.router.canPop()) {
      AppRouter.router.pop();
    }
  }
}

class PageRouteDefinition {
  final String path;
  final String subPath;
  final String name;

  PageRouteDefinition({
    required this.path,
    String? subPath,
    String? name,
  }) : subPath = subPath ?? path.split('/').last,
       name = name ?? path.split('/').last;
}

extension GoRouteX on PageRouteDefinition {
  GoRoute toGoRoute(
    Widget Function() page, {
    bool nested = false,
    bool rootNavigator = false,
    FutureOr<bool> Function(BuildContext, GoRouterState)? onExit,
  }) {
    return GoRoute(
      name: name,
      path: nested ? subPath : path,
      // Pushed onto the root navigator, so it covers the bottom-nav shell.
      parentNavigatorKey: rootNavigator ? rootNavigatorKey : null,
      // CupertinoPage (not the default MaterialPage) so the route gets the
      // iOS back-swipe gesture. go_router 18.x builds its MaterialPage from
      // the `material_ui` package, whose PageTransitionsTheme handling broke
      // the CupertinoPageTransitionsBuilder gesture wiring.
      pageBuilder: (context, state) => CupertinoPage(
        key: state.pageKey,
        name: state.name ?? state.path,
        arguments: <String, String>{
          ...state.pathParameters,
          ...state.uri.queryParameters,
        },
        restorationId: state.pageKey.value,
        child: page(),
      ),
      onExit: onExit,
    );
  }

  /// Variant for pages that need routing data — e.g. reading `state.extra`.
  GoRoute toGoRouteWithState(
    Widget Function(GoRouterState state) page, {
    bool nested = false,
    bool rootNavigator = false,
    FutureOr<bool> Function(BuildContext, GoRouterState)? onExit,
  }) {
    return GoRoute(
      name: name,
      path: nested ? subPath : path,
      parentNavigatorKey: rootNavigator ? rootNavigatorKey : null,
      // See [toGoRoute] — CupertinoPage restores the iOS back-swipe.
      pageBuilder: (context, state) => CupertinoPage(
        key: state.pageKey,
        name: state.name ?? state.path,
        arguments: <String, String>{
          ...state.pathParameters,
          ...state.uri.queryParameters,
        },
        restorationId: state.pageKey.value,
        child: page(state),
      ),
      onExit: onExit,
    );
  }
}
