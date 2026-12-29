import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v6_models.dart';
import '../services/rituals_and_quiz_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Midnight Campus Quiz Duel & Campus Time Capsule UI
/// ----------------------------------------------------------------------------
class MidnightQuizDuelScreen extends StatefulWidget {
  const MidnightQuizDuelScreen({super.key, required this.myFakeName});
  final String myFakeName;

  @override
  State<MidnightQuizDuelScreen> createState() => _MidnightQuizDuelScreenState();
}

class _MidnightQuizDuelScreenState extends State<MidnightQuizDuelScreen> {
  final RitualsAndQuizService _service = RitualsAndQuizService();
  final Stopwatch _watch = Stopwatch();

  bool _playing = false;
  bool _finished = false;
  int _qIdx = 0;
  int _correct = 0;
  int _finalScore = 0;
  int? _picked;

  void _startDuel() {
    HapticFeedback.mediumImpact();
    _watch
      ..reset()
      ..start();
    setState(() {
      _playing = true;
      _finished = false;
      _qIdx = 0;
      _correct = 0;
      _finalScore = 0;
      _picked = null;
    });
  }

  Future<void> _pickOption(int idx) async {
    if (_picked != null) return;
    final q = RitualsAndQuizService.questionBank[_qIdx];
    final isRight = idx == q.correctIndex;
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _picked = idx;
      if (isRight) _correct++;
    });

    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;

    if (_qIdx + 1 < RitualsAndQuizService.questionBank.length) {
      setState(() {
        _qIdx++;
        _picked = null;
      });
    } else {
      _watch.stop();
      final elapsed = _watch.elapsedMilliseconds;
      final score = RitualsAndQuizService.computeDuelScore(
        correctCount: _correct,
        elapsedMs: elapsed,
      );
      setState(() {
        _playing = false;
        _finished = true;
        _finalScore = score;
      });
      await _service.submitQuizScore(
        fakeName: widget.myFakeName,
        score: score,
        elapsedMs: elapsed,
        correctCount: _correct,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Midnight Quiz Duel', style: display(24)),
      ),
      body: _playing ? _buildActiveQuestion() : _buildLobbyAndLeaderboard(),
    );
  }

  Widget _buildActiveQuestion() {
    final q = RitualsAndQuizService.questionBank[_qIdx];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Question ${_qIdx + 1}/${RitualsAndQuizService.questionBank.length} • ${q.category}',
            style: body(12, color: C.brass),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: C.line),
            ),
            child: Text(q.prompt, style: display(22)),
          ),
          const SizedBox(height: 18),
          ...List.generate(q.options.length, (i) {
            final selected = _picked == i;
            final isCorrect = i == q.correctIndex;
            Color border = C.line;
            if (_picked != null) {
              if (isCorrect) border = C.online;
              if (selected && !isCorrect) border = C.danger;
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _pickOption(i),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: border, width: 1.4),
                  ),
                  child: Text(q.options[i], style: body(15, color: C.fg)),
                ),
              ),
            );
          }),
          if (_picked != null) ...[
            const SizedBox(height: 8),
            Text(q.explanation, style: body(13, color: C.muted)),
          ],
        ],
      ),
    );
  }

  Widget _buildLobbyAndLeaderboard() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: C.brass, width: 1.3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _finished ? 'Duel Complete: $_finalScore pts' : '2-Minute Rapid Fire',
                style: display(24, color: C.brass),
              ),
              const SizedBox(height: 6),
              Text(
                _finished
                    ? 'You nailed $_correct/${RitualsAndQuizService.questionBank.length}. Score posted to this week\'s anonymous leaderboard!'
                    : 'Mix of high-yield MBBS trivia and GMCS campus lore. Faster answers earn speed bonuses.',
                style: body(13, color: C.muted),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: C.brass,
                    foregroundColor: C.brassInk,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _startDuel,
                  child: Text(_finished ? 'Play Again' : 'Start 2-Min Duel'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'WEEKLY LEADERBOARD (${RitualsAndQuizService.currentWeekKey()})',
          style: body(12, color: C.brass),
        ),
        const SizedBox(height: 10),
        StreamBuilder<List<QuizLeaderboardEntry>>(
          stream: _service.watchWeeklyLeaderboard(),
          builder: (context, snap) {
            final entries = snap.data ?? const [];
            if (entries.isEmpty) {
              return Text('No runs logged this week yet.',
                  style: body(13, color: C.muted),);
            }
            return Column(
              children: List.generate(entries.length, (i) {
                final e = entries[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: i == 0 ? C.brass : C.line),
                  ),
                  child: Row(
                    children: [
                      Text('#${i + 1}',
                          style: display(18, color: i == 0 ? C.brass : C.muted),),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(e.fakeName, style: body(15, color: C.fg)),
                      ),
                      Text('${e.bestScore} pts',
                          style: body(14, color: C.online),),
                    ],
                  ),
                );
              }),
            );
          },
        ),
      ],
    );
  }
}

/// Sealed Campus Time Capsule Screen.
class TimeCapsuleScreen extends StatefulWidget {
  const TimeCapsuleScreen({super.key});

  @override
  State<TimeCapsuleScreen> createState() => _TimeCapsuleScreenState();
}

class _TimeCapsuleScreenState extends State<TimeCapsuleScreen> {
  final RitualsAndQuizService _service = RitualsAndQuizService();
  StreamSubscription<List<TimeCapsuleEntry>>? _publicSub;
  StreamSubscription<List<TimeCapsuleEntry>>? _mineSub;
  List<TimeCapsuleEntry> _public = const [];
  List<TimeCapsuleEntry> _mine = const [];

  @override
  void initState() {
    super.initState();
    _publicSub = _service.watchTimeCapsules().listen(
      (v) {
        if (mounted) setState(() => _public = v);
      },
      onError: (_) {},
    );
    _mineSub = _service.watchMySealedCapsules().listen(
      (v) {
        if (mounted) setState(() => _mine = v);
      },
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    _publicSub?.cancel();
    _mineSub?.cancel();
    super.dispose();
  }

  List<TimeCapsuleEntry> get _merged {
    final map = <String, TimeCapsuleEntry>{};
    for (final entry in _public) {
      map[entry.id] = entry;
    }
    for (final entry in _mine) {
      map[entry.id] = entry;
    }
    final list = map.values.toList()
      ..sort((a, b) => a.unlockAt.compareTo(b.unlockAt));
    return list;
  }

  void _openSealSheet(BuildContext context, RitualsAndQuizService service) {
    final msgCtrl = TextEditingController();
    String milestone = 'After Prof Exams';
    int daysAhead = 30;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Seal a Campus Time Capsule', style: display(22)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  ('After Prof Exams', 30),
                  ('Fest Night', 60),
                  ('Convocation Day', 180),
                ].map((pair) {
                  final active = milestone == pair.$1;
                  return ChoiceChip(
                    label: Text(pair.$1),
                    selected: active,
                    selectedColor: C.brass,
                    backgroundColor: C.surface,
                    labelStyle: body(12, color: active ? C.brassInk : C.fg),
                    onSelected: (_) => setModal(() {
                      milestone = pair.$1;
                      daysAhead = pair.$2;
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: msgCtrl,
                maxLines: 4,
                style: body(14, color: C.fg),
                decoration: InputDecoration(
                  hintText: 'Leave an anonymous prediction, confession, or wish for future GMCS...',
                  hintStyle: body(13, color: C.muted),
                  filled: true,
                  fillColor: C.surface2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: C.brass,
                    foregroundColor: C.brassInk,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    if (msgCtrl.text.trim().length < 8) return;
                    await service.sealTimeCapsule(
                      milestoneTitle: milestone,
                      message: msgCtrl.text.trim(),
                      unlockAt: DateTime.now().add(Duration(days: daysAhead)),
                    );
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                  },
                  child: Text('Seal for $daysAhead Days'),
                ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(msgCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Campus Time Capsule', style: display(24)),
        actions: [
          TextButton.icon(
            onPressed: () => _openSealSheet(context, _service),
            icon: Icon(Icons.hourglass_bottom, color: C.brass, size: 18),
            label: Text('Seal', style: body(14, color: C.brass)),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final list = _merged;
          if (list.isEmpty) {
            return Center(
              child: Text(
                'No capsules buried yet. Seal one for after Prof exams!',
                style: body(14, color: C.muted),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, idx) {
              final c = list[idx];
              final open = c.isUnlocked();
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: open ? C.brass : C.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(c.milestoneTitle.toUpperCase(),
                            style: body(11, color: C.brass),),
                        const Spacer(),
                        Text(
                          c.countdownLabel(),
                          style: body(11, color: open ? C.online : C.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      open
                          ? c.message
                          : 'Sealed anonymous note — hidden until milestone unlock.',
                      style: body(15, color: open ? C.fg : C.muted),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
