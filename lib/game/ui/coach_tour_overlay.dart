import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../audio/audio_controller.dart';
import '../audio/sound_effects.dart';
import 'stickman_avatar.dart';

/// Steps of the coach tour. The walkthrough starts on the main game home
/// (level-select) page, opens Settings to explain controls/gestures and the
/// button layout editor, then returns home to finish at PLAY LEVEL. Every
/// step spotlights a real UI control; action steps require tapping the
/// highlighted control, while feature steps advance with GOT IT.
enum CoachTourStep {
  profile,
  shop,
  guide,
  sound,
  dailyStreak,
  settings,
  controls,
  customize,
  buttonPlacement,
  saveLayout,
  levels,
  scoreHistory,
  skills,
  playLevel,
}

extension CoachTourStepInfo on CoachTourStep {
  bool get isActionStep =>
      this == CoachTourStep.settings ||
      this == CoachTourStep.customize ||
      this == CoachTourStep.playLevel;

  String get title {
    switch (this) {
      case CoachTourStep.profile:
        return 'PROFILE & RANK';
      case CoachTourStep.shop:
        return 'COIN SHOP';
      case CoachTourStep.guide:
        return 'HOW TO PLAY';
      case CoachTourStep.sound:
        return 'SOUND';
      case CoachTourStep.dailyStreak:
        return 'DAILY STREAK';
      case CoachTourStep.settings:
        return 'SETTINGS';
      case CoachTourStep.controls:
        return 'CHOOSE CONTROLS';
      case CoachTourStep.customize:
        return 'CUSTOMIZE BUTTONS';
      case CoachTourStep.buttonPlacement:
        return 'MOVE & RESIZE';
      case CoachTourStep.saveLayout:
        return 'SAVE YOUR LAYOUT';
      case CoachTourStep.levels:
        return 'LEVELS';
      case CoachTourStep.scoreHistory:
        return 'SCORE HISTORY';
      case CoachTourStep.skills:
        return 'SKILLS';
      case CoachTourStep.playLevel:
        return 'READY TO RUN?';
    }
  }

  String get message {
    switch (this) {
      case CoachTourStep.profile:
        return 'Score points to climb ranks. Tap your avatar to see progress.';
      case CoachTourStep.shop:
        return 'Coins buy skills and upgrades. Tap the coin badge to open the shop.';
      case CoachTourStep.guide:
        return 'The Guide explains every obstacle, pickup, and move.';
      case CoachTourStep.sound:
        return 'Tap the speaker to turn music and sound effects on or off.';
      case CoachTourStep.dailyStreak:
        return 'Come back every day to keep your streak and earn rewards!';
      case CoachTourStep.settings:
        return 'Tap SETTINGS to change controls, button layout, sound, and more.';
      case CoachTourStep.controls:
        return 'Pick BUTTONS for tap controls, or GESTURES: swipe up to jump, swipe down to crawl, tap to smash.';
      case CoachTourStep.customize:
        return 'In BUTTONS mode, tap CUSTOMIZE to move and resize your buttons.';
      case CoachTourStep.buttonPlacement:
        return 'Drag JUMP, CRAWL, or SMASH to move it. Tap − or + to resize it.';
      case CoachTourStep.saveLayout:
        return 'Tap SAVE CHANGES to keep your layout. RESET puts every button back.';
      case CoachTourStep.levels:
        return 'Swipe the cards to pick a level. Each one is a new world!';
      case CoachTourStep.scoreHistory:
        return 'Check your best scores and recent runs here.';
      case CoachTourStep.skills:
        return 'Unlock skills and legendary powers to boost your runs!';
      case CoachTourStep.playLevel:
        return 'Tap PLAY LEVEL to start your first run!';
    }
  }

  IconData get icon {
    switch (this) {
      case CoachTourStep.profile:
        return Icons.military_tech_rounded;
      case CoachTourStep.shop:
        return Icons.monetization_on_rounded;
      case CoachTourStep.guide:
        return Icons.menu_book_rounded;
      case CoachTourStep.sound:
        return Icons.volume_up_rounded;
      case CoachTourStep.dailyStreak:
        return Icons.local_fire_department_rounded;
      case CoachTourStep.settings:
        return Icons.settings_rounded;
      case CoachTourStep.controls:
        return Icons.gesture_rounded;
      case CoachTourStep.customize:
        return Icons.tune_rounded;
      case CoachTourStep.buttonPlacement:
        return Icons.open_with_rounded;
      case CoachTourStep.saveLayout:
        return Icons.save_rounded;
      case CoachTourStep.levels:
        return Icons.map_rounded;
      case CoachTourStep.scoreHistory:
        return Icons.emoji_events_rounded;
      case CoachTourStep.skills:
        return Icons.auto_awesome_rounded;
      case CoachTourStep.playLevel:
        return Icons.play_arrow_rounded;
    }
  }

  String get actionHint {
    switch (this) {
      case CoachTourStep.settings:
        return 'TAP SETTINGS';
      case CoachTourStep.customize:
        return 'TAP CUSTOMIZE';
      case CoachTourStep.playLevel:
        return 'TAP PLAY LEVEL';
      default:
        return '';
    }
  }

  /// Message for the current control scheme. In GESTURES mode the button
  /// editor is disabled, so the customize step explains how to enable it.
  String messageFor({required bool buttonsMode}) {
    if (!buttonsMode && this == CoachTourStep.customize) {
      return 'Customize buttons works in BUTTONS mode only. Pick BUTTONS to '
          'move and resize your buttons.';
    }
    return message;
  }

  /// True when this step requires the player to tap a highlighted control.
  /// The customize step is a plain tip in GESTURES mode because CUSTOMIZE is
  /// disabled there.
  bool isActionFor({required bool buttonsMode}) {
    if (!isActionStep) return false;
    if (!buttonsMode && this == CoachTourStep.customize) return false;
    return true;
  }
}

const Color _kCoachYellow = Color(0xFFFFD700);
const Color _kCoachCyan = Color(0xFF4DD8FF);

double _clampD(double value, double min, double max) {
  if (max <= min) return min;
  return value.clamp(min, max).toDouble();
}

/// Clash-of-Clans-style frozen-screen coach popup: dims the whole screen,
/// cuts a pulsing spotlight around the real target, bounces a hand pointer
/// toward it, and shows one short dialog bubble at a time. All input outside
/// the highlighted action target and the dialog controls is swallowed so the
/// underlying screen stays frozen.
class CoachTourOverlay extends StatefulWidget {
  final CoachTourStep step;
  final GlobalKey targetKey;
  final bool replay;

  /// False when the player uses GESTURES: the CUSTOMIZE control is disabled,
  /// so that step becomes an informational tip.
  final bool buttonsMode;
  final VoidCallback onNext;
  final VoidCallback onTargetTap;
  final VoidCallback onSkip;

  const CoachTourOverlay({
    super.key,
    required this.step,
    required this.targetKey,
    required this.replay,
    this.buttonsMode = true,
    required this.onNext,
    required this.onTargetTap,
    required this.onSkip,
  });

  @override
  State<CoachTourOverlay> createState() => _CoachTourOverlayState();
}

class _CoachTourOverlayState extends State<CoachTourOverlay>
    with TickerProviderStateMixin {
  final GlobalKey _rootKey = GlobalKey();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  )..repeat(reverse: true);

  /// One-shot cinematic entrance played on every new step.
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  Rect? _lastTargetRect;
  bool _measureScheduled = false;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    _playStepTransition();
    // Routes slide in/out while the tour opens Settings and the button
    // editor. Keep the spotlight glued to the real target throughout those
    // transitions instead of measuring only once.
    _syncTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      final rect = _resolveTargetRect();
      if (rect != _lastTargetRect) {
        setState(() => _lastTargetRect = rect);
      }
    });
  }

  @override
  void didUpdateWidget(covariant CoachTourOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step != widget.step) {
      _playStepTransition();
    }
    if (oldWidget.step != widget.step ||
        oldWidget.targetKey != widget.targetKey) {
      _lastTargetRect = null;
      _scheduleMeasure();
    }
  }

  void _playStepTransition() {
    _transition.forward(from: 0);
    AudioController.effectiveInstance.play(SoundEffect.tutorialWhoosh);
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _transition.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final rect = _resolveTargetRect();
      if (rect != null && rect != _lastTargetRect) {
        setState(() => _lastTargetRect = rect);
      }
    });
  }

  Rect? _resolveTargetRect() {
    final rootObject = _rootKey.currentContext?.findRenderObject();
    final targetObject = widget.targetKey.currentContext?.findRenderObject();
    if (rootObject is! RenderBox || targetObject is! RenderBox) return null;
    if (!rootObject.attached ||
        !rootObject.hasSize ||
        !targetObject.attached ||
        !targetObject.hasSize) {
      return null;
    }
    final topLeft = rootObject.globalToLocal(
      targetObject.localToGlobal(Offset.zero),
    );
    final size = targetObject.size;
    if (size.width <= 0 || size.height <= 0) return null;
    return topLeft & size;
  }

  Color get _accent {
    switch (widget.step) {
      case CoachTourStep.profile:
      case CoachTourStep.guide:
      case CoachTourStep.sound:
      case CoachTourStep.settings:
      case CoachTourStep.controls:
      case CoachTourStep.customize:
      case CoachTourStep.buttonPlacement:
      case CoachTourStep.saveLayout:
      case CoachTourStep.skills:
        return _kCoachCyan;
      default:
        return _kCoachYellow;
    }
  }

  Rect? _clampToScreen(Rect rect, Size screen) {
    final left = _clampD(rect.left, 0, math.max(0, screen.width));
    final top = _clampD(rect.top, 0, math.max(0, screen.height));
    final right = _clampD(rect.right, left, screen.width);
    final bottom = _clampD(rect.bottom, top, screen.height);
    if (right - left < 2 || bottom - top < 2) return null;
    return Rect.fromLTRB(left, top, right, bottom);
  }

  Widget _buildPointer(Rect? target, Size screen, double pulse) {
    if (target == null) return const SizedBox.shrink();
    const pointerSize = 38.0;
    final isLarge =
        target.width > screen.width * 0.5 ||
        target.height > screen.height * 0.45;
    final isTopBar = target.center.dy < screen.height * 0.28;
    final isBottom =
        target.center.dy > screen.height * 0.62 && target.height < 112;

    double x;
    double y;
    double dx = 0;
    double dy = 0;

    if (isLarge) {
      x = target.right - pointerSize - 8;
      y = target.top + 8;
      dy = 4 * pulse;
    } else if (isTopBar) {
      x = target.center.dx - pointerSize / 2;
      y = target.bottom + 2;
      dy = -4 * pulse;
    } else if (isBottom) {
      x = target.center.dx - pointerSize / 2;
      y = target.top - pointerSize - 2;
      dy = 4 * pulse;
    } else if (target.right + pointerSize + 10 <= screen.width) {
      x = target.right + 10;
      y = target.center.dy - pointerSize / 2;
      dx = -4 * pulse;
    } else if (target.left - pointerSize - 10 >= 0) {
      x = target.left - pointerSize - 10;
      y = target.center.dy - pointerSize / 2;
      dx = 4 * pulse;
    } else {
      x = target.center.dx - pointerSize / 2;
      y = target.bottom + 2;
      dy = -4 * pulse;
    }

    x = _clampD(x, 4, math.max(4, screen.width - pointerSize - 4));
    y = _clampD(y, 4, math.max(4, screen.height - pointerSize - 4));

    return Positioned(
      left: x,
      top: y,
      child: IgnorePointer(
        child: Transform.translate(
          offset: Offset(dx, dy),
          child: Container(
            width: pointerSize,
            height: pointerSize,
            decoration: BoxDecoration(
              color: _accent,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: _accent.withValues(alpha: 0.55),
                  blurRadius: 14,
                ),
              ],
            ),
            child: const Icon(
              Icons.touch_app_rounded,
              color: Colors.black,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBubble() {
    final step = widget.step;
    final accent = _accent;
    final action = step.isActionFor(buttonsMode: widget.buttonsMode);
    final total = CoachTourStep.values.length;
    final index = step.index + 1;

    return Container(
      key: const ValueKey('coach-bubble'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xF5131722),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StickmanAvatar(size: 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(step.icon, color: accent, size: 15),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            step.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      step.messageFor(buttonsMode: widget.buttonsMode),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 12.2,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '$index / $total',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (action)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: accent, width: 1.2),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.touch_app_rounded,
                                  color: accent,
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  step.actionHint,
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (action) const SizedBox(width: 4),
                        if (!action) ...[
                          SizedBox(
                            height: 36,
                            child: ElevatedButton(
                              key: const ValueKey('coach-next'),
                              onPressed: widget.onNext,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.black,
                                elevation: 0,
                                minimumSize: const Size(72, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                              child: const Text(
                                'GOT IT',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 11.5,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        SizedBox(
                          height: 36,
                          child: TextButton(
                            key: const ValueKey('coach-skip'),
                            onPressed: widget.onSkip,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white70,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              minimumSize: const Size(44, 36),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              widget.replay ? 'CLOSE' : 'SKIP',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The coach overlay is mounted above the Navigator (MaterialApp.builder),
    // outside any route's Material. Wrap it in a transparent Material so its
    // texts use the normal theme style instead of MaterialApp's red/yellow
    // fallback error text style (yellow double underline under every line).
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screen = constraints.biggest;
          Rect? target = _lastTargetRect ?? _resolveTargetRect();
          if (target == null) _scheduleMeasure();
          target = target == null ? null : _clampToScreen(target, screen);

          return Stack(
            key: _rootKey,
            fit: StackFit.expand,
            children: [
              // Full-screen input barrier + dimmed spotlight. Everything below
              // the overlay stays frozen because taps are swallowed here.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _CoachSpotlightPainter(
                          targetRect: target,
                          pulse: _pulse.value,
                          accent: _accent,
                        ),
                        child: const SizedBox.expand(),
                      );
                    },
                  ),
                ),
              ),
              if (target != null)
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) {
                    return Stack(
                      fit: StackFit.expand,
                      children: [_buildPointer(target, screen, _pulse.value)],
                    );
                  },
                ),
              if (widget.step.isActionFor(buttonsMode: widget.buttonsMode) &&
                  target != null)
                Positioned.fromRect(
                  rect: target.inflate(4).intersect(Offset.zero & screen),
                  child: GestureDetector(
                    key: const ValueKey('coach-target'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onTargetTap,
                    child: const SizedBox.expand(),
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
                        painter: _CoachStepSweepPainter(
                          progress: p,
                          accent: _accent,
                          burstCenter:
                              target?.center ??
                              Offset(screen.width / 2, screen.height * 0.42),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _CoachBubbleLayoutDelegate(targetRect: target),
                  child: AnimatedBuilder(
                    animation: _transition,
                    child: _buildBubble(),
                    builder: (context, child) {
                      final fade = Curves.easeOutCubic.transform(
                        _transition.value,
                      );
                      final pop = Curves.easeOutBack.transform(
                        _transition.value,
                      );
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
            ],
          );
        },
      ),
    );
  }
}

class _CoachBubbleLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect? targetRect;

  const _CoachBubbleLayoutDelegate({required this.targetRect});

  static const double _pad = 8;
  static const double _gap = 44;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: math.min(340, math.max(0, constraints.maxWidth - 24)),
      maxHeight: math.max(0, constraints.maxHeight - 16),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final t = targetRect;
    if (t == null) {
      return Offset(
        (size.width - childSize.width) / 2,
        (size.height - childSize.height) / 2,
      );
    }

    final belowY = t.bottom + _gap;
    final aboveY = t.top - childSize.height - _gap;
    double y;
    if (belowY + childSize.height <= size.height - _pad) {
      y = belowY;
    } else if (aboveY >= _pad) {
      y = aboveY;
    } else {
      // Big target (e.g. the level carousel): pin the bubble to the opposite
      // edge so as much of the highlighted target as possible stays visible.
      y = t.center.dy < size.height / 2
          ? size.height - childSize.height - _pad
          : _pad;
    }

    final x = _clampD(
      t.center.dx - childSize.width / 2,
      _pad,
      math.max(_pad, size.width - childSize.width - _pad),
    );
    y = _clampD(y, _pad, math.max(_pad, size.height - childSize.height - _pad));
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_CoachBubbleLayoutDelegate oldDelegate) {
    return oldDelegate.targetRect != targetRect;
  }
}

class _CoachSpotlightPainter extends CustomPainter {
  final Rect? targetRect;
  final double pulse;
  final Color accent;

  const _CoachSpotlightPainter({
    required this.targetRect,
    required this.pulse,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final scrimPaint = Paint()..color = Colors.black.withValues(alpha: 0.72);
    final target = targetRect;
    if (target == null) {
      canvas.drawPath(full, scrimPaint);
      return;
    }

    final holeRect = target.inflate(7 + pulse * 2);
    final radius = math.min(24.0, holeRect.shortestSide * 0.32);
    final holeRRect = RRect.fromRectAndRadius(
      holeRect,
      Radius.circular(radius),
    );
    final holePath = Path()..addRRect(holeRRect);
    final scrim = Path.combine(PathOperation.difference, full, holePath);
    canvas.drawPath(scrim, scrimPaint);

    // Outer pulsing halo.
    final haloRRect = RRect.fromRectAndRadius(
      holeRect.inflate(4 + pulse * 4),
      Radius.circular(radius + 4),
    );
    canvas.drawRRect(
      haloRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = accent.withValues(alpha: 0.42 * (1 - pulse)),
    );

    // Soft glow + crisp accent ring.
    canvas.drawRRect(
      holeRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = accent.withValues(alpha: 0.26 + 0.2 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawRRect(
      holeRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..color = accent,
    );
  }

  @override
  bool shouldRepaint(_CoachSpotlightPainter oldDelegate) {
    return oldDelegate.targetRect != targetRect ||
        oldDelegate.pulse != pulse ||
        oldDelegate.accent != accent;
  }
}

/// One-shot cinematic flourish on each tour step: a diagonal light sweep
/// across the screen plus a small spark burst around the highlighted control.
class _CoachStepSweepPainter extends CustomPainter {
  final double progress;
  final Color accent;
  final Offset burstCenter;

  const _CoachStepSweepPainter({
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
        final dot =
            burstCenter +
            Offset(math.cos(angle) * distance, math.sin(angle) * distance);
        final radius = (i.isEven ? 2.6 : 1.7) * (0.55 + 0.45 * (1 - t));
        canvas.drawCircle(
          dot,
          radius,
          Paint()
            ..color = (i.isEven ? accent : Colors.white).withValues(
              alpha: alpha,
            ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CoachStepSweepPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accent != accent ||
        oldDelegate.burstCenter != burstCenter;
  }
}
