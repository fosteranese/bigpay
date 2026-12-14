import 'package:flutter/material.dart';

/// Scroll-driven glass backdrop shared by every app bar.
///
/// The bar fades in as its list scrolls: [opacity] runs from 0 (list at rest)
/// to 1 (fully glassed), and the blur grows with it so the transition reads as
/// one gesture rather than a blur switching on.
///
/// Below [_visibleThreshold] the tint is invisible too, so the backdrop filter
/// is skipped outright — a zero-sigma [BackdropFilter] still allocates a
/// full-width offscreen layer on every repaint, and that layer is paid again
/// whenever something unrelated (a refreshed image, a toast, the bottom bar)
/// repaints the app bar while the list sits at rest.
class GlassAppBarBlur extends StatelessWidget {
  const GlassAppBarBlur({
    super.key,
    required this.opacity,
    required this.maxSigma,
    required this.child,
  });

  /// 0 while the list is at rest, 1 once the bar is fully glassed.
  final double opacity;

  /// Blur strength once [opacity] reaches 1.
  final double maxSigma;

  /// The tint drawn over the blur — whatever the bar needs on top.
  final Widget child;

  static const _visibleThreshold = 0.01;

  @override
  Widget build(BuildContext context) {
    if (opacity <= _visibleThreshold) return child;

    final sigma = maxSigma * opacity;
    return ClipRect(
      child: BackdropFilter(
        filter: .blur(sigmaX: sigma, sigmaY: sigma),
        child: child,
      ),
    );
  }
}
