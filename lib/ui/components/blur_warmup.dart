import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Warms the glass app bars' blur once at startup, then removes itself.
///
/// Impeller compiles the blur pipeline and allocates the offscreen render
/// targets the first time a [BackdropFilter] is actually drawn. The glass app
/// bars only start blurring once the list scrolls, so that one-off cost used to
/// land on the first frames of a fling — measured at 17-32 ms per frame on a
/// Galaxy S24, i.e. a visible hitch exactly when the user starts scrolling.
///
/// Painting the same blurs here moves the work into startup, where a couple of
/// extra milliseconds on the first frame are invisible.
class BlurWarmup extends StatefulWidget {
  const BlurWarmup({super.key});

  /// Sigmas used by the app bars and glass panels; keep in sync with the
  /// `GlassAppBarBlur.maxSigma` values and `GlassPanel.backdropBlur`.
  static const sigmas = <double>[12, 21, 60];

  @override
  State<BlurWarmup> createState() => _BlurWarmupState();
}

class _BlurWarmupState extends State<BlurWarmup> {
  bool _warm = false;

  @override
  void initState() {
    super.initState();
    // Two frames: one paints the warm-up, the next replaces it with nothing.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _warm = true);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_warm) return const SizedBox.shrink();

    return IgnorePointer(
      child: SizedBox(
        // Full width and a realistic bar height so the offscreen targets the
        // app bars will need are the ones allocated here.
        width: MediaQuery.sizeOf(context).width,
        height: 96,
        child: Stack(
          children: [
            for (final sigma in BlurWarmup.sigmas)
              Positioned.fill(
                child: ClipRect(
                  child: BackdropFilter(
                    filter: .blur(sigmaX: sigma, sigmaY: sigma),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
