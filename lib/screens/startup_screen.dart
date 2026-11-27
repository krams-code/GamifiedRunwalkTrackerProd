import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../constants/app_icons.dart';
import '../services/run_saver.dart';
import '../state/evolution_state.dart';
import '../widgets/block_ui.dart';
import '../widgets/lottie_fx.dart';
import '../widgets/pixel_icon.dart';

/// Guards each required read against a failed, replaced, or exited attempt.
class StartupAttempt {
  bool _active = true;
  bool get active => _active;
  void cancel() => _active = false;
  void check() {
    if (!_active) throw StateError('Startup attempt stopped.');
  }
}

/// One progress screen for required profile checks. Failures stay stopped
/// until Retry; optional artwork and saved-run sync start after success.
class StartupGate<T> extends StatefulWidget {
  final String uid;
  final Future<T> Function(StartupAttempt attempt) load;
  final Widget Function(BuildContext context, T data) builder;
  final Duration timeout;

  /// Optional warm-up override, useful for isolated startup tests.
  final Future<void> Function()? warmUp;
  const StartupGate({
    super.key,
    required this.uid,
    required this.load,
    required this.builder,
    this.timeout = const Duration(seconds: 12),
    this.warmUp,
  });

  @override
  State<StartupGate<T>> createState() => _StartupGateState<T>();
}

class _Task {
  final String label;
  final double weight;
  final Duration timeout;
  final bool critical; // failing this means the app has no data to show
  final Future<void> Function() run;
  const _Task(this.label, this.weight, this.timeout, this.critical, this.run);
}

class _StartupGateState<T> extends State<StartupGate<T>> {
  late T _data;
  double _target = 0.03;
  double _creep = 0.03;
  String _status = 'STARTING...';
  bool _ready = false;
  bool _exited = false;
  bool _failed = false;
  StartupAttempt? _attempt;
  Timer? _creepT;

  @override
  void initState() {
    super.initState();
    // start after the first frame: precacheImage needs a laid-out context
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _attempt?.cancel();
    _cancelTimers();
    super.dispose();
  }

  void _cancelTimers() {
    _creepT?.cancel();
  }

  Future<void> _precacheAll(List<String> paths) async {
    for (final p in paths) {
      if (!mounted) return;
      try {
        await precacheImage(AssetImage(p), context);
      } catch (_) {}
    }
  }

  List<_Task> _tasks() => [
    _Task(
      'PREPARING YOUR HERO...',
      3,
      const Duration(seconds: 15),
      false,
      () async {
        EvolutionState.instance.start();
        if (!mounted) return;
        await EvolutionState.instance.precacheBodies(context);
      },
    ),
    _Task('LOADING ICONS...', 2, const Duration(seconds: 15), false, () {
      return _precacheAll([
        ...AppIcons.runFrames,
        AppIcons.coin,
        AppIcons.gem,
        AppIcons.star,
        AppIcons.starEmpty,
        AppIcons.lock,
        AppIcons.shopChest,
        AppIcons.gearShield,
        AppIcons.ranksTrophy,
        AppIcons.activityBurst,
      ]);
    }),
    _Task(
      'LOADING EFFECTS...',
      2,
      const Duration(seconds: 15),
      false,
      () async {
        await Future.wait([
          for (final f in const [
            Fx.unlockBurst,
            Fx.confetti,
            Fx.levelBurst,
            Fx.coinSpin,
            Fx.gemPop,
            Fx.runLoader,
            Fx.pointingHand,
            Fx.arrowBounce,
          ])
            AssetLottie(f).load().then<void>((_) {}).catchError((_) {}),
        ]);
      },
    ),
    _Task(
      'SYNCING YOUR RUNS...',
      1,
      const Duration(seconds: 6),
      false,
      () async {
        await RunOutbox.flush(widget.uid);
      },
    ),
  ];

  bool _current(StartupAttempt attempt) =>
      mounted && identical(attempt, _attempt) && attempt.active;

  Future<void> _run() async {
    if (!mounted) return;
    _attempt?.cancel();
    final attempt = StartupAttempt();
    _attempt = attempt;
    _cancelTimers();
    setState(() {
      _target = 0.03;
      _creep = 0.03;
      _ready = false;
      _exited = false;
      _failed = false;
      _status = 'LOADING YOUR PROFILE...';
    });
    _creepT = Timer.periodic(const Duration(milliseconds: 300), (_) {
      if (!_current(attempt) || _ready) return;
      setState(() => _creep += (0.9 - _creep) * 0.04);
    });
    try {
      final data = await widget.load(attempt).timeout(widget.timeout);
      if (!_current(attempt)) return;
      _data = data;
      _cancelTimers();
      // Optional artwork and saved-run sync start only after required reads
      // succeed. They must never restart a failed startup attempt.
      if (widget.warmUp case final warmUp?) {
        unawaited(
          Future<void>.sync(
            warmUp,
          ).timeout(const Duration(seconds: 15)).catchError((Object _) {}),
        );
      } else {
        for (final task in _tasks()) {
          unawaited(
            Future<void>.sync(
              task.run,
            ).timeout(task.timeout).catchError((Object _) {}),
          );
        }
      }
      setState(() {
        _target = 1.0;
        _status = 'READY!';
      });
      await Future<void>.delayed(const Duration(milliseconds: 380));
      if (_current(attempt)) setState(() => _ready = true);
    } catch (error) {
      if (!_current(attempt)) return;
      attempt.cancel();
      _cancelTimers();
      setState(() {
        _failed = true;
        _status = error is TimeoutException
            ? 'CONNECTION TOO SLOW'
            : 'COULD NOT LOAD YOUR PROFILE';
      });
    }
  }

  void _exit() {
    _attempt?.cancel();
    _cancelTimers();
    setState(() => _exited = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_exited) return StartupStoppedView(onRetry: _run);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: _ready
          ? KeyedSubtree(
              key: const ValueKey('app'),
              child: widget.builder(context, _data),
            )
          : StartupView(
              key: const ValueKey('loading'),
              progress: _target > _creep ? _target : _creep,
              status: _status,
              failed: _failed,
              onRetry: _run,
              onExit: _exit,
            ),
    );
  }
}

/// The loading picture: title, runner riding the progress bar, a scrolling
/// strip of game icons, a status line and (when slow) the help message.
class StartupView extends StatefulWidget {
  final double progress; // 0..1
  final String status;
  final bool failed;
  final VoidCallback? onRetry;
  final VoidCallback? onExit;

  const StartupView({
    super.key,
    required this.progress,
    this.status = 'LOADING...',
    this.failed = false,
    this.onRetry,
    this.onExit,
  });

  @override
  State<StartupView> createState() => _StartupViewState();
}

class _StartupViewState extends State<StartupView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scroll = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat();

  static const _tips = [
    'TIP: Clear NOVICE RANK to unlock more modes.',
    'TIP: Hold END SESSION to finish a run.',
    'TIP: Finish a stage faster for up to 3 stars.',
    'TIP: INTERVAL RUN alternates FAST and EASY.',
    'TIP: No signal? Your run is saved and sent later.',
  ];
  int _tip = 0;
  Timer? _tipT;

  @override
  void initState() {
    super.initState();
    _updateAnimation();
  }

  @override
  void didUpdateWidget(covariant StartupView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.failed != widget.failed) _updateAnimation();
  }

  void _updateAnimation() {
    _tipT?.cancel();
    if (widget.failed) {
      _scroll.stop();
      return;
    }
    _scroll.repeat();
    _tipT = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (mounted) setState(() => _tip = (_tip + 1) % _tips.length);
    });
  }

  @override
  void dispose() {
    _tipT?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  static const _strip = [
    AppIcons.coin,
    AppIcons.gem,
    AppIcons.star,
    AppIcons.sneaker,
    AppIcons.medal,
    AppIcons.flag,
    AppIcons.shopChest,
    AppIcons.crown,
  ];

  Widget _scrollingStrip() {
    const size = 30.0, gap = 22.0, span = size + gap;
    final count = _strip.length;
    return SizedBox(
      height: size,
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _scroll,
          builder: (_, __) {
            final dx = -_scroll.value * span * count;
            return OverflowBox(
              alignment: Alignment.centerLeft,
              maxWidth: double.infinity,
              child: Transform.translate(
                offset: Offset(dx, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 4 copies cover any phone / browser width
                    for (var r = 0; r < 4; r++)
                      for (final p in _strip)
                        Padding(
                          padding: const EdgeInsets.only(right: gap),
                          child: PixelIcon(p, size: size),
                        ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _bar(double p) {
    const h = 24.0, runner = 44.0;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return SizedBox(
          height: runner + h - 6,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // track + fill
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: h,
                child: Container(
                  decoration: BoxDecoration(
                    color: Rb.track,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Rb.panelEdge, width: 3),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: p.clamp(0.0, 1.0)),
                        duration: widget.failed
                            ? Duration.zero
                            : const Duration(milliseconds: 350),
                        curve: Curves.easeOut,
                        builder: (_, v, __) => FractionallySizedBox(
                          widthFactor: v,
                          child: Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Rb.green, Rb.neon],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // the runner rides the head of the bar
              TweenAnimationBuilder<double>(
                tween: Tween(end: p.clamp(0.0, 1.0)),
                duration: widget.failed
                    ? Duration.zero
                    : const Duration(milliseconds: 350),
                curve: Curves.easeOut,
                builder: (_, v, __) => Positioned(
                  left: (w - runner) * v,
                  bottom: h - 8,
                  child: widget.failed
                      ? PixelIcon(AppIcons.runFrames.first, size: runner)
                      : const PixelIconAnim(
                          AppIcons.runFrames,
                          size: runner,
                          intervalMs: 170,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pct = (widget.progress * 100).clamp(0, 100).round();
    return Scaffold(
      backgroundColor: Rb.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: BlockText('HAKBANGHERO', size: 34, stroke: 7),
                  ),
                  const SizedBox(height: 4),
                  const BlockText(
                    'RUN. WALK. LEVEL UP.',
                    size: 11,
                    stroke: 3,
                    align: TextAlign.center,
                    color: Rb.neon,
                  ),
                  const SizedBox(height: 28),
                  _bar(widget.progress),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: BlockText(
                          widget.status,
                          size: 11,
                          stroke: 3,
                          align: TextAlign.left,
                        ),
                      ),
                      BlockText('$pct%', size: 13, stroke: 3.5),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _scrollingStrip(),
                  const SizedBox(height: 22),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: BlockText(
                      _tips[_tip],
                      key: ValueKey(_tip),
                      size: 11,
                      stroke: 3,
                      align: TextAlign.center,
                      color: const Color(0xFFD7DADD),
                    ),
                  ),
                  if (widget.failed) ...[
                    const SizedBox(height: 22),
                    Block(
                      color: Rb.slate,
                      edge: Rb.slateEdge,
                      depth: 5,
                      radius: 12,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          BlockText(
                            'LOADING STOPPED',
                            size: 13,
                            stroke: 3.5,
                            align: TextAlign.center,
                            color: Rb.gold,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Loading has stopped. Check your connection and tap Retry. '
                            'Your saved progress stays on this device.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFFD7DADD),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                          if (widget.failed) ...[
                            const SizedBox(height: 10),
                            if (widget.onRetry != null)
                              _btn(
                                'RETRY',
                                Rb.blue,
                                Rb.blueEdge,
                                widget.onRetry,
                              ),
                            if (widget.onExit != null) ...[
                              const SizedBox(height: 8),
                              _btn(
                                'EXIT',
                                Rb.slate,
                                Rb.slateEdge,
                                widget.onExit,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _btn(String label, Color c, Color e, VoidCallback? onTap) =>
      PressBlock(
        color: c,
        edge: e,
        depth: 5,
        radius: 12,
        padding: const EdgeInsets.symmetric(vertical: 12),
        onTap: onTap,
        child: SizedBox(
          width: double.infinity,
          child: Center(child: BlockText(label, size: 14, stroke: 3.5)),
        ),
      );
}

/// An explicit exit leaves startup stopped, without deleting the saved session.
class StartupStoppedView extends StatelessWidget {
  const StartupStoppedView({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Rb.bg,
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BlockText('STARTUP STOPPED', size: 24, stroke: 3),
              const SizedBox(height: 16),
              const Text(
                'You can close the app, or retry when your connection is ready.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: onRetry, child: const Text('RETRY')),
            ],
          ),
        ),
      ),
    ),
  );
}
