import 'sync_chip.dart';
import 'scene_backdrop.dart';
import '../models/daily_quest_definitions.dart';
import '../services/run_saver.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/run_mode.dart';
import '../models/ghost_run.dart';
import 'weekly_goal_card.dart';
import 'friends_week_card.dart';
import 'avatar_layer_stack.dart' show kSpriteWidth, kSpriteHeight;
import 'avatar_preview.dart';
import '../constants/app_icons.dart';
import 'block_ui.dart';
import 'mode_select_panel.dart';
import 'pixel_icon.dart';
import 'tutorial_keys.dart';
import '../state/user_doc.dart';

// ═════════════════════════════════════════════════════════════════
//  Roblox-style "Start Session" view
//  Chunky plastic blocks: solid colour, thick dark border, hard
//  (blur-free) drop shadow underneath, extra-bold outlined labels.
// ═════════════════════════════════════════════════════════════════

// ───────────────────────── Palette ─────────────────────────
const _bg         = Color(0xFF232527);
const _panel      = Color(0xFF393B3D);
const _panelEdge  = Color(0xFF0E0F10);
const _track      = Color(0xFF1A1B1C);
const _slate      = Color(0xFF2F3640);
const _slateEdge  = Color(0xFF0B0D10);

const _green      = Color(0xFF00B06F);
const _greenEdge  = Color(0xFF006B44);
const _gold       = Color(0xFFFFB800);
const _goldEdge   = Color(0xFF8A5A00);

const _walk       = Color(0xFF7EE08A); // pastel green

const _sky        = Color(0xFF8FD0FF);

// ───────────────────────── Milestones (Trophy Road) ─────────────────────────

class Milestone {
  final double km;     // total km needed
  final String item;   // reward name
  final String emoji;  // placeholder icon until you have item art
  const Milestone(this.km, this.item, [this.emoji = '📦']);
}

/// TODO: replace with your real rewards. 10 entries = "MILESTONE n / 10".
const List<Milestone> kMilestones = [
  Milestone(1.0,   'Sprout Headband', '🎀'),
  Milestone(5.0,   'Trail Sneakers', '👟'),
  Milestone(10.0,  'Windrunner Gloves', '🧤'),
  Milestone(15.0,  'Slayer Iron Boots', '🥾'),
  Milestone(25.0,  'Obsidian Greaves', '📦'),
  Milestone(40.0,  'Dragon Scale Vest', '🧥'),
  Milestone(60.0,  'Storm Cape', '🧣'),
  Milestone(85.0,  'Phoenix Crown', '👑'),
  Milestone(120.0, 'Titan Gauntlets', '🥊'),
  Milestone(160.0, 'Legend Armor', '🛡️'),
];

// ───────────────────────── The view ─────────────────────────

class PreRunView extends StatelessWidget {
  /// Optional back button (none on the RUN tab: the bottom bar is the way to
  /// the other tabs).
  final VoidCallback? onBack;

  /// Called with the mode the player picked in the Mode Selection overlay.
  final ValueChanged<RunMode> onStart;

  /// Ghost race: the player's own fastest run. Null = none recorded yet.
  final GhostRun? ghost;
  final bool ghostOn;
  final VoidCallback? onGhostToggle;

  const PreRunView({
    super.key,
    this.onBack,
    required this.onStart,
    this.ghost,
    this.ghostOn = false,
    this.onGhostToggle,
  });

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: uid == null ? null : UserDoc.instance.stream,
      initialData: UserDoc.instance.snapshotFor(uid),
      builder: (context, snap) {
        final data = snap.data?.data();
        final totalKm = (data?['total_km'] as num?)?.toDouble() ?? 0.0;

        // Where is the player on the Trophy Road?
        var idx = kMilestones.indexWhere((m) => totalKm < m.km);
        final cleared = idx == -1;
        if (cleared) idx = kMilestones.length - 1;
        final next = kMilestones[idx];
        final prevKm = idx == 0 ? 0.0 : kMilestones[idx - 1].km;
        final progress = cleared
            ? 1.0
            : ((totalKm - prevKm) / (next.km - prevKm)).clamp(0.0, 1.0);
        final remaining = cleared ? 0.0 : next.km - totalKm;

        return ColoredBox(
          color: _bg,
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      children: [
                        const SyncChip(),
                        _buildBanner(
                          milestone: idx + 1,
                          total: kMilestones.length,
                          cleared: cleared,
                          totalKm: totalKm,
                          targetKm: next.km,
                          progress: progress,
                        ),
                        const SizedBox(height: 16),
                        _buildViewport(data),
                        const SizedBox(height: 14),
                        _buildTodayGoal(data),
                        const SizedBox(height: 14),
                        _buildModeHint(data?['stage_records']),
                        const SizedBox(height: 14),
                        const WeeklyGoalCard(),
                        const SizedBox(height: 12),
                        _buildGhostCard(),
                        const SizedBox(height: 12),
                        const FriendsWeekCard(),
                        const SizedBox(height: 14),
                        _buildUnlockSlot(next, remaining, cleared),
                      ],
                    ),
                  ),
                ),
                _buildFooter(context, data?['stage_records'], data?['stage_seen']),
              ],
            ),
          ),
        );
      },
    );
  }

  // ───────────── ghost race opt-in ─────────────

  Widget _buildGhostCard() {
    final g = ghost;
    if (g == null) {
      return Block(
        color: _panel,
        edge: _panelEdge,
        depth: 5,
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: const Row(
          children: [
            PixelIcon(AppIcons.ghost, size: 32),
            SizedBox(width: 10),
            Expanded(
              child: BlockText(
                'GHOST RACE unlocks after your first run of 0.5 km+. You will race your own best!',
                size: 11,
                stroke: 3,
              ),
            ),
          ],
        ),
      );
    }
    return PressBlock(
      color: ghostOn ? const Color(0xFF5B3A9E) : _panel,
      edge: ghostOn ? const Color(0xFF2A1A52) : _panelEdge,
      depth: 5,
      radius: 16,
      padding: const EdgeInsets.all(12),
      onTap: onGhostToggle,
      child: Row(
        children: [
          const PixelIcon(AppIcons.ghost, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BlockText('RACE YOUR GHOST', size: 13, stroke: 3.5),
                const SizedBox(height: 2),
                BlockText(g.label, size: 10, stroke: 2.5,
                    color: const Color(0xFFD7C8FF)),
                const BlockText('Beat it for +${GhostResult.winXp} XP (0.5 km minimum)',
                    size: 9.5, stroke: 2.5, color: Color(0xFFFFD21F)),
              ],
            ),
          ),
          Block(
            color: ghostOn ? _green : const Color(0xFF6B7078),
            edge: ghostOn ? _greenEdge : const Color(0xFF1B1D20),
            depth: 3,
            radius: 10,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: BlockText(ghostOn ? 'ON' : 'OFF', size: 12, stroke: 3),
          ),
        ],
      ),
    );
  }

  // ───────────── top tracker banner ─────────────

  Widget _buildBanner({
    required int milestone,
    required int total,
    required bool cleared,
    required double totalKm,
    required double targetKm,
    required double progress,
  }) {
    return Block(
      key: TutorialKeys.milestone,
      color: _panel,
      edge: _panelEdge,
      depth: 6,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              if (onBack != null) ...[
                PressBlock(
                  color: const Color(0xFFE2E2E2),
                  edge: const Color(0xFF6B6B6B),
                  depth: 4,
                  radius: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  onTap: onBack,
                  child: const Text(
                    '◀',
                    style: TextStyle(
                      color: Color(0xFF232527),
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BlockText('START SESSION', size: 20),
                ),
              ),
              const SizedBox(width: 8),
              // glossy reward box
              Block(
                color: _gold,
                edge: _goldEdge,
                depth: 4,
                radius: 12,
                gloss: true,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                child: IconLabel(
                  iconPath: AppIcons.ranksTrophy,
                  iconSize: 16,
                  gap: 4,
                  label: BlockText(
                    'MILESTONE $milestone / $total',
                    size: 11,
                    stroke: 3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: BlockText(
              cleared
                  ? '🎉 ALL MILESTONES CLEARED!'
                  : '🏃‍♂️ ${totalKm.toStringAsFixed(1)} / ${targetKm.toStringAsFixed(1)} km to unlock next item',
              size: 12,
              stroke: 3,
            ),
          ),
          const SizedBox(height: 8),
          // chunky green loading bar in a thick dark track
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: _track,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _panelEdge, width: 3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: SizedBox(
                height: 22,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOut,
                  builder: (_, v, __) => Stack(
                    fit: StackFit.expand,
                    children: [
                      LinearProgressIndicator(
                        value: v,
                        minHeight: 22,
                        backgroundColor: const Color(0xFF3A3D40),
                        valueColor: const AlwaysStoppedAnimation<Color>(_green),
                      ),
                      Align(
                        alignment: Alignment.topCenter,
                        child: Container(
                          height: 7,
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────── avatar viewport ─────────────

  Widget _buildViewport(Map<String, dynamic>? data) {
    return LayoutBuilder(builder: (context, c) {
      // wide screens get a bigger stage (like the live run); phones fill the row
      final w = c.maxWidth.clamp(0.0, 520.0).toDouble();
      final h = (w * 1.12).clamp(0.0, 520.0).toDouble();

      return Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            key: TutorialKeys.hero,
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: _sky,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _greenEdge, width: 4),
              boxShadow: const [BoxShadow(color: _greenEdge, offset: Offset(0, 8))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // sunny meadow by day, moonlit by night (real clock)
                  const SceneBackdrop(),

                  // the avatar model. World = 286x560: the 286x512 sprite sits
                  // 44px down so tall hair spikes have headroom above it.
                  Padding(
                    padding: EdgeInsets.only(
                        top: 10, bottom: h * SceneBackdrop.grassFraction),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      clipBehavior: Clip.none,
                      child: SizedBox(
                        width: kSpriteWidth,
                        height: kSpriteHeight + 48,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              left: 0,
                              top: 44,
                              width: kSpriteWidth,
                              height: kSpriteHeight,
                              child: AvatarPreview.fromData(
                                data,
                                ownerUid: FirebaseAuth.instance.currentUser?.uid,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // ready tag
                  const Positioned(
                    left: 10,
                    top: 10,
                    child: Block(
                      color: _green,
                      edge: _greenEdge,
                      depth: 3,
                      radius: 10,
                      gloss: true,
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      child: BlockText('\u2694\uFE0F READY', size: 12, stroke: 3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  // ───────────── today's goal ─────────────

  Widget _buildTodayGoal(Map<String, dynamic>? data) {
    final stored = data?['daily_progress_date'] as String? ?? '';
    final same = stored == RunSaver.todayString();
    final dailyKm =
        same ? (data?['daily_progress_km'] as num?)?.toDouble() ?? 0.0 : 0.0;
    final claimed = same && data?['daily_quests_claimed'] is Map
        ? Map<String, dynamic>.from(data!['daily_quests_claimed'] as Map)
        : <String, dynamic>{};

    final total = kDailyQuests.length;
    final done = kDailyQuests.where((q) => claimed[q.id] == true).length;
    final open = kDailyQuests.where((q) => claimed[q.id] != true).toList()
      ..sort((a, b) => a.thresholdKm.compareTo(b.thresholdKm));
    final next = open.isEmpty ? null : open.first;

    final String headline;
    final String sub;
    final double progress;
    if (next == null) {
      headline = 'ALL DAILY QUESTS DONE!';
      sub = 'Great work today. New quests tomorrow.';
      progress = 1.0;
    } else {
      final left = (next.thresholdKm - dailyKm).clamp(0.0, next.thresholdKm);
      headline = next.title.toUpperCase();
      sub = left <= 0
          ? 'Finish a session to claim +${next.coinReward} coins'
          : '${left.toStringAsFixed(2)} km to go  \u2022  +${next.coinReward} coins';
      progress = (dailyKm / next.thresholdKm).clamp(0.0, 1.0).toDouble();
    }

    return Block(
      color: _panel,
      edge: _panelEdge,
      depth: 5,
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const BlockText("\u{1F3AF} TODAY'S GOAL", size: 13, stroke: 3.5),
              const Spacer(),
              BlockText('$done / $total DONE',
                  size: 10, stroke: 3, color: _gold),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: BlockText(headline, size: 12, stroke: 3, maxLines: 1),
              ),
              BlockText('${dailyKm.toStringAsFixed(2)} km today',
                  size: 10, stroke: 2.5, color: const Color(0xFF39FF88)),
            ],
          ),
          const SizedBox(height: 6),
          BlockBar(value: progress, height: 16),
          const SizedBox(height: 6),
          BlockText(sub,
              size: 10, stroke: 2.5, color: const Color(0xFFB8BDC4)),
        ],
      ),
    );
  }

  // ───────────── mode hint (replaces the old WALK / JOG / RUN cards) ─────────────

  Widget _buildModeHint(Object? records) {
    final stars = RunMode.totalStars(records);
    return Block(
      color: _panel,
      edge: _panelEdge,
      depth: 5,
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          const PixelIcon(AppIcons.swords, size: 30),
          const SizedBox(width: 10),
          const Expanded(
            child: BlockText(
              'Tap CHOOSE RUN to choose GOAL MODE (3 levels) or FREE RUN. Clear a level to unlock the next!',
              size: 11,
              stroke: 3,
            ),
          ),
          const SizedBox(width: 8),
          Block(
            color: _gold,
            edge: _goldEdge,
            depth: 4,
            radius: 12,
            gloss: true,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: BlockText('\u2605 $stars/${RunMode.maxStars}', size: 15, stroke: 4),
          ),
        ],
      ),
    );
  }

  // ───────────── next item slot ─────────────

  Widget _buildUnlockSlot(Milestone next, double remaining, bool cleared) {
    return Block(
      color: _slate,
      edge: _slateEdge,
      depth: 6,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          // item display square
          Block(
            color: const Color(0xFF454B54),
            edge: _slateEdge,
            depth: 4,
            radius: 12,
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: 54,
              height: 54,
              child: Center(
                child: const PixelIcon(AppIcons.shopChest, size: 40), // reward chest
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (cleared)
                  const BlockText('All items unlocked! 🎉', size: 14, stroke: 3)
                else ...[
                  Text.rich(
                    TextSpan(
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        height: 1.3,
                      ),
                      children: [
                        const TextSpan(text: 'Next Item: '),
                        TextSpan(
                          text: '${next.item}!',
                          style: const TextStyle(color: _gold),
                        ),
                        TextSpan(text: ' 📦 Unlock at ${next.km.toStringAsFixed(1)} KM.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${remaining.toStringAsFixed(1)} KM to go!',
                    style: const TextStyle(
                      color: _walk,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────── giant action button ─────────────

  Widget _buildFooter(BuildContext context, Object? records, Object? seen) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: _bg,
        border: Border(top: BorderSide(color: _panelEdge, width: 3)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: _FirstModeGate(
            records: records,
            seen: seen,
            onStart: onStart,
            child: PressBlock(
            key: TutorialKeys.playStage,
            color: _green,
            edge: _greenEdge,
            depth: 10,
            radius: 18,
            padding: const EdgeInsets.symmetric(vertical: 20),
            onTap: () async {
              final mode = await showModeSelectPanel(
                context,
                records: records is Map<String, dynamic> ? records : null,
                seen: seen,
              );
              if (mode != null) onStart(mode);
            },
            child: const Center(child: BlockText('▶ CHOOSE RUN', size: 26, stroke: 5)),
          ),
          ),
        ),
      ),
    );
  }
}

/// Wraps the CHOOSE RUN button. When the walkthrough ends for a brand-new
/// hero it opens the Mode panel in "first run" mode (BEGINNER is the only
/// choice, and the panel can't be dismissed).
class _FirstModeGate extends StatefulWidget {
  final Object? records;
  final Object? seen;
  final ValueChanged<RunMode> onStart;
  final Widget child;
  const _FirstModeGate({
    required this.records,
    required this.seen,
    required this.onStart,
    required this.child,
  });

  @override
  State<_FirstModeGate> createState() => _FirstModeGateState();
}

class _FirstModeGateState extends State<_FirstModeGate> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    TutorialKeys.firstModeRequest.addListener(_check);
    if (TutorialKeys.firstModePending) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  @override
  void dispose() {
    TutorialKeys.firstModeRequest.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    if (!mounted || _open || !TutorialKeys.firstModePending) return;
    _open = true;
    TutorialKeys.firstModePending = false;
    final mode = await showModeSelectPanel(
      context,
      records: widget.records is Map<String, dynamic>
          ? widget.records as Map<String, dynamic>
          : null,
      seen: widget.seen,
      firstRun: true,
    );
    _open = false;
    if (mode != null && mounted) widget.onStart(mode);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
