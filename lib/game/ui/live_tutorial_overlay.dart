import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../audio/audio_controller.dart';
import '../audio/sound_effects.dart';
import '../settings/game_settings.dart';

/// Steps of the live, interactive first-run tutorial. The first three are
/// performed by using the real controls; the rest are short live pointers.
enum LiveTutorialStep {
  jump,
  crawl,
  smash,
  coins,
  pause,
  controls,
  customize,
  ready,
}

extension LiveTutorialStepInfo on LiveTutorialStep {
  /// True when the player must use the real control to advance.
  bool get isActionStep =>
      this == LiveTutorialStep.jump ||
      this == LiveTutorialStep.crawl ||
      this == LiveTutorialStep.smash;
}

const Color _kTutorialYellow = Color(0xFFFFD700);
const Color _kTutorialCyan = Color(0xFF4DD8FF);
const Color _kTutorialRed = Color(0xFFFF5A5A);

double _clampD(double value, double min, double max) {
  if (max <= min) return min;
  return value.clamp(min, max).toDouble();
}

/// Full-screen coach-mark overlay drawn over the live game during the
/// first-run tutorial. It highlights the real control the player should use
/// next and shows one short, friendly instruction at a time.
class LiveTutorialOverlay extends StatefulWidget {
  final LiveTutorialStep step;
  final GameSettings settings;
  final Size screenSize;

  /// Replay mode opened from Settings / Stickman Guide.
  final bool replay;

  /// Advances the pointer-only steps (COINS / PAUSE).
  final VoidCallback onInfoNext;

  /// Final CTA on the READY step.
  final VoidCallback onFinish;

  /// SKIP (first run) / CLOSE (replay).
  final VoidCallback onSkip;

  const LiveTutorialOverlay({
    super.key,
    required this.step,
    required this.settings,
    required this.screenSize,
    required this.replay,
    required this.onInfoNext,
    required this.onFinish,
    required this.onSkip,
  });

  @override
  State<LiveTutorialOverlay> createState() => _LiveTutorialOverlayState();
}

class _LiveTutorialOverlayState extends State<LiveTutorialOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  )..repeat(reverse: true);

  /// One-shot cinematic entrance played on every new step.
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  @override
  void initState() {
    super.initState();
    _playStepTransition();
  }

  @override
  void didUpdateWidget(covariant LiveTutorialOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step != widget.step) {
      _playStepTransition();
    }
  }

  void _playStepTransition() {
    _transition.forward(from: 0);
    AudioController.effectiveInstance.play(SoundEffect.tutorialWhoosh);
  }

  @override
  void dispose() {
    _transition.dispose();
    _pulse.dispose();
    super.dispose();
  }

  bool get _isActionStep => widget.step.isActionStep;

  bool get _usesButtons =>
      widget.settings.controlScheme == ControlScheme.buttons;

  Color get _accent {
    switch (widget.step) {
      case LiveTutorialStep.jump:
      case LiveTutorialStep.coins:
      case LiveTutorialStep.ready:
        return _kTutorialYellow;
      case LiveTutorialStep.crawl:
      case LiveTutorialStep.pause:
      case LiveTutorialStep.controls:
      case LiveTutorialStep.customize:
        return _kTutorialCyan;
      case LiveTutorialStep.smash:
        return _kTutorialRed;
    }
  }

  IconData get _icon {
    switch (widget.step) {
      case LiveTutorialStep.jump:
        return Icons.arrow_upward;
      case LiveTutorialStep.crawl:
        return Icons.subdirectory_arrow_left;
      case LiveTutorialStep.smash:
        return Icons.sports_mma;
      case LiveTutorialStep.coins:
        return Icons.monetization_on;
      case LiveTutorialStep.pause:
        return Icons.pause_rounded;
      case LiveTutorialStep.controls:
        return Icons.gesture_rounded;
      case LiveTutorialStep.customize:
        return Icons.tune_rounded;
      case LiveTutorialStep.ready:
        return Icons.directions_run;
    }
  }

  String get _title {
    switch (widget.step) {
      case LiveTutorialStep.jump:
        return 'JUMP!';
      case LiveTutorialStep.crawl:
        return 'CRAWL!';
      case LiveTutorialStep.smash:
        return 'SMASH!';
      case LiveTutorialStep.coins:
        return 'COLLECT COINS!';
      case LiveTutorialStep.pause:
        return 'PAUSE & GUIDE';
      case LiveTutorialStep.controls:
        return 'GESTURES & BUTTONS';
      case LiveTutorialStep.customize:
        return 'CUSTOMIZE BUTTONS';
      case LiveTutorialStep.ready:
        return "YOU'RE READY!";
    }
  }

  String get _body {
    switch (widget.step) {
      case LiveTutorialStep.jump:
        return _usesButtons
            ? 'Tap the yellow arrow to hop.'
            : 'Swipe UP on the screen to hop.';
      case LiveTutorialStep.crawl:
        return _usesButtons
            ? 'Tap the blue arrow to duck.'
            : 'Swipe DOWN on the screen to duck.';
      case LiveTutorialStep.smash:
        return _usesButtons
            ? 'Tap the red button to break it.'
            : 'Tap the screen to break it.';
      case LiveTutorialStep.coins:
        return 'They are worth points!';
      case LiveTutorialStep.pause:
        return 'Pause opens SETTINGS and the Guide anytime.';
      case LiveTutorialStep.controls:
        return _usesButtons
            ? 'Pause, then SETTINGS, switches to GESTURES: swipe up to jump, '
                'swipe down to crawl, tap to smash.'
            : 'GESTURES: swipe up to jump, swipe down to crawl, tap to smash. '
                'Pause, then SETTINGS, switches to BUTTONS.';
      case LiveTutorialStep.customize:
        return _usesButtons
            ? 'Pause, then SETTINGS, then CUSTOMIZE. Move and resize buttons, '
                'then SAVE CHANGES.'
            : 'Customize buttons works in BUTTONS mode only. Pause, then '
                'SETTINGS, and pick BUTTONS.';
      case LiveTutorialStep.ready:
        return widget.replay
            ? 'Nice work! You know the moves.'
            : 'You know all three moves!';
    }
  }

  /// Screen rect of the real UI element being pointed at, or null for gesture
  /// cues / the centered ready card.
  Rect? _targetRect() {
    final w = widget.screenSize.width;
    final h = widget.screenSize.height;
    final s = widget.settings;
    switch (widget.step) {
      case LiveTutorialStep.jump:
        if (!_usesButtons) return null;
        final btn = 52.0 * s.jumpButtonScale;
        final left = _clampD(s.jumpButtonDx * w - btn / 2, 0, math.max(0, w - btn));
        final top = _clampD(s.jumpButtonDy * h - btn / 2, 0, math.max(0, h - btn));
        return Rect.fromLTWH(left, top, btn, btn);
      case LiveTutorialStep.crawl:
        if (!_usesButtons) return null;
        final btn = 52.0 * s.crawlButtonScale;
        final left = _clampD(
          s.crawlButtonDx * w - btn / 2,
          0,
          math.max(0, w - btn),
        );
        final top = _clampD(
          s.crawlButtonDy * h - btn / 2,
          0,
          math.max(0, h - btn),
        );
        return Rect.fromLTWH(left, top, btn, btn);
      case LiveTutorialStep.smash:
        if (!_usesButtons) return null;
        final sw = 64.0 * s.attackButtonScale;
        final sh = 72.0 * s.attackButtonScale;
        final left = _clampD(
          s.attackButtonDx * w - sw / 2,
          0,
          math.max(0, w - sw),
        );
        final top = _clampD(
          s.attackButtonDy * h - sh / 2,
          0,
          math.max(0, h - sh),
        );
        return Rect.fromLTWH(left, top, sw, sh);
      case LiveTutorialStep.coins:
        return Rect.fromLTWH(
          math.max(0, w - 168),
          6,
          math.min(166, w),
          100,
        );
      case LiveTutorialStep.pause:
      case LiveTutorialStep.controls:
      case LiveTutorialStep.customize:
        return Rect.fromLTWH(
          math.max(0, w / 2 - 50),
          2,
          math.min(100, w),
          52,
        );
      case LiveTutorialStep.ready:
        return null;
    }
  }

  _BubblePlacement _placement() {
    switch (widget.step) {
      case LiveTutorialStep.jump:
      case LiveTutorialStep.crawl:
      case LiveTutorialStep.smash:
        return _usesButtons
            ? _BubblePlacement.autoAbove
            : _BubblePlacement.topCenter;
      case LiveTutorialStep.coins:
        return _BubblePlacement.belowTarget;
      case LiveTutorialStep.pause:
      case LiveTutorialStep.controls:
      case LiveTutorialStep.customize:
        return _BubblePlacement.belowTarget;
      case LiveTutorialStep.ready:
        return _BubblePlacement.center;
    }
  }

  Widget _buildCue(double pulse, Rect? target) {
    final accent = _accent;
    final w = widget.screenSize.width;
    final h = widget.screenSize.height;

    if (_isActionStep && !_usesButtons) {
      // Gestures mode: big animated gesture cue in the play field.
      final center = Offset(w * 0.3, h * 0.6);
      final IconData cueIcon;
      double dx = 0;
      double dy = 0;
      double scale = 1;
      if (widget.step == LiveTutorialStep.jump) {
        cueIcon = Icons.arrow_upward_rounded;
        dy = -8 * pulse;
      } else if (widget.step == LiveTutorialStep.crawl) {
        cueIcon = Icons.arrow_downward_rounded;
        dy = 8 * pulse;
      } else {
        cueIcon = Icons.touch_app_rounded;
        scale = 1 + 0.1 * pulse;
      }
      return Positioned(
        left: center.dx - 41,
        top: center.dy - 41,
        child: Transform.translate(
          offset: Offset(dx, dy),
          child: Transform.scale(
            scale: scale,
            child: Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                shape: BoxShape.circle,
                border: Border.all(color: accent, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.35 + 0.25 * pulse),
                    blurRadius: 18,
                  ),
                ],
              ),
              child: Icon(cueIcon, color: accent, size: 46),
            ),
          ),
        ),
      );
    }

    if (_isActionStep && target != null) {
      // Buttons mode: bouncing chevron pointing at the real control.
      const arrowSize = 38.0;
      final targetOnLeft = target.center.dx < w / 2;
      final IconData arrowIcon = targetOnLeft
          ? Icons.arrow_back_rounded
          : Icons.arrow_forward_rounded;
      final bounce = (targetOnLeft ? -4.0 : 4.0) * pulse;
      final ax = targetOnLeft ? target.right + 8 : target.left - arrowSize - 8;
      final ay = target.center.dy - arrowSize / 2;
      return Positioned(
        left: _clampD(ax, 6, math.max(6, w - arrowSize - 6)),
        top: _clampD(ay, 6, math.max(6, h - arrowSize - 6)),
        child: Transform.translate(
          offset: Offset(bounce, 0),
          child: Container(
            width: arrowSize,
            height: arrowSize,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.55),
                  blurRadius: 14,
                ),
              ],
            ),
            child: Icon(arrowIcon, color: Colors.black, size: 24),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildBubble() {
    final accent = _accent;
    final showInfoButton =
        !_isActionStep && widget.step != LiveTutorialStep.ready;
    final showFinishButton = widget.step == LiveTutorialStep.ready;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xF2131722),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent, width: 2.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border: Border.all(color: accent, width: 1.5),
                ),
                child: Icon(_icon, color: accent, size: 18),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _body,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          _LiveStepProgress(
            stepIndex: widget.step.index,
            stepCount: LiveTutorialStep.values.length,
            accent: accent,
          ),
          if (showInfoButton) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: ElevatedButton(
                key: const ValueKey('tutorial-next'),
                onPressed: widget.onInfoNext,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.black,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'GOT IT',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
          ],
          if (showFinishButton) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                key: const ValueKey('tutorial-finish'),
                onPressed: widget.onFinish,
                icon: Icon(
                  widget.replay ? Icons.check_rounded : Icons.play_arrow_rounded,
                  color: Colors.black,
                ),
                label: Text(
                  widget.replay ? 'DONE' : "LET'S RUN!",
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    letterSpacing: 0.8,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kTutorialYellow,
                  foregroundColor: Colors.black,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSkip() {
    return Positioned(
      left: 10,
      top: 10,
      child: OutlinedButton.icon(
        key: const ValueKey('tutorial-skip'),
        onPressed: widget.onSkip,
        icon: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
        label: Text(
          widget.replay ? 'CLOSE' : 'SKIP',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.6,
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: 0.62),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
          minimumSize: const Size(44, 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final target = _targetRect();
    final accent = _accent;
    final w = widget.screenSize.width;

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final p = _pulse.value;
              final cue = _buildCue(p, target);
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _SpotlightPainter(
                        targetRect: target,
                        accent: accent,
                        pulse: p,
                        dimAlpha: widget.step == LiveTutorialStep.ready
                            ? 0.45
                            : 0.32,
                      ),
                    ),
                  ),
                  if (cue is! SizedBox) cue,
                ],
              );
            },
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _transition,
              builder: (context, _) {
                final p = _transition.value;
                if (p <= 0 || p >= 1) return const SizedBox.shrink();
                return CustomPaint(
                  painter: _StepSweepPainter(
                    progress: p,
                    accent: accent,
                    burstCenter: target?.center ??
                        Offset(w / 2, widget.screenSize.height * 0.42),
                  ),
                );
              },
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            // During real-action steps the bubble is purely visual so taps and
            // swipes always reach the live controls underneath.
            ignoring: _isActionStep,
            child: CustomSingleChildLayout(
              delegate: _BubbleLayoutDelegate(
                placement: _placement(),
                targetRect: target,
                maxWidth: math.min(286, w - 20),
              ),
              child: SizedBox(
                width: double.infinity,
                child: AnimatedBuilder(
                  animation: _transition,
                  child: _buildBubble(),
                  builder: (context, child) {
                    final fade =
                        Curves.easeOutCubic.transform(_transition.value);
                    final pop =
                        Curves.easeOutBack.transform(_transition.value);
                    return Opacity(
                      opacity: fade,
                      child: Transform.scale(
                        scale: 0.92 + 0.08 * pop,
                        child: child,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        _buildSkip(),
      ],
    );
  }
}

enum _BubblePlacement { autoAbove, belowTarget, topCenter, center }

class _BubbleLayoutDelegate extends SingleChildLayoutDelegate {
  final _BubblePlacement placement;
  final Rect? targetRect;
  final double maxWidth;

  const _BubbleLayoutDelegate({
    required this.placement,
    required this.targetRect,
    required this.maxWidth,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: math.max(0, math.min(maxWidth, constraints.maxWidth - 24)),
      maxHeight: math.max(0, constraints.maxHeight - 16),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const pad = 8.0;
    double x;
    double y;

    switch (placement) {
      case _BubblePlacement.center:
        x = (size.width - childSize.width) / 2;
        y = (size.height - childSize.height) / 2;
      case _BubblePlacement.topCenter:
        x = (size.width - childSize.width) / 2;
        y = 54;
      case _BubblePlacement.belowTarget:
        final t = targetRect;
        if (t == null) {
          x = (size.width - childSize.width) / 2;
          y = 54;
        } else {
          x = t.center.dx - childSize.width / 2;
          y = t.bottom + 14;
          if (y + childSize.height > size.height - pad) {
            y = t.top - childSize.height - 14;
          }
        }
      case _BubblePlacement.autoAbove:
        final t = targetRect;
        if (t == null) {
          x = (size.width - childSize.width) / 2;
          y = 54;
        } else {
          x = t.center.dx - childSize.width / 2;
          y = t.top - childSize.height - 18;
          if (y < pad) {
            y = t.bottom + 14;
          }
        }
    }

    x = _clampD(x, pad, math.max(pad, size.width - childSize.width - pad));
    y = _clampD(y, pad, math.max(pad, size.height - childSize.height - pad));
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_BubbleLayoutDelegate oldDelegate) {
    return oldDelegate.placement != placement ||
        oldDelegate.targetRect != targetRect ||
        oldDelegate.maxWidth != maxWidth;
  }
}

class _SpotlightPainter extends CustomPainter {
  final Rect? targetRect;
  final Color accent;
  final double pulse;
  final double dimAlpha;

  const _SpotlightPainter({
    required this.targetRect,
    required this.accent,
    required this.pulse,
    required this.dimAlpha,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final target = targetRect;
    if (target == null) {
      canvas.drawPath(
        full,
        Paint()..color = Colors.black.withValues(alpha: dimAlpha),
      );
      return;
    }

    final holeRect = target.inflate(6 + pulse * 2);
    final hole = Path()
      ..addRRect(RRect.fromRectAndRadius(holeRect, const Radius.circular(20)));
    final scrim = Path.combine(PathOperation.difference, full, hole);
    canvas.drawPath(
      scrim,
      Paint()..color = Colors.black.withValues(alpha: dimAlpha),
    );

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = accent.withValues(alpha: 0.28 + 0.22 * pulse)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(holeRect, const Radius.circular(20)),
      glow,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(holeRect, const Radius.circular(20)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = accent,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter oldDelegate) {
    return oldDelegate.targetRect != targetRect ||
        oldDelegate.accent != accent ||
        oldDelegate.pulse != pulse ||
        oldDelegate.dimAlpha != dimAlpha;
  }
}

/// Row of tiny step dots shown inside the live tutorial bubble so players can
/// see how far along the tutorial they are.
class _LiveStepProgress extends StatelessWidget {
  final int stepIndex;
  final int stepCount;
  final Color accent;

  const _LiveStepProgress({
    required this.stepIndex,
    required this.stepCount,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < stepCount; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            width: i == stepIndex ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == stepIndex
                  ? accent
                  : i < stepIndex
                      ? accent.withValues(alpha: 0.45)
                      : Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

/// One-shot cinematic flourish on each tutorial step: a diagonal light sweep
/// across the screen plus a small spark burst around the highlighted control.
class _StepSweepPainter extends CustomPainter {
  final double progress;
  final Color accent;
  final Offset burstCenter;

  const _StepSweepPainter({
    required this.progress,
    required this.accent,
    required this.burstCenter,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);

    final travel = Curves.easeInOutCubic.transform(p);
    final bandWidth = size.width * 0.36;
    final x = -bandWidth + (size.width + bandWidth * 2) * travel;
    final rect = Rect.fromLTWH(x, 0, bandWidth, size.height);
    final sweepPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          accent.withValues(alpha: 0.0),
          accent.withValues(alpha: 0.16),
          Colors.white.withValues(alpha: 0.10),
          accent.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.35, 0.55, 1.0],
      ).createShader(rect);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.32);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(
      Rect.fromLTWH(x, -size.height * 0.6, bandWidth, size.height * 2.2),
      sweepPaint,
    );
    canvas.restore();

    if (p < 0.6) {
      final t = Curves.easeOutCubic.transform((p / 0.6).clamp(0.0, 1.0));
      final alpha = (1 - t) * 0.85;
      for (var i = 0; i < 12; i++) {
        final angle = i * (2 * math.pi / 12) + 0.3;
        final distance = 12 + t * 44;
        final dot = burstCenter +
            Offset(math.cos(angle) * distance, math.sin(angle) * distance);
        final radius = (i.isEven ? 2.6 : 1.7) * (0.55 + 0.45 * (1 - t));
        canvas.drawCircle(
          dot,
          radius,
          Paint()
            ..color = (i.isEven ? accent : Colors.white)
                .withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StepSweepPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accent != accent ||
        oldDelegate.burstCenter != burstCenter;
  }
}
