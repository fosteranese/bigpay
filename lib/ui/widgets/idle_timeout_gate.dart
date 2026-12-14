import 'dart:async';

import 'package:flutter/material.dart';

import 'package:bigpay/env/env.dart';
import 'package:bigpay/models/actions/action.dart';
import 'package:bigpay/models/actions/logout_action.dart';
import 'package:bigpay/ui/components/process_builder.dart';
import 'package:bigpay/utils/app_state.util.dart';

/// Auto-signs-out an idle user.
///
/// After [Env.idleTimeoutMinutes] of no interaction — taps, scrolling, or
/// typing-triggering touches anywhere in the app — the user is signed out by
/// dispatching the same [LogoutAction] the in-app Sign Out button uses
/// (`/UserAccess/Logout`, local-only; the app-wide [LogoutAction] listener
/// then navigates back to the unlock screen).
///
/// Behavior:
/// * Duration comes from `IDLE_TIMEOUT_MINUTES` in the environment (default 3
///   minutes in `.env`); a configured value of `0` disables the timeout.
/// * Only counts while a user is signed in ([AppState.currentUser] != null).
/// * Background time counts towards the timeout: if the app is away longer than
///   the configured window the user is signed out on return, rather than
///   resuming an unlocked session. Every pointer event resets the countdown.
class IdleTimeoutGate extends StatefulWidget {
  const IdleTimeoutGate({super.key, required this.child});

  final Widget child;

  @override
  State<IdleTimeoutGate> createState() => _IdleTimeoutGateState();
}

class _IdleTimeoutGateState extends State<IdleTimeoutGate>
    with WidgetsBindingObserver {
  static const _tickDuration = Duration(seconds: 1);

  final int _timeoutSeconds = Env.idleTimeoutMinutes * 60;
  Timer? _timer;
  int _remaining = 0;
  bool _signedIn = false;
  bool _loggedOut = false;
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _remaining = _timeoutSeconds;
    // Only tick while signed in — no 1 Hz wake-up on the login/onboarding
    // screens, where there is nothing to time out.
    AppState.authNotifier.addListener(_onAuthChanged);
    if (AppState.isAuthenticated) _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    AppState.authNotifier.removeListener(_onAuthChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onAuthChanged() {
    if (AppState.isAuthenticated) {
      _remaining = _timeoutSeconds;
      _signedIn = true;
      _loggedOut = false;
      _startTimer();
    } else {
      _timer?.cancel();
      _timer = null;
      _signedIn = false;
    }
  }

  void _startTimer() {
    if (_timeoutSeconds <= 0 || (_timer?.isActive ?? false)) return;
    _timer = Timer.periodic(_tickDuration, (_) => _onTick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final awaySince = _backgroundedAt;
      _backgroundedAt = null;

      if (awaySince != null &&
          _timeoutSeconds > 0 &&
          AppState.isAuthenticated) {
        final away = DateTime.now().difference(awaySince).inSeconds;
        // Time spent in the background counts towards the idle window: coming
        // back after the full timeout signs the user out instead of resuming
        // an unlocked session. A shorter trip just carries the remaining time
        // over, so the countdown is never silently reset by backgrounding.
        if (away >= _timeoutSeconds) {
          _loggedOut = false;
          _remaining = 0;
          _onTick();
          return;
        }
        _remaining = (_timeoutSeconds - away).clamp(0, _timeoutSeconds);
      }

      _loggedOut = false;
      return;
    }

    // Leaving the foreground: remember when, so the time away counts.
    if (_timeoutSeconds > 0 && AppState.isAuthenticated) {
      _backgroundedAt = DateTime.now();
    }
  }

  void _reset() {
    _remaining = _timeoutSeconds;
    // Any interaction is a fresh-session signal — re-arm so the next idle
    // window can log out again.
    _loggedOut = false;
  }

  void _onTick() {
    if (!mounted) return;
    final signedIn = AppState.isAuthenticated;
    if (signedIn != _signedIn) {
      _signedIn = signedIn;
      if (signedIn) _loggedOut = false;
    }

    // Not signed in, no timeout configured, or not the foreground app:
    // hold the window open rather than counting down.
    if (!_signedIn ||
        _timeoutSeconds <= 0 ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      _remaining = _timeoutSeconds;
      return;
    }

    if (_remaining <= 1) {
      if (!_loggedOut) {
        _loggedOut = true;
        _logout();
      }
      return;
    }
    _remaining--;
  }

  void _logout() {
    if (!mounted) return;
    // Same path as More -> Sign Out; the app-wide LogoutAction listener
    // navigates back to the unlock screen. Correlate on the static event so
    // that listener actually fires (a bare dispatch would run the action but
    // never trigger the navigation).
    LogoutAction.event = context.dispatchProcess(
      LogoutAction(payload: NoPayload()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _reset(),
      onPointerUp: (_) => _reset(),
      onPointerMove: (_) => _reset(),
      onPointerSignal: (_) => _reset(),
      child: widget.child,
    );
  }
}
