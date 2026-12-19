import 'package:flutter/material.dart';

/// Scroll-driven glass backdrop shared by every app bar.
///
/// The bar fades in as its list scrolls: [opacity] runs from 0 (list at rest)
/// to 1 (fully glassed), and the blur grows with it so the transition reads as
/// one gesture rather than a blur switching on.
///
/// Sits here rather than inline in each screen because all four app bars had
/// drifted into near-copies of the same `ClipRect > BackdropFilter > Container`
/// stack. Below [_visibleThreshold] the tint is invisible too, so the filter is
/// skipped outright — a zero-sigma [BackdropFilter] still allocates a
/// full-width offscreen layer, and that layer gets paid whenever something
/// unrelated repaints the bar while the list sits at rest. This is a tidy-up,
/// not a measured win: raster profiling showed the app bars' steady-state blur
/// costs ~0.2 ms a frame, and the scroll hitches come from one-off offscreen
/// texture allocations elsewhere in the frame, not from here.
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
