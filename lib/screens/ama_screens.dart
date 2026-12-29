import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/exceptions.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/repo.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';

/// Hot Seat Anonymous AMA Feed: any student can start a 24-hour Q&A thread.
class AmaFeedScreen extends StatefulWidget {
  const AmaFeedScreen({super.key});

  @override
  State<AmaFeedScreen> createState() => _AmaFeedScreenState();
}

class _AmaFeedScreenState extends State<AmaFeedScreen> {
  late final AppController c;
  late final Repo repo;
  StreamSubscription<List<AmaThread>>? _sub;
  List<AmaThread> _amas = const [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    _sub = repo.amasStream().listen(
      (v) {
        if (mounted) {
          setState(() {
            _loading = false;
            _amas = v;
          });
        }
      },
      onError: (Object e) {
        if (mounted) {
          setState(() {
            _loading = false;
            _error = humanError(e);
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _startAma() async {
    final me = c.me;
    if (me == null) return;
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
        ),
        title: Text('Take the Hot Seat', style: display(22)),
        content: TextField(
          controller: ctl,
          maxLength: 140,
          autofocus: true,
          style: body(15),
          decoration: const InputDecoration(
            hintText: 'e.g. Final year MBBS — ask me anything',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Start AMA'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final err = await guarded(() => repo.createAma(me, ctl.text));
      if (mounted && err != null) setState(() => _error = err);
    }
    ctl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return CampusScaffold(
      title: '🔥 Hot Seat AMAs',
      subtitle: 'Anonymous Q&A · Only answered questions go public',
      isOffline: app.isOffline,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: FilledButton(
              onPressed: _startAma,
              child: const Text('Host a 24h AMA'),
            ),
          ),
          Expanded(
            child: _loading
                ? loadingNote()
                : _amas.isEmpty
                    ? emptyNote(
                        'No active Hot Seat AMAs yet. Be the first to host one!',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _amas.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          final ama = _amas[i];
                          final isHost = ama.hostUid == repo.uid;
                          return Material(
                            color: C.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(kRadius),
                              side: BorderSide(
                                color: isHost
                                    ? C.brass.withValues(alpha: 0.6)
                                    : C.line,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(kRadius),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => AmaDetailScreen(ama: ama),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${ama.hostName.toUpperCase()}${isHost ? ' (YOU)' : ''} · ${prettyTime(ama.createdAt)}',
                                      style: label(),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(ama.title, style: display(20)),
                                    const SizedBox(height: 8),
                                    Text(
                                      '${ama.answeredCount} answered · Tap to ask anonymously →',
                                      style: body(13, color: C.muted),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error, style: body(14, color: C.danger)),
            ),
        ],
      ),
    );
  }
}

class AmaDetailScreen extends StatefulWidget {
  const AmaDetailScreen({super.key, required this.ama});
  final AmaThread ama;

  @override
  State<AmaDetailScreen> createState() => _AmaDetailScreenState();
}

class _AmaDetailScreenState extends State<AmaDetailScreen> {
  late final AppController c;
  late final Repo repo;
  StreamSubscription<List<AmaQuestion>>? _sub;
  List<AmaQuestion> _questions = const [];
  String _error = '';

  bool get _isHost => widget.ama.hostUid == repo.uid;

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    _sub = repo.amaQuestionsStream(widget.ama.id, isHost: _isHost).listen(
      (v) {
        if (mounted) setState(() => _questions = v);
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = humanError(e));
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _answer(AmaQuestion q) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
        ),
        title: Text('Answer anonymously', style: display(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(q.question, style: body(14, color: C.muted)),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              minLines: 2,
              maxLines: 5,
              autofocus: true,
              style: body(15),
              decoration: const InputDecoration(hintText: 'Your answer…'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Publish'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final err = await guarded(
        () => repo.answerAmaQuestion(widget.ama.id, q.id, ctl.text),
      );
      if (mounted && err != null) setState(() => _error = err);
    }
    ctl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return CampusScaffold(
      title: widget.ama.hostName,
      subtitle: widget.ama.title,
      isOffline: app.isOffline,
      child: Column(
        children: [
          Expanded(
            child: _questions.isEmpty
                ? emptyNote(
                    _isHost
                        ? 'Waiting for anonymous questions to drop in.'
                        : 'No answered questions yet. Ask the first one below!',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _questions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final q = _questions[i];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: C.surface,
                          borderRadius: BorderRadius.circular(kRadius),
                          border: Border.all(
                            color: q.answered ? C.line : C.brass,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              q.answered
                                  ? 'ANONYMOUS ASKED · ${prettyTime(q.createdAt)}'
                                  : 'UNANSWERED (PRIVATE TO YOU)',
                              style: label(),
                            ),
                            const SizedBox(height: 6),
                            Text(q.question, style: body(15.5, weight: FontWeight.w500)),
                            if (q.answered) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: C.surface2,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  q.answerText,
                                  style: body(15, height: 1.4),
                                ),
                              ),
                            ] else if (_isHost) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(110, 38),
                                    ),
                                    onPressed: () => _answer(q),
                                    child: const Text('Answer'),
                                  ),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: () => guarded(
                                      () => repo.deleteAmaQuestion(
                                        widget.ama.id,
                                        q.id,
                                      ),
                                    ),
                                    child: Text(
                                      'Skip',
                                      style: body(13.5, color: C.muted),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(_error, style: body(14, color: C.danger)),
            ),
          if (!_isHost)
            Composer(
              placeholder: 'Ask ${widget.ama.hostName} anonymously…',
              max: 300,
              draftKey: 'ama_${widget.ama.id}',
              onSend: (text) =>
                  guarded(() => repo.askAmaQuestion(widget.ama.id, text)),
            ),
        ],
      ),
    );
  }
}
