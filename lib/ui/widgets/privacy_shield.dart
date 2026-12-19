import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:bigpay/ui/theme/app_theme.dart';
import 'package:bigpay/ui/theme/assets/app_images.dart';

/// Covers the app whenever it leaves the foreground.
///
/// The OS snapshots the app for the task switcher when it is backgrounded; on
/// a banking app that snapshot would otherwise expose balances, card numbers
/// and transactions. Rendering an opaque cover the moment the lifecycle leaves
/// `resumed` means the snapshot (and the app-switcher card) shows only the
/// branded shield. The real UI returns instantly on resume.
class PrivacyShield extends StatefulWidget {
  const PrivacyShield({super.key, required this.child});

  final Widget child;

  @override
  State<PrivacyShield> createState() => _PrivacyShieldState();
}

class _PrivacyShieldState extends State<PrivacyShield>
    with WidgetsBindingObserver {
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hidden = state != AppLifecycleState.resumed;
    if (hidden != _hidden) {
      setState(() => _hidden = hidden);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_hidden)
          Positioned.fill(
            child: ColoredBox(
              color: AppColors.primary,
              child: Center(
                child: SvgPicture.asset(
                  SvgImages.bigpayIcon,
                  width: 64,
                  colorFilter: const ColorFilter.mode(
                    AppColors.white,
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
