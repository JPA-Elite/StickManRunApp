import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/audio_controller.dart';
import '../audio/sound_effects.dart';
import '../settings/legendary_defs.dart';
import 'coin_amount.dart';
import 'skill_demo_preview.dart';
import '../settings/skill_controller.dart';
import '../settings/skill_defs.dart';
import 'shop_screen.dart';
import 'first_visit_hint.dart';
import 'stickman_avatar.dart';

/// Shared modal chrome matching the in-game pause card: black background
/// with a yellow border and 18px radius.
const Color _modalBg = Colors.black;
const Color _modalBorder = Colors.yellow;
const double _modalBorderWidth = 2;
const double _modalRadius = 18;

/// Shared UI tap feedback for the skills page (click + open/close whoosh),
/// matching the home screen's tap sound. Kept local to avoid a UI import
/// cycle with the app shell.
void _playSkillTap({bool opening = true}) {
  final audio = AudioController.effectiveInstance;
  audio.play(SoundEffect.buttonClick);
  audio.play(opening ? SoundEffect.menuOpen : SoundEffect.menuClose);
}

/// Cinematic arcade-style page for purchasing the always-active skill upgrades
/// and single-purchase legendary skills, funded by coins collected during runs.
class SkillsScreen extends StatefulWidget {
  const SkillsScreen({super.key});

  @override
  State<SkillsScreen> createState() => _SkillsScreenState();
}

class _SkillsScreenState extends State<SkillsScreen> {
  final Color _gold = const Color(0xFFFFD700);
  final Color _crimson = const Color(0xFFFF5C8A);

  int _tabIndex = 0;

  /// Index of the active tab (0 = STANDARD, 1 = LEGENDARY).
  int get _activeTab => _tabIndex;
  set _activeTab(int v) => _tabIndex = v;

  /// Scroll controller for the legendary list so the empty slot shop
  /// affordance can scroll the unowned cards into view.
  final ScrollController _legendaryScroll = ScrollController();

  /// One GlobalKey per legendary definition, used to reveal an unowned card
  /// when an empty slot is tapped.
  final Map<LegendarySkill, GlobalKey> _legendaryCardKeys = {};

  GlobalKey _cardKeyFor(LegendarySkill id) =>
      _legendaryCardKeys.putIfAbsent(id, GlobalKey.new);

  /// The legendary card currently flashing after an empty slot tap, used to
  /// give visible feedback even when the revealed card is already on screen.
  LegendarySkill? _highlightedLegendary;

  Timer? _highlightTimer;

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _legendaryScroll.dispose();
    super.dispose();
  }

  /// Scrolls the legendary shop list so the card for [id] is in view.
  void _revealLegendaryCard(LegendarySkill id) {
    final context = _legendaryCardKeys[id]?.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      alignment: 0.35,
    );
  }

  /// Briefly pulses the shop card for [id] so the player can spot it, even
  /// when the card is already fully visible and no scrolling is needed.
  void _flashLegendary(LegendarySkill id) {
    setState(() => _highlightedLegendary = id);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _highlightedLegendary = null);
    });
  }

  /// Switches the STANDARD / LEGENDARY tab with tap feedback (silent when
  /// re-tapping the already active tab).
  void _switchTab(int index) {
    if (_activeTab == index) return;
    _playSkillTap();
    setState(() => _activeTab = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Simple vertical dusk gradient so the vivid title pops.
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF140B24), Color(0xFF050309)],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 16, 10),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                        tooltip: 'Back',
                        onPressed: () {
                          playPageClose();
                          Navigator.of(context).pop();
                        },
                      ),
                      Expanded(
                        child: Text(
                          'SKILLS',
                          style: const TextStyle(
                            color: Colors.yellow,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            letterSpacing: 1.2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      ListenableBuilder(
                        listenable: SkillController.instance,
                        builder: (context, _) => GestureDetector(
                          onTap: () {
                            // Same open sound as Skills / Score History.
                            final audio = AudioController.effectiveInstance;
                            audio.play(SoundEffect.buttonClick);
                            audio.play(SoundEffect.menuOpen);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ShopScreen(),
                              ),
                            );
                          },
                          child: _HeaderCoins(
                            wallet: SkillController.instance.wallet,
                            coinColor: _gold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.yellow, height: 1),
                Expanded(
                  child: ListenableBuilder(
                    listenable: SkillController.instance,
                    builder: (context, _) {
                      final sc = SkillController.instance;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Tabbed STANDARD / LEGENDARY selector.
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _TabChip(
                                    label: 'STANDARD ♢',
                                    active: _activeTab == 0,
                                    color: _gold,
                                    onTap: () => _switchTab(0),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _TabChip(
                                    label: '★ LEGENDARY',
                                    active: _activeTab == 1,
                                    color: _crimson,
                                    onTap: () => _switchTab(1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _activeTab == 0
                                ? _buildStandard(sc)
                                : _buildLegendary(sc),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStandard(SkillController sc) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        const FirstVisitHint(
          id: 'skills_standard',
          text: 'Owned skills are always ON — spend coins to upgrade them.',
        ),
        ..._pairs([
          for (final def in SkillDef.all) _SkillCard(def: def),
        ], minCardHeight: 168),
      ],
    );
  }

  /// Chunks a list of cards into rows of two so the grid gains vertical space.
  /// A lone leftover card keeps the width of a single grid cell (half-width,
  /// never stretched across the whole row).
  List<Widget> _pairs(List<Widget> cards, {double minCardHeight = 0}) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      final hasSecond = i + 1 < cards.length;
      rows.add(
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = hasSecond
                ? null
                : (constraints.maxWidth - 12) / 2;
            Widget row = Row(
              crossAxisAlignment: minCardHeight > 0
                  ? CrossAxisAlignment.stretch
                  : CrossAxisAlignment.start,
              children: [
                if (hasSecond)
                  Expanded(child: cards[i])
                else
                  SizedBox(width: cardWidth, child: cards[i]),
                if (hasSecond) ...[
                  const SizedBox(width: 12),
                  Expanded(child: cards[i + 1]),
                ],
              ],
            );
            if (minCardHeight > 0) {
              row = IntrinsicHeight(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minCardHeight),
                  child: row,
                ),
              );
            }
            return row;
          },
        ),
      );
      rows.add(const SizedBox(height: 12));
    }
    return rows;
  }

  Widget _buildLegendary(SkillController sc) {
    final firstUnowned = LegendaryDef.all
        .map((d) => d.id)
        .where((id) => !sc.owned.contains(id))
        .firstOrNull;
    return ListView(
      controller: _legendaryScroll,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        FirstVisitHint(
          id: 'skills_legendary',
          text:
              'Equip up to ${SkillController.maxLegendaries} legendaries, '
              'then enter their combos during a run.',
        ),
        // Active legendary loadout: stickman avatar on the left, the two
        // equip slots on the right.
        _LegendaryLoadoutSection(
          sc: sc,
          onEmptySlotTap: firstUnowned == null
              ? null
              : () {
                  _revealLegendaryCard(firstUnowned);
                  _flashLegendary(firstUnowned);
                },
        ),
        const SizedBox(height: 6),
        Text(
          'Own every legendary permanently — use any ${SkillController.maxLegendaries} '
          'for your next run. Using is free.',
          style: TextStyle(
            fontSize: 11,
            height: 1.3,
            color: Colors.white.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 12),
        ..._pairs([
          for (final def in LegendaryDef.all)
            _LegendaryCard(
              key: _cardKeyFor(def.id),
              def: def,
              highlighted: def.id == _highlightedLegendary,
            ),
        ], minCardHeight: 168),
      ],
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _TabChip({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active
              ? color.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.05),
          border: Border.all(
            color: active ? color : Colors.white.withValues(alpha: 0.2),
            width: active ? 1.4 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.4),
                    blurRadius: 14,
                    spreadRadius: 0.5,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}

/// Compact header badge showing the spendable coin wallet: a gold coin icon
/// with the value, right-aligned in the header row.
class _HeaderCoins extends StatelessWidget {
  final int wallet;
  final Color coinColor;

  const _HeaderCoins({required this.wallet, required this.coinColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: coinColor.withValues(alpha: 0.45)),
        color: Colors.white.withValues(alpha: 0.06),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            coinColor.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0.03),
          ],
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.monetization_on, color: coinColor, size: 18),
          const SizedBox(width: 5),
          Text(
            formatCoinAmount(wallet),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled + priced action button (UPGRADE / BUY). Tapping it shows a brief
/// modal loading dialog while [onAction] runs — held for a minimum of ~1s so
/// the player can see the purchase/upgrade is being processed — then runs
/// [onSuccess] (e.g. a confirmation modal) on success.
///
/// The loading dialog is pushed through a captured [NavigatorState] so it stays
/// visible even if this button is replaced by a rebuild while the action runs
/// (buying a legendary immediately flips the card to an EQUIP/ACTIVE state).
class _AsyncActionButton extends StatelessWidget {
  final String label;
  final int cost;
  final Color accent;
  final bool enabled;
  final Future<bool> Function() onAction;
  final Future<void> Function()? onSuccess;

  /// Optional gate shown before the action runs (e.g. an upgrade preview
  /// dialog). When set, the action is skipped unless this resolves true.
  final Future<bool> Function()? onConfirm;

  const _AsyncActionButton({
    required this.label,
    required this.cost,
    required this.accent,
    required this.enabled,
    required this.onAction,
    this.onSuccess,
    this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: enabled
          ? () async {
              AudioController.effectiveInstance.play(SoundEffect.buttonClick);
              if (onConfirm != null && !await onConfirm!()) return;
              if (!context.mounted) return;
              final navigator = Navigator.of(context);
              showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => const _ProcessingDialog(),
              );
              _perform(navigator);
            }
          : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: enabled ? accent : null,
        foregroundColor: enabled ? Colors.black : Colors.white,
        disabledBackgroundColor: Colors.white.withValues(alpha: 0.08),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CoinIcon(size: 12, color: enabled ? Colors.black : Colors.white),
          const SizedBox(width: 4),
          Text(
            '${enabled ? '$label ' : ''}$cost',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> _perform(NavigatorState navigator) async {
    // Hold the loading dialog for at least a second so it is clearly visible.
    final minHold = Future<void>.delayed(const Duration(seconds: 1));
    bool ok;
    try {
      ok = await onAction();
    } finally {
      await minHold;
    }
    if (navigator.canPop()) navigator.pop(); // close the loading dialog
    if (ok && onSuccess != null) {
      await onSuccess!();
    }
  }
}

/// Full-screen loading dialog shown while a purchase/upgrade is processed.
class _ProcessingDialog extends StatelessWidget {
  const _ProcessingDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _modalBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_modalRadius),
        side: const BorderSide(color: _modalBorder, width: _modalBorderWidth),
      ),
      child: const Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Color(0xFFFFD700),
              ),
            ),
            SizedBox(height: 14),
            Text(
              'PROCESSING…',
              style: TextStyle(
                color: Color(0xFFFFD700),
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkillCard extends StatelessWidget {
  final SkillDef def;

  const _SkillCard({required this.def});

  @override
  Widget build(BuildContext context) {
    final sc = SkillController.instance;
    final tier = sc.tierOf(def.id);
    final isMaxed = sc.isMaxed(def.id);
    final cost = sc.nextCost(def.id);
    final canAfford = !isMaxed && sc.wallet >= cost;

    final accent = def.isCombo
        ? const Color(0xFF4DD8FF)
        : const Color(0xFFFFD700);

    final Widget cardBody = Container(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        border: Border.all(
          color: accent.withValues(alpha: isMaxed ? 0.8 : 0.4),
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Text(
                  def.icon,
                  style: TextStyle(
                    color: accent,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      def.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    _TierPips(current: tier, max: def.maxTier, accent: accent),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            def.description,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 6),
          // Current-tier effect stats, mirroring the legendary cards, so a
          // maxed skill still shows what it actually grants (not just MAX).
          Text(
            'Lv ${tier + 1}${isMaxed ? ' · MAX' : ''} · '
            '${_standardTierSummary(def.id, tier)}',
            style: TextStyle(
              color: isMaxed ? accent : Colors.white.withValues(alpha: 0.6),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 12),
          // Pin the action row to the bottom of the card (cards are stretched
          // to equal height in pairs) so the bottom gap matches the top padding
          // instead of leaving a tall empty space under the button.
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isMaxed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'MAX',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1,
                    ),
                  ),
                )
              else
                _AsyncActionButton(
                  label: 'UPGRADE',
                  cost: cost,
                  accent: accent,
                  enabled: canAfford,
                  onConfirm: () => _confirmStandardUpgrade(context, def),
                  onAction: () => SkillController.instance.upgrade(def.id),
                  onSuccess: () async {
                    if (!context.mounted) return;
                    final tier = SkillController.instance.tierOf(def.id);
                    await _showSuccessModal(
                      context,
                      icon: def.icon,
                      title: 'UPGRADED!',
                      message: '${def.name} is now Tier $tier.',
                      accent: accent,
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _playSkillTap();
        _openStandardCardPreview(context, def);
      },
      child: cardBody,
    );
  }
}

class _TierPips extends StatelessWidget {
  final int current;
  final int max;
  final Color accent;

  const _TierPips({
    required this.current,
    required this.max,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < max; i++)
          Container(
            width: 16,
            height: 6,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: i < current
                  ? accent
                  : Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _LegendaryCard extends StatelessWidget {
  final LegendaryDef def;

  /// When true this card is the one revealed by an empty-slot tap and gets a
  /// brief glow/scale pulse until the highlight timer clears it.
  final bool highlighted;

  static const Color _crimson = Color(0xFFFF5C8A);

  const _LegendaryCard({
    super.key,
    required this.def,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final sc = SkillController.instance;
    final owned = sc.hasLegendary(def.id);
    final equipped = sc.isActive(def.id);
    final cost = def.cost;
    final canAfford = !owned && sc.wallet >= cost;

    final Color borderColor = highlighted
        ? _crimson
        : equipped
        ? const Color(0xFFFFD700).withValues(alpha: 0.8)
        : _crimson.withValues(alpha: 0.5);

    final Widget card = Container(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF2A0B18).withValues(alpha: 0.6),
        border: Border.all(color: borderColor, width: highlighted ? 2.4 : 1.2),
        borderRadius: BorderRadius.circular(16),
        boxShadow: highlighted
            ? [
                BoxShadow(
                  color: _crimson.withValues(alpha: 0.6),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _crimson.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(color: _crimson.withValues(alpha: 0.6)),
                ),
                child: Text(
                  def.icon,
                  style: const TextStyle(
                    color: Color(0xFFFFD700),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      def.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                    ),
                    if (owned) ...[
                      const SizedBox(height: 4),
                      _TierPips(
                        current: sc.legendaryTierOf(def.id),
                        max: def.maxTier,
                        accent: const Color(0xFFFFD700),
                      ),
                    ],
                    const SizedBox(height: 5),
                    // Static combo-key preview strip.
                    if (def.combo.isNotEmpty)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _ComboStrip(combo: def.combo),
                      )
                    else
                      Text(
                        def.comboLabel.toUpperCase(),
                        style: TextStyle(
                          color: _crimson,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                  ],
                ),
              ),
              if (highlighted)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _crimson,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'SHOP ★',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w900,
                      fontSize: 8,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            def.description,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
          if (owned) ...[
            const SizedBox(height: 6),
            _LegendaryStats(def: def, tier: sc.legendaryTierOf(def.id)),
          ],
          const SizedBox(height: 12),
          // Pin the action row to the bottom of the card (cards are stretched
          // to equal height in pairs) and keep every button flush right, so
          // side-by-side cards like AUTO-STRIKE / TIME REWIND always align.
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (owned)
                equipped
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'ACTIVE',
                          style: TextStyle(
                            color: Color(0xFFFFD700),
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                            letterSpacing: 1,
                          ),
                        ),
                      )
                    : ElevatedButton(
                        onPressed: () {
                          _playSkillTap();
                          _equipLegendaryFromCard(context, def);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _crimson,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        child: const Text(
                          'USE',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      )
              else
                const Spacer(),
              if (owned && sc.legendaryIsMaxed(def.id))
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'MAX',
                    style: TextStyle(
                      color: Color(0xFFFFD700),
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1,
                    ),
                  ),
                )
              else if (owned)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _AsyncActionButton(
                    label: 'UPGRADE',
                    cost: sc.legendaryNextCost(def.id),
                    accent: const Color(0xFFFFD700),
                    enabled: sc.wallet >= sc.legendaryNextCost(def.id),
                    onConfirm: () => _confirmLegendaryUpgrade(context, def),
                    onAction: () =>
                        SkillController.instance.upgradeLegendary(def.id),
                    onSuccess: () async {
                      if (!context.mounted) return;
                      final tier = SkillController.instance.legendaryTierOf(
                        def.id,
                      );
                      await _showSuccessModal(
                        context,
                        icon: def.icon,
                        title: 'UPGRADED!',
                        message: '${def.name} is now Level ${tier + 1}.',
                        accent: const Color(0xFFFFD700),
                      );
                    },
                  ),
                )
              else
                _AsyncActionButton(
                  label: 'BUY',
                  cost: cost,
                  accent: _crimson,
                  enabled: canAfford,
                  onConfirm: () => _confirmLegendaryBuy(context, def),
                  onAction: () => SkillController.instance.purchase(def.id),
                  onSuccess: () async {
                    if (!context.mounted) return;
                    await _showSuccessModal(
                      context,
                      icon: def.icon,
                      title: 'OWNED!',
                      message:
                          'Bought ${def.name} for $cost◆ — '
                          'use it in your next run.',
                      accent: _crimson,
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );

    final Widget tappableCard = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _playSkillTap();
        _openLegendaryCardPreview(context, def);
      },
      child: card,
    );

    if (!highlighted) return tappableCard;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.0, end: 1.05),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) =>
          Transform.scale(scale: value, child: child),
      child: tappableCard,
    );
  }
}

/// Compact per-tier stat line for an owned legendary: duration, cooldown and
/// damage at the current tier.
class _LegendaryStats extends StatelessWidget {
  final LegendaryDef def;
  final int tier;

  const _LegendaryStats({required this.def, required this.tier});

  @override
  Widget build(BuildContext context) {
    final dm = def.damageMult(tier);
    final dmg = def.damagePerTier > 0 ? ' · ${dm.toStringAsFixed(2)}× dmg' : '';
    return Text(
      'Lv ${tier + 1} · ${def.durationSec(tier).toStringAsFixed(1)}s '
      '· ${def.cooldownSec(tier).toStringAsFixed(0)}s cooldown$dmg',
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.6),
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
      ),
    );
  }
}

/// One level of an upgrade ladder shown in the upgrade preview dialog.
class _UpgradeTier {
  final int level;

  /// Human-readable effect summary at this level.
  final String summary;

  /// Cost in coins to purchase this level (null once owned).
  final int? cost;
  final bool owned;

  /// The level the player can buy right now (highlighted).
  final bool isNext;

  const _UpgradeTier({
    required this.level,
    required this.summary,
    this.cost,
    this.owned = false,
    this.isNext = false,
  });
}

/// Effect summary for a standard skill at [tier] (1..5), derived from the
/// same [SkillConfig] the engine uses at runtime.
String _standardTierSummary(SkillId id, int tier) {
  final c = SkillConfig.fromTiers({id: tier});
  switch (id) {
    case SkillId.coinMagnet:
      return 'Pull ${(c.magnetRangeMult * 100).round()}% · '
          'duration ${(c.magnetDurationMult * 100).round()}%';
    case SkillId.healEfficiency:
      return '+${c.healBonus.toStringAsFixed(0)} HP heals · '
          'start ${c.startLife.toStringAsFixed(0)} HP';
    case SkillId.smashMastery:
      return 'Smash cooldown ${c.smashCooldownSec.toStringAsFixed(2)}s · '
          '+${c.smashMasteryAttack} attack';
    case SkillId.ironFist:
      return '+${c.ironFistAttack} attack power';
    case SkillId.coinBaron:
      return 'Coin ${(c.coinValueMult * 100).round()}% · '
          'score ${(c.scoreMult * 100).round()}%';
    case SkillId.endlessStamina:
      return 'Ramp ${(c.speedRampMult * 100).round()}% · '
          '+${c.endlessStartGraceSec.toStringAsFixed(0)}s grace';
    case SkillId.comboRamp:
      return 'Cap ${c.comboCap} · window ${c.comboWindowSec.toStringAsFixed(1)}s · '
          'max ${c.comboMaxScoreMult.toStringAsFixed(1)}× · '
          '+${c.comboRampAttack} attack';
    case SkillId.perfectLanding:
      return '+${c.perfectLandingBoostPx.toStringAsFixed(0)} px/s · '
          '${c.perfectLandingDurationSec.toStringAsFixed(1)}s burst';
    case SkillId.rebound:
      return '+${c.damageGraceBonus.toStringAsFixed(1)}s hit grace · '
          '+${c.reboundAttack} attack';
    case SkillId.shieldCharge:
      return 'Recharge every ${c.shieldChargeEveryMeters.toStringAsFixed(0)}m · '
          '+${c.shieldChargeAmount.toStringAsFixed(0)} HP';
    case SkillId.overdrive:
      return '${c.overdriveWindowSec.toStringAsFixed(1)}s post-smash invuln · '
          '+${c.overdriveAttack} attack';
    case SkillId.coinStreak:
      return 'Burst every ${c.coinStreakEvery} coins · '
          '${c.coinStreakBurstSec.toStringAsFixed(1)}s magnet';
    // Enum-only value with no purchasable definition or effect.
    case SkillId.fortitude:
      return 'Fortitude';
  }
}

/// Effect summary for a legendary skill at [tier] (1..5).
String _legendaryTierSummary(LegendaryDef def, int tier) {
  final dm = def.damageMult(tier);
  final dmg = def.damagePerTier > 0 ? ' · ${dm.toStringAsFixed(2)}× dmg' : '';
  return '${def.durationSec(tier).toStringAsFixed(1)}s effect · '
      '${def.cooldownSec(tier).toStringAsFixed(0)}s cooldown$dmg';
}

List<_UpgradeTier> _standardUpgradeTiers(SkillDef def, int tier) {
  return [
    for (var l = 1; l <= def.maxTier; l++)
      _UpgradeTier(
        level: l,
        summary: _standardTierSummary(def.id, l),
        cost: l > tier ? def.costs[l - 1] : null,
        owned: l <= tier,
        isNext: l == tier + 1,
      ),
  ];
}

List<_UpgradeTier> _legendaryBuyTiers(LegendaryDef def) {
  return [
    for (var l = 1; l <= def.maxTier; l++)
      _UpgradeTier(
        level: l,
        summary: _legendaryTierSummary(def, l),
        cost: def.costs[l - 1],
        owned: false,
        isNext: l == 1,
      ),
  ];
}

List<_UpgradeTier> _legendaryUpgradeTiers(LegendaryDef def, int tier) {
  return [
    for (var l = 1; l <= def.maxTier; l++)
      _UpgradeTier(
        level: l,
        summary: _legendaryTierSummary(def, l),
        cost: l > tier ? def.costs[l - 1] : null,
        owned: l <= tier,
        isNext: l == tier + 1,
      ),
  ];
}

/// Shows the processing dialog for ~1s while [action] runs, then shows the
/// success modal via [onSuccess] when it succeeds. Used by card-tap preview
/// purchases (the button purchase path lives in [_AsyncActionButton]).
Future<void> _runSkillPurchaseFlow(
  BuildContext context, {
  required Future<bool> Function() action,
  required Future<void> Function() onSuccess,
}) async {
  if (!context.mounted) return;
  final navigator = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _ProcessingDialog(),
  );
  final minHold = Future<void>.delayed(const Duration(seconds: 1));
  bool ok;
  try {
    ok = await action();
  } finally {
    await minHold;
  }
  if (navigator.canPop()) navigator.pop();
  if (ok && context.mounted) {
    await onSuccess();
  }
}

/// Opens the standard skill preview modal when the card body itself is tapped.
/// The modal contains the animated demo + the same tier ladder as the upgrade
/// confirmation; confirming from it runs the purchase flow.
Future<void> _openStandardCardPreview(
  BuildContext context,
  SkillDef def,
) async {
  final sc = SkillController.instance;
  final tier = sc.tierOf(def.id);
  final isMaxed = sc.isMaxed(def.id);
  final cost = isMaxed ? null : sc.nextCost(def.id);
  final accent = def.isCombo
      ? const Color(0xFF4DD8FF)
      : const Color(0xFFFFD700);
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpgradeInfoDialog(
      icon: def.icon,
      name: def.name,
      description: def.description,
      accent: accent,
      cost: cost,
      canAfford: cost != null && sc.wallet >= cost,
      tiers: _standardUpgradeTiers(def, tier),
      demo: SkillDemoPreview.standard(def.id),
    ),
  );
  if (confirmed != true || !context.mounted) return;
  await _runSkillPurchaseFlow(
    context,
    action: () => SkillController.instance.upgrade(def.id),
    onSuccess: () async {
      if (!context.mounted) return;
      final newTier = SkillController.instance.tierOf(def.id);
      await _showSuccessModal(
        context,
        icon: def.icon,
        title: 'UPGRADED!',
        message: '${def.name} is now Tier $newTier.',
        accent: accent,
      );
    },
  );
}

/// Opens the legendary card preview modal when the card body is tapped:
/// unowned cards show BUY + the tier ladder, owned cards show UPGRADE, and
/// maxed cards show a read-only preview with a CLOSE button.
Future<void> _openLegendaryCardPreview(
  BuildContext context,
  LegendaryDef def,
) async {
  final sc = SkillController.instance;
  final owned = sc.hasLegendary(def.id);
  final tier = owned ? sc.legendaryTierOf(def.id) : 0;
  final isMaxed = owned && sc.legendaryIsMaxed(def.id);
  final cost = !owned
      ? def.cost
      : (isMaxed ? null : sc.legendaryNextCost(def.id));
  final accent = owned ? const Color(0xFFFFD700) : const Color(0xFFFF5C8A);
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpgradeInfoDialog(
      icon: def.icon,
      name: def.name,
      description: def.description,
      accent: accent,
      cost: cost,
      canAfford: cost != null && sc.wallet >= cost,
      confirmLabel: owned ? 'UPGRADE' : 'BUY',
      tiers: owned
          ? _legendaryUpgradeTiers(def, tier)
          : _legendaryBuyTiers(def),
      demo: SkillDemoPreview.legendary(def.id),
    ),
  );
  if (confirmed != true || !context.mounted) return;
  if (!owned) {
    await _runSkillPurchaseFlow(
      context,
      action: () => SkillController.instance.purchase(def.id),
      onSuccess: () async {
        if (!context.mounted) return;
        await _showSuccessModal(
          context,
          icon: def.icon,
          title: 'OWNED!',
          message:
              'Bought ${def.name} for ${def.cost}◆ — '
              'use it in your next run.',
          accent: const Color(0xFFFF5C8A),
        );
      },
    );
  } else {
    await _runSkillPurchaseFlow(
      context,
      action: () => SkillController.instance.upgradeLegendary(def.id),
      onSuccess: () async {
        if (!context.mounted) return;
        final newTier = SkillController.instance.legendaryTierOf(def.id);
        await _showSuccessModal(
          context,
          icon: def.icon,
          title: 'UPGRADED!',
          message: '${def.name} is now Level ${newTier + 1}.',
          accent: const Color(0xFFFFD700),
        );
      },
    );
  }
}

/// Shows the upgrade preview dialog for a standard skill; resolves true only
/// when the player confirms the purchase from inside the dialog.
Future<bool> _confirmStandardUpgrade(BuildContext context, SkillDef def) async {
  AudioController.effectiveInstance.play(SoundEffect.menuOpen);
  final sc = SkillController.instance;
  final tier = sc.tierOf(def.id);
  final cost = sc.nextCost(def.id);
  final accent = def.isCombo
      ? const Color(0xFF4DD8FF)
      : const Color(0xFFFFD700);
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpgradeInfoDialog(
      icon: def.icon,
      name: def.name,
      description: def.description,
      accent: accent,
      cost: cost,
      canAfford: sc.wallet >= cost,
      tiers: _standardUpgradeTiers(def, tier),
      demo: SkillDemoPreview.standard(def.id),
    ),
  );
  return confirmed ?? false;
}

/// Shows the upgrade preview dialog for a legendary skill; resolves true only
/// when the player confirms the purchase from inside the dialog.
Future<bool> _confirmLegendaryUpgrade(
  BuildContext context,
  LegendaryDef def,
) async {
  AudioController.effectiveInstance.play(SoundEffect.menuOpen);
  final sc = SkillController.instance;
  final tier = sc.legendaryTierOf(def.id);
  final cost = sc.legendaryNextCost(def.id);
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpgradeInfoDialog(
      icon: def.icon,
      name: def.name,
      description: def.description,
      accent: const Color(0xFFFFD700),
      cost: cost,
      canAfford: sc.wallet >= cost,
      tiers: _legendaryUpgradeTiers(def, tier),
      demo: SkillDemoPreview.legendary(def.id),
    ),
  );
  return confirmed ?? false;
}

/// Shows the purchase confirmation dialog for a legendary skill; resolves
/// true only when the player confirms the buy from inside the dialog.
Future<bool> _confirmLegendaryBuy(
  BuildContext context,
  LegendaryDef def,
) async {
  AudioController.effectiveInstance.play(SoundEffect.menuOpen);
  final sc = SkillController.instance;
  final cost = def.cost;
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpgradeInfoDialog(
      icon: def.icon,
      name: def.name,
      description: def.description,
      accent: const Color(0xFFFF5C8A),
      cost: cost,
      canAfford: sc.wallet >= cost,
      confirmLabel: 'BUY',
      tiers: _legendaryBuyTiers(def),
      demo: SkillDemoPreview.legendary(def.id),
    ),
  );
  return confirmed ?? false;
}

/// Upgrade preview dialog: animated skill demo on the right, and the full
/// tier ladder — what each level grants and what it costs — with the next
/// purchasable level highlighted, plus CANCEL / UPGRADE actions so the player
/// confirms before spending. A null [cost] renders a read-only preview with a
/// single CLOSE action (maxed skills / card taps).
class _UpgradeInfoDialog extends StatelessWidget {
  final String icon;
  final String name;
  final String description;
  final Color accent;
  final int? cost;
  final bool canAfford;
  final List<_UpgradeTier> tiers;

  /// Animated demo widget shown beside the upgrade information.
  final Widget demo;

  /// Action label on the confirm button (`UPGRADE` for upgrades, `BUY` for
  /// first-time legendary purchases).
  final String confirmLabel;

  const _UpgradeInfoDialog({
    required this.icon,
    required this.name,
    required this.description,
    required this.accent,
    required this.cost,
    required this.canAfford,
    required this.tiers,
    required this.demo,
    this.confirmLabel = 'UPGRADE',
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _modalBg,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_modalRadius),
        side: const BorderSide(color: _modalBorder, width: _modalBorderWidth),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          final maxH = constraints.maxHeight;
          final sideBySide = maxW >= 540;
          if (sideBySide) {
            final contentW = maxW > 760 ? 760.0 : maxW;
            final contentH = maxH > 360 ? 360.0 : maxH;
            final compact = contentH < 350;
            return SizedBox(
              width: contentW,
              height: contentH,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 11,
                      child: _buildInfoColumn(
                        context,
                        compact: compact,
                        fillHeight: true,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(flex: 9, child: demo),
                  ],
                ),
              ),
            );
          }

          // Narrow/portrait fallback: demo above the upgrade info, whole
          // dialog scrollable so nothing can overflow on short screens.
          final demoHeight = (maxW * 0.56).clamp(140.0, 230.0);
          return ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 520, maxHeight: maxH),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: demoHeight, child: demo),
                  const SizedBox(height: 12),
                  _buildInfoColumn(context, compact: true, fillHeight: false),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInfoColumn(
    BuildContext context, {
    required bool compact,
    required bool fillHeight,
  }) {
    final tierRows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in tiers) _UpgradeTierRow(tier: t, accent: accent),
      ],
    );

    final buttonLabel = cost == null ? 'CLOSE' : 'CANCEL';
    final actionRow = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          child: Text(
            buttonLabel,
            style: const TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.w800,
              fontSize: 12,
              letterSpacing: 1,
            ),
          ),
        ),
        if (cost != null) ...[
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: canAfford ? () => Navigator.of(context).pop(true) : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.black,
              disabledBackgroundColor: Colors.white.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CoinIcon(
                  size: 12,
                  color: canAfford ? Colors.black : Colors.white,
                ),
                const SizedBox(width: 4),
                Text(
                  '$confirmLabel ${cost!}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    return Column(
      mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(color: accent.withValues(alpha: 0.6)),
              ),
              child: Text(
                icon,
                style: TextStyle(
                  color: accent,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 5 : 8),
        Text(
          description,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 11,
            height: 1.35,
          ),
        ),
        SizedBox(height: compact ? 8 : 12),
        Text(
          'UPGRADE TIERS',
          style: TextStyle(
            color: accent,
            fontWeight: FontWeight.w900,
            fontSize: 10,
            letterSpacing: 1.2,
          ),
        ),
        SizedBox(height: compact ? 4 : 6),
        if (fillHeight)
          Expanded(child: SingleChildScrollView(child: tierRows))
        else
          tierRows,
        SizedBox(height: compact ? 6 : 12),
        actionRow,
      ],
    );
  }
}

/// One row of the upgrade ladder inside [_UpgradeInfoDialog].
class _UpgradeTierRow extends StatelessWidget {
  final _UpgradeTier tier;
  final Color accent;

  const _UpgradeTierRow({required this.tier, required this.accent});

  @override
  Widget build(BuildContext context) {
    final highlight = tier.isNext;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlight
            ? accent.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.04),
        border: Border.all(
          color: highlight
              ? accent.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.1),
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              'LV ${tier.level}',
              style: TextStyle(
                color: tier.owned || highlight ? accent : Colors.white70,
                fontWeight: FontWeight.w900,
                fontSize: 11,
              ),
            ),
          ),
          Expanded(
            child: Text(
              tier.summary,
              style: TextStyle(
                color: highlight
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.65),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (tier.cost != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tier.isNext) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'NEXT',
                      style: TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w900,
                        fontSize: 8,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                CoinAmount(
                  amount: '${tier.cost}',
                  style: const TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
                ),
              ],
            )
          else
            Icon(
              Icons.check_circle,
              size: 14,
              color: accent.withValues(alpha: 0.5),
            ),
        ],
      ),
    );
  }
}

/// Equips an owned-but-unequipped legendary [def] into a slot, for free. When
/// both slots are busy the player first picks which active skill to evict.
Future<void> _equipLegendaryFromCard(
  BuildContext context,
  LegendaryDef def,
) async {
  final sc = SkillController.instance;
  LegendarySkill? replaced;
  if (sc.activeSlotsFull) {
    replaced = await showDialog<LegendarySkill>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EquipReplaceDialog(incoming: def),
    );
    if (replaced == null || !context.mounted) return;
  }
  if (!context.mounted) return;
  final navigator = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _ProcessingDialog(),
  );
  final ok = await sc.equipLegendary(def.id, replaced: replaced);
  await Future<void>.delayed(const Duration(seconds: 1));
  if (navigator.canPop()) navigator.pop();
  if (!ok || !context.mounted) return;
  await _showSuccessModal(
    context,
    icon: def.icon,
    title: 'USED!',
    message: '${def.name} is ready to use — free, for your next run.',
    accent: const Color(0xFFFF5C8A),
  );
}

/// Shows a detail dialog for an equipped legendary [def]. When the player
/// removes it, the skill is unequipped and a success modal is shown.
Future<void> _openLegendaryInfoDialog(
  BuildContext context,
  LegendaryDef def,
) async {
  final removed = await showDialog<bool>(
    context: context,
    builder: (_) => _LegendaryInfoDialog(def: def),
  );
  if (removed != true || !context.mounted) return;
  final navigator = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _ProcessingDialog(),
  );
  await SkillController.instance.unequipLegendary(def.id);
  await Future<void>.delayed(const Duration(seconds: 1));
  if (navigator.canPop()) navigator.pop();
  if (!context.mounted) return;
  await _showSuccessModal(
    context,
    icon: def.icon,
    title: 'REMOVED!',
    message:
        '${def.name} was removed from your active loadout — it stays in '
        'your collection and can be used again for free.',
    accent: const Color(0xFFFF5C8A),
  );
}

/// Cinematic success dialog shown after a skill purchase or upgrade completes:
/// a glowing badge, a headline, the outcome text and a single DONE button.
/// The player must acknowledge it before the screen is interactive again.
Future<void> _showSuccessModal(
  BuildContext context, {
  required String icon,
  required String title,
  required String message,
  required Color accent,
}) async {
  AudioController.effectiveInstance.play(SoundEffect.menuOpen);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Dialog(
      backgroundColor: _modalBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_modalRadius),
        side: const BorderSide(color: _modalBorder, width: _modalBorderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(color: accent.withValues(alpha: 0.6)),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.4),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Text(
                icon,
                style: TextStyle(
                  color: accent,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w900,
                fontSize: 16,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            CoinText(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: const Text(
                  'DONE',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Header loadout shown at the top of the LEGENDARY tab: a stickman avatar on
/// the left, and the two active legendary equip slots on the right. Each slot
/// is either the equipped legendary (tapped for info) or a dashed empty
/// placeholder (tapped to jump to a purchasable card below).
class _LegendaryLoadoutSection extends StatelessWidget {
  final SkillController sc;
  final VoidCallback? onEmptySlotTap;

  const _LegendaryLoadoutSection({required this.sc, this.onEmptySlotTap});

  @override
  Widget build(BuildContext context) {
    final active = [
      for (final def in LegendaryDef.all)
        if (sc.isActive(def.id)) def,
    ];
    final maxSlots = SkillController.maxLegendaries;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFF5C8A).withValues(alpha: 0.08),
        border: Border.all(
          color: const Color(0xFFFF5C8A).withValues(alpha: 0.4),
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const StickmanAvatar(size: 58),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ACTIVE LEGENDARIES',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < maxSlots; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _LegendarySlot(
                            def: i < active.length ? active[i] : null,
                            onTap: i < active.length
                                ? () => _openLegendaryInfoDialog(
                                    context,
                                    active[i],
                                  )
                                : onEmptySlotTap,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One slot in the legendary loadout: either the equipped legendary ([def]
/// set, tapped to show info) or a dashed empty placeholder ([def] null).
class _LegendarySlot extends StatelessWidget {
  final LegendaryDef? def;
  final VoidCallback? onTap;

  const _LegendarySlot({required this.def, this.onTap});

  @override
  Widget build(BuildContext context) {
    final filled = def != null;
    final foreground = filled ? const Color(0xFFFFD700) : Colors.white;

    final Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        filled
            ? Text(
                def!.icon,
                style: const TextStyle(
                  color: Color(0xFFFFD700),
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              )
            : Icon(
                Icons.add_circle_outline,
                color: Colors.white.withValues(alpha: 0.35),
                size: 18,
              ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            filled ? def!.name : 'EMPTY',
            style: TextStyle(
              color: foreground,
              fontWeight: FontWeight.w900,
              fontSize: 9,
              letterSpacing: 0.5,
            ),
          ),
        ),
        const SizedBox(height: 3),
        if (filled)
          Text(
            'TAP FOR INFO',
            style: TextStyle(
              color: foreground.withValues(alpha: 0.5),
              fontSize: 7,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
      ],
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: filled
            ? BoxDecoration(
                color: const Color(0xFFFF5C8A).withValues(alpha: 0.14),
                border: Border.all(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.7),
                  width: 1.2,
                ),
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: filled
            ? content
            : CustomPaint(
                foregroundPainter: _DashedBorderPainter(
                  color: Colors.white.withValues(alpha: 0.35),
                ),
                // Fill the stretched slot height so the empty placeholder is
                // exactly as tall as the filled slot beside it.
                size: Size.infinite,
                child: Center(
                  child: Padding(
                    // Extra vertical breathing room inside the empty
                    // placeholder so it doesn't look cramped top/bottom.
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 8,
                    ),
                    child: content,
                  ),
                ),
              ),
      ),
    );
  }
}

/// Paints a rounded dashed border used by the empty legendary slot.
class _DashedBorderPainter extends CustomPainter {
  final Color color;

  _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)),
      );

    const dashWidth = 5.0;
    const dashSpace = 3.5;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + dashWidth),
          paint,
        );
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Small per-tier stat line shown in the legendary info dialog.
class _LegendaryStatsLine extends StatelessWidget {
  final LegendaryDef def;

  const _LegendaryStatsLine({required this.def});

  @override
  Widget build(BuildContext context) {
    final sc = SkillController.instance;
    final tier = sc.legendaryTierOf(def.id);
    final dm = def.damageMult(tier);
    final dmg = def.damagePerTier > 0 ? ' · ${dm.toStringAsFixed(2)}× dmg' : '';
    return Text(
      'Level ${tier + 1} · ${def.durationSec(tier).toStringAsFixed(1)}s '
      'duration · ${def.cooldownSec(tier).toStringAsFixed(0)}s cooldown$dmg',
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.55),
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.4,
      ),
    );
  }
}

/// Detail dialog for an equipped legendary: shows its icon, name, trigger
/// combo, description and cost, plus a REMOVE action that unequips it from
/// the active loadout (it stays in the collection).
class _LegendaryInfoDialog extends StatelessWidget {
  final LegendaryDef def;

  const _LegendaryInfoDialog({required this.def});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _modalBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_modalRadius),
        side: const BorderSide(color: _modalBorder, width: _modalBorderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF5C8A).withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFF5C8A).withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    def.icon,
                    style: const TextStyle(
                      color: Color(0xFFFFD700),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    def.name,
                    style: const TextStyle(
                      color: Color(0xFFFFD700),
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (def.combo.isNotEmpty) ...[
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: _ComboStrip(combo: def.combo),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              def.description,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            _LegendaryStatsLine(def: def),
            const SizedBox(height: 6),
            CoinText(
              '${def.cost}◆ to buy · ready to use in your next run',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(
                    Icons.remove_circle_outline_rounded,
                    color: Colors.redAccent,
                    size: 18,
                  ),
                  label: const Text(
                    'REMOVE',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5C8A),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                  ),
                  child: const Text(
                    'DONE',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog asking which currently equipped legendary to put away so a newly
/// equipped one can take its slot. Tapping an option returns that skill's id.
class _EquipReplaceDialog extends StatelessWidget {
  final LegendaryDef incoming;

  const _EquipReplaceDialog({required this.incoming});

  @override
  Widget build(BuildContext context) {
    final sc = SkillController.instance;
    final activeDefs = [
      for (final def in LegendaryDef.all)
        if (sc.isActive(def.id)) def,
    ];

    return Dialog(
      backgroundColor: _modalBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_modalRadius),
        side: const BorderSide(color: _modalBorder, width: _modalBorderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'REPLACE ACTIVE SKILL',
              style: const TextStyle(
                color: Color(0xFFFFD700),
                fontWeight: FontWeight.w900,
                fontSize: 14,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Use ${incoming.name} for free. Pick which active skill "
              'to put away — it stays in your collection.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 11,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 12),
            for (final def in activeDefs)
              GestureDetector(
                onTap: () => Navigator.of(context).pop(def.id),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF5C8A).withValues(alpha: 0.18),
                    border: Border.all(
                      color: const Color(0xFFFF5C8A),
                      width: 1.2,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Text(
                        def.icon,
                        style: const TextStyle(
                          color: Color(0xFFFFD700),
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          def.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Text(
                        'ACTIVE',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'CANCEL',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComboStrip extends StatelessWidget {
  final List<ComboAction> combo;

  const _ComboStrip({required this.combo});

  String _label(ComboAction a) {
    switch (a) {
      case ComboAction.jump:
        return 'JUMP';
      case ComboAction.smash:
        return 'ATTACK';
      case ComboAction.crawl:
        return 'CRAWL';
    }
  }

  String _glyph(ComboAction a) {
    switch (a) {
      case ComboAction.jump:
        return '▲';
      case ComboAction.smash:
        return '★';
      case ComboAction.crawl:
        return '▼';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < combo.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                '·',
                style: TextStyle(
                  color: Color(0xFF555555),
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          _ComboKey(
            glyph: _glyph(combo[i]),
            label: _label(combo[i]),
            color: const Color(0xFFFF5C8A),
          ),
        ],
      ],
    );
  }
}

class _ComboKey extends StatelessWidget {
  final String glyph;
  final String label;
  final Color color;

  const _ComboKey({
    required this.glyph,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.3),
        border: Border.all(color: color, width: 1.2),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            glyph,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}
