import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../core/preferences.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/local_cache.dart';
import '../services/repo.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';
import '../widgets/poll_widgets.dart';
import '../widgets/share_card.dart';
import '../widgets/visual_fx.dart';

enum _ConfessionSort { hot, newest, top }

class ConfessionsScreen extends StatefulWidget {
  const ConfessionsScreen({super.key});

  @override
  State<ConfessionsScreen> createState() => _ConfessionsScreenState();
}

class _ConfessionsScreenState extends State<ConfessionsScreen> {
  late final AppController c;
  late final Repo repo;
  StreamSubscription<List<Post>>? _postsSub;
  StreamSubscription<Set<String>>? _mineSub;
  StreamSubscription<List<CampusPoll>>? _pollSub;

  List<Post> _posts = const [];
  List<CampusPoll> _polls = const [];
  final Map<String, int?> _myVotes = {};
  Set<String> _mine = const {};
  final Set<String> _relatedLocal = {};
  final Set<String> _checkedRelates = {};

  int _sectionTab = 0;
  _ConfessionSort _sort = _ConfessionSort.hot;
  String _selectedTag = 'all';
  int _limit = AppConstants.confessionsPageSize;
  bool _loading = true;
  String _error = '';
  final Map<String, Future<Author?>> _authors = {};

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    c.section = 'confessions';
    unawaited(repo.markRoomOpened('confessions'));

    LocalCache.loadConfessions().then((cached) {
      if (mounted && _posts.isEmpty && cached.isNotEmpty) {
        setState(() {
          _loading = false;
          _posts = cached;
        });
      }
    });

    _subscribePosts();
    _mineSub = repo.mineStream('posts').listen(
      (v) {
        if (mounted) setState(() => _mine = v);
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = humanError(e));
      },
    );
    _pollSub = repo.pollsStream('confessions').listen(
      (v) {
        if (!mounted) return;
        setState(() => _polls = v);
        for (final p in v) {
          if (!_myVotes.containsKey(p.id)) {
            repo.myPollVote(p.id).then((idx) {
              if (mounted) setState(() => _myVotes[p.id] = idx);
            });
          }
        }
      },
      onError: (_) {},
    );
  }

  void _subscribePosts() {
    _postsSub?.cancel();
    _postsSub = repo.postsStream(limit: _limit).listen(
      (v) {
        if (!mounted) return;
        unawaited(LocalCache.saveConfessions(v));
        setState(() {
          _loading = false;
          _posts = v;
        });
        for (final p in v.take(25)) {
          if (_checkedRelates.add(p.id)) {
            repo.hasRelated(p.id).then((yes) {
              if (mounted && yes) setState(() => _relatedLocal.add(p.id));
            });
          }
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

  void _loadMore() {
    setState(() => _limit += AppConstants.confessionsPageStep);
    _subscribePosts();
  }

  @override
  void dispose() {
    c.section = '';
    unawaited(repo.markRoomOpened('confessions'));
    _postsSub?.cancel();
    _mineSub?.cancel();
    _pollSub?.cancel();
    super.dispose();
  }

  Future<Author?> _authorOf(String postId) =>
      _authors.putIfAbsent(postId, () => repo.authorOfPost(postId));

  Future<void> _write() async {
    final me = c.me;
    if (me == null) return;
    if (_sectionTab == 1) {
      await showCreatePollSheet(
        context,
        onCreate: (q, opts) => guarded(
          () => repo.createPoll(
            me: me,
            scope: 'confessions',
            question: q,
            options: opts,
          ),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      barrierColor: C.scrim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _WriteSheet(
        onPost: (text, tag) => guarded(() => repo.sendPost(me, text, tag: tag)),
      ),
    );
  }

  Future<void> _toggleRelate(Post post, {bool burst = false}) async {
    unawaited(HapticFeedback.lightImpact());
    final wasRelated = _relatedLocal.contains(post.id);
    if (burst && !wasRelated) showEmojiBurst(context);
    setState(() {
      if (wasRelated) {
        _relatedLocal.remove(post.id);
      } else {
        _relatedLocal.add(post.id);
      }
    });
    try {
      final nowRelated = await repo.toggleRelate(post.id);
      if (mounted) {
        setState(() {
          if (nowRelated) {
            _relatedLocal.add(post.id);
          } else {
            _relatedLocal.remove(post.id);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (wasRelated) {
            _relatedLocal.add(post.id);
          } else {
            _relatedLocal.remove(post.id);
          }
          _error = humanError(e);
        });
      }
    }
  }

  Future<void> _ownerMenu(Post post) async {
    final author = await _authorOf(post.id);
    if (!mounted) return;
    await showCampusSheet(
      context,
      author?.fakeName ?? 'Confession',
      [
        SheetLine(
          'Delete',
          () async {
            final err = await guarded(() => repo.deletePost(post.id));
            if (mounted && err != null) setState(() => _error = err);
          },
          danger: true,
        ),
        if (author != null && author.uid.isNotEmpty && author.uid != repo.uid)
          SheetLine(
            'Ban',
            () async {
              final ok = await confirmDialog(
                context,
                title: 'Ban ${author.fakeName}?',
                text: 'They lose access until you unban them.',
                yes: 'Ban',
                danger: true,
              );
              if (!ok) return;
              final err = await guarded(
                () => repo.ban(author.uid, fakeName: author.fakeName),
              );
              if (mounted && err != null) setState(() => _error = err);
            },
            danger: true,
          ),
      ],
      onReact: (emoji) =>
          guarded(() => repo.togglePostReaction(post.id, emoji)),
    );
  }

  Future<void> _report(Post post) async {
    final err = await guarded(
      () => repo.report(
        kind: 'confession',
        targetId: post.id,
        preview: post.text,
      ),
    );
    if (!mounted) return;
    showSnack(context, err ?? 'Reported. Thank you.');
  }

  List<Post> _filteredAndSorted() {
    final visible = _posts.where((p) {
      if (p.shadow && !c.isOwner && !_mine.contains(p.id)) return false;
      return _selectedTag == 'all' || p.tag == _selectedTag;
    }).toList();
    final now = DateTime.now();
    switch (_sort) {
      case _ConfessionSort.hot:
        visible.sort((a, b) => b.hotScore(now).compareTo(a.hotScore(now)));
      case _ConfessionSort.newest:
        visible.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _ConfessionSort.top:
        visible.sort((a, b) => b.relateCount.compareTo(a.relateCount));
    }
    return visible;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final owner = app.isOwner;
    final myUid = repo.uid ?? '';
    final list = _filteredAndSorted();
    final hasMore = _posts.length >= _limit;

    return CampusScaffold(
      title: 'Confessions & Polls',
      isOffline: app.isOffline,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                _SortChip(
                  'Confessions',
                  _sectionTab == 0,
                  () => setState(() => _sectionTab = 0),
                ),
                const SizedBox(width: 8),
                _SortChip(
                  '📊 Polls (${_polls.length})',
                  _sectionTab == 1,
                  () => setState(() => _sectionTab = 1),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FilledButton(
              onPressed: _write,
              child: Text(
                _sectionTab == 0
                    ? 'Drop a nameless confession'
                    : 'Launch a campus poll',
              ),
            ),
          ),
          if (_sectionTab == 0) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  _SortChip(
                    '🔥 Hot',
                    _sort == _ConfessionSort.hot,
                    () => setState(() => _sort = _ConfessionSort.hot),
                  ),
                  const SizedBox(width: 8),
                  _SortChip(
                    '✨ New',
                    _sort == _ConfessionSort.newest,
                    () => setState(() => _sort = _ConfessionSort.newest),
                  ),
                  const SizedBox(width: 8),
                  _SortChip(
                    '🏆 Top',
                    _sort == _ConfessionSort.top,
                    () => setState(() => _sort = _ConfessionSort.top),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                itemCount: AppConstants.confessionTags.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, i) {
                  final tag = AppConstants.confessionTags[i];
                  final active = _selectedTag == tag.id;
                  return ChoiceChip(
                    selected: active,
                    selectedColor: C.brassSoft,
                    backgroundColor: C.surface,
                    side: BorderSide(color: active ? C.brass : C.line),
                    label: Text(
                      '${tag.emoji} ${tag.label}',
                      style: body(12.5, color: active ? C.brass : C.muted),
                    ),
                    onSelected: (_) => setState(() => _selectedTag = tag.id),
                  );
                },
              ),
            ),
          ],
          Expanded(
            child: _sectionTab == 1
                ? (_polls.isEmpty
                    ? emptyNote('No active polls yet. Launch the first one!')
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _polls.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          final poll = _polls[i];
                          return CampusPollCard(
                            poll: poll,
                            myVoteIndex: _myVotes[poll.id],
                            isOwner: owner,
                            onDelete: () =>
                                guarded(() => repo.deletePoll(poll.id)),
                            onVote: (idx) async {
                              setState(() => _myVotes[poll.id] = idx);
                              final err = await guarded(
                                () => repo.votePoll(poll.id, idx),
                              );
                              if (mounted && err != null) {
                                setState(() => _error = err);
                              }
                            },
                          );
                        },
                      ))
                : (_loading
                    ? loadingNote()
                    : list.isEmpty
                        ? emptyNote(
                            'Nothing here yet. Drop the first confession in this category.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: list.length + (hasMore ? 1 : 0),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, i) {
                              if (hasMore && i == list.length) {
                                return Center(
                                  child: TextButton(
                                    onPressed: _loadMore,
                                    child: const Text('Load older confessions'),
                                  ),
                                );
                              }
                              final post = list[i];
                              final mine = _mine.contains(post.id);
                              final related = _relatedLocal.contains(post.id);
                              final tag = ConfessionTag.byId(post.tag);

                              return GestureDetector(
                                onDoubleTap: () =>
                                    _toggleRelate(post, burst: true),
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: C.surface,
                                    borderRadius:
                                        BorderRadius.circular(kRadius),
                                    border: Border.all(
                                      color: related
                                          ? C.brass.withValues(alpha: 0.55)
                                          : C.line,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: owner && !mine
                                                ? FutureBuilder<Author?>(
                                                    future: _authorOf(post.id),
                                                    builder: (context, snap) =>
                                                        Text(
                                                      '${(snap.data?.fakeName ?? 'Confession').toUpperCase()} · ${prettyTime(post.createdAt)}',
                                                      style: label(),
                                                    ),
                                                  )
                                                : Text(
                                                    '${mine ? 'YOU' : 'CONFESSION'} · ${prettyTime(post.createdAt)}',
                                                    style: label(),
                                                  ),
                                          ),
                                          if (post.tag != 'all')
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: C.surface2,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '${tag.emoji} ${tag.label}',
                                                style: body(11, color: C.muted),
                                              ),
                                            ),
                                          if (owner)
                                            TextButton(
                                              onPressed: () => _ownerMenu(post),
                                              child: Text(
                                                'Owner',
                                                style: body(13, color: C.muted),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      ExpandableText(post.text),
                                      if (post.reactions.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 6),
                                          child: ReactionStrip(
                                            reactions: post.reactions,
                                            myUid: myUid,
                                            onToggle: (emoji) => guarded(
                                              () => repo.togglePostReaction(
                                                post.id,
                                                emoji,
                                              ),
                                            ),
                                          ),
                                        ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            onTap: () => _toggleRelate(post),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: related
                                                    ? C.brassSoft
                                                    : C.surface2,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: related
                                                      ? C.brass
                                                      : C.line,
                                                ),
                                              ),
                                              child: Text(
                                                '🔥 ${post.relateCount == 0 ? 'Relate' : post.relateCount}',
                                                style: body(
                                                  13,
                                                  color:
                                                      related ? C.brass : C.fg,
                                                  weight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) => RepliesScreen(
                                                  post: post,
                                                  mine: mine,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              post.replyCount == 0
                                                  ? 'Reply'
                                                  : post.replyCount == 1
                                                      ? '1 reply'
                                                      : '${post.replyCount} replies',
                                            ),
                                          ),
                                          const Spacer(),
                                          IconButton(
                                            tooltip: 'Share Story Card',
                                            icon: Icon(
                                              Icons.ios_share_rounded,
                                              size: 18,
                                              color: C.brass,
                                            ),
                                            onPressed: () =>
                                                showConfessionShareSheet(
                                              context,
                                              post,
                                            ),
                                          ),
                                          if (!mine && !owner)
                                            TextButton(
                                              onPressed: () => _report(post),
                                              child: Text(
                                                'Report',
                                                style: body(13, color: C.muted),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          )),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(_error, style: body(14, color: C.danger)),
            ),
        ],
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip(this.labelText, this.active, this.onTap);
  final String labelText;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? C.brass : C.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          labelText,
          style: body(
            13,
            color: active ? C.brassInk : C.muted,
            weight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _WriteSheet extends StatefulWidget {
  const _WriteSheet({required this.onPost});
  final Future<String?> Function(String text, String tag) onPost;

  @override
  State<_WriteSheet> createState() => _WriteSheetState();
}

class _WriteSheetState extends State<_WriteSheet> {
  final TextEditingController _ctl = TextEditingController();
  String _tag = 'all';
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    CampusPreferences.loadDraft('confession').then((d) {
      if (mounted && _ctl.text.isEmpty && d.isNotEmpty) _ctl.text = d;
    });
    _ctl.addListener(_onChanged);
  }

  void _onChanged() {
    CampusPreferences.saveDraftDebounced('confession', _ctl.text);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctl.removeListener(_onChanged);
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await widget.onPost(_ctl.text, _tag);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
    } else {
      await CampusPreferences.saveDraftNow('confession', '');
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final len = _ctl.text.length;
    final atLimit = len >= AppConstants.maxPostLength;
    return PhoneFrame(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          12 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nameless', style: display(26)),
              const SizedBox(height: 4),
              Text(
                'Other students only see the text and tag. You will see You.',
                style: body(14, color: C.muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in AppConstants.confessionTags)
                    ChoiceChip(
                      selected: _tag == tag.id,
                      selectedColor: C.brassSoft,
                      backgroundColor: C.surface2,
                      side: BorderSide(
                        color: _tag == tag.id ? C.brass : C.line,
                      ),
                      label: Text(
                        '${tag.emoji} ${tag.label}',
                        style: body(
                          12,
                          color: _tag == tag.id ? C.brass : C.muted,
                        ),
                      ),
                      onSelected: (_) => setState(() => _tag = tag.id),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ctl,
                minLines: 4,
                maxLines: 8,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(AppConstants.maxPostLength),
                ],
                style: body(16),
                decoration:
                    const InputDecoration(hintText: 'Say it without a name'),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text(
                  '$len/${AppConstants.maxPostLength}',
                  style: body(12, color: atLimit ? C.danger : C.muted),
                ),
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_error, style: body(14, color: C.danger)),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: (_busy || _ctl.text.trim().isEmpty) ? null : _post,
                child: Text(_busy ? 'Posting…' : 'Post'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RepliesScreen extends StatefulWidget {
  const RepliesScreen({super.key, required this.post, required this.mine});
  final Post post;
  final bool mine;

  @override
  State<RepliesScreen> createState() => _RepliesScreenState();
}

class _RepliesScreenState extends State<RepliesScreen> {
  late final AppController c;
  late final Repo repo;
  final List<StreamSubscription<dynamic>> _subs = [];
  List<ChatLine> _replies = const [];
  Set<String> _mine = const {};
  bool _loading = true;
  String _error = '';
  final Map<String, Future<Author?>> _authors = {};

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    c.section = 'confessions';
    _subs.add(
      repo.repliesStream(widget.post.id).listen(
        (v) {
          if (mounted) {
            setState(() {
              _loading = false;
              _replies = v;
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
      ),
    );
    _subs.add(
      repo.mineStream('replies').listen(
        (v) {
          if (mounted) setState(() => _mine = v);
        },
        onError: (Object e) {
          if (mounted) setState(() => _error = humanError(e));
        },
      ),
    );
  }

  @override
  void dispose() {
    c.section = '';
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<Author?> _replyAuthor(String id) =>
      _authors.putIfAbsent(id, () => repo.authorOfReply(id));

  Future<void> _ownerMenuPost() async {
    final author = await repo.authorOfPost(widget.post.id);
    if (!mounted) return;
    await showCampusSheet(context, author?.fakeName ?? 'Confession', [
      SheetLine(
        'Delete',
        () async {
          final err = await guarded(() => repo.deletePost(widget.post.id));
          if (!mounted) return;
          if (err != null) {
            setState(() => _error = err);
          } else {
            Navigator.of(context).pop();
          }
        },
        danger: true,
      ),
      if (author != null && author.uid.isNotEmpty && author.uid != repo.uid)
        SheetLine(
          'Ban',
          () async {
            final ok = await confirmDialog(
              context,
              title: 'Ban ${author.fakeName}?',
              text: 'They lose access until you unban them.',
              yes: 'Ban',
              danger: true,
            );
            if (!ok) return;
            final err = await guarded(
              () => repo.ban(author.uid, fakeName: author.fakeName),
            );
            if (mounted && err != null) setState(() => _error = err);
          },
          danger: true,
        ),
    ]);
  }

  Future<void> _replyMenu(ChatLine reply) async {
    final owner = c.isOwner;
    final mine = _mine.contains(reply.id);
    final author = owner ? await _replyAuthor(reply.id) : null;
    if (!mounted) return;
    await showCampusSheet(
      context,
      author?.fakeName ?? (mine ? 'Your reply' : 'Reply'),
      [
        SheetLine(
          'Copy',
          () => Clipboard.setData(ClipboardData(text: reply.text)),
        ),
        if (!mine && !owner) SheetLine('Report', () => _reportReply(reply)),
        if (owner)
          SheetLine(
            'Delete',
            () async {
              final err = await guarded(
                () => repo.deleteReply(widget.post.id, reply.id),
              );
              if (mounted && err != null) setState(() => _error = err);
            },
            danger: true,
          ),
        if (owner &&
            author != null &&
            author.uid.isNotEmpty &&
            author.uid != repo.uid)
          SheetLine(
            'Ban',
            () async {
              final ok = await confirmDialog(
                context,
                title: 'Ban ${author.fakeName}?',
                text: 'They lose access until you unban them.',
                yes: 'Ban',
                danger: true,
              );
              if (!ok) return;
              final err = await guarded(
                () => repo.ban(author.uid, fakeName: author.fakeName),
              );
              if (mounted && err != null) setState(() => _error = err);
            },
            danger: true,
          ),
      ],
      onReact: (emoji) => guarded(
        () => repo.toggleReplyReaction(widget.post.id, reply.id, emoji),
      ),
    );
  }

  Future<void> _reportReply(ChatLine reply) async {
    final err = await guarded(
      () => repo.report(
        kind: 'reply',
        targetId: reply.id,
        postId: widget.post.id,
        preview: reply.text,
      ),
    );
    if (!mounted) return;
    showSnack(context, err ?? 'Reported. Thank you.');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final owner = app.isOwner;
    final me = app.me;
    final myUid = repo.uid ?? '';
    final visibleReplies = _replies
        .where((r) => !r.shadow || owner || _mine.contains(r.id))
        .toList();

    return CampusScaffold(
      title: 'Replies',
      isOffline: app.isOffline,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: C.surface2,
                    borderRadius: BorderRadius.circular(kRadius),
                    border: Border.all(color: C.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${widget.mine ? 'YOU' : 'CONFESSION'} · ${prettyTime(widget.post.createdAt)}',
                              style: label(),
                            ),
                          ),
                          if (owner)
                            TextButton(
                              onPressed: _ownerMenuPost,
                              child: Text(
                                'Owner',
                                style: body(14, color: C.muted),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(widget.post.text, style: body(16, height: 1.45)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: loadingNote(),
                  )
                else ...[
                  for (final reply in visibleReplies)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GestureDetector(
                        onLongPress: () => _replyMenu(reply),
                        onDoubleTap: () {
                          showEmojiBurst(context);
                          unawaited(
                            guarded(
                              () => repo.toggleReplyReaction(
                                widget.post.id,
                                reply.id,
                                '🔥',
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: C.surface,
                            borderRadius: BorderRadius.circular(kRadius),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: owner && !_mine.contains(reply.id)
                                        ? FutureBuilder<Author?>(
                                            future: _replyAuthor(reply.id),
                                            builder: (context, snap) => Text(
                                              '${snap.data?.fakeName ?? 'Reply'} · ${prettyTime(reply.createdAt)}',
                                              style: body(12, color: C.muted),
                                            ),
                                          )
                                        : Text(
                                            '${_mine.contains(reply.id) ? 'You' : 'Reply'} · ${prettyTime(reply.createdAt)}',
                                            style: body(12, color: C.muted),
                                          ),
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => _replyMenu(reply),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        owner ? 'Owner' : '•••',
                                        style: body(13, color: C.muted),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(reply.text, style: body(16, height: 1.4)),
                              if (reply.reactions.isNotEmpty)
                                ReactionStrip(
                                  reactions: reply.reactions,
                                  myUid: myUid,
                                  onToggle: (emoji) => guarded(
                                    () => repo.toggleReplyReaction(
                                      widget.post.id,
                                      reply.id,
                                      emoji,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (visibleReplies.isEmpty)
                    Text(
                      'No replies yet. A reply is nameless too.',
                      style: body(14, color: C.muted),
                    ),
                ],
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error, style: body(14, color: C.danger)),
                  ),
              ],
            ),
          ),
          Composer(
            placeholder: me?.isMuted == true
                ? 'You are temporarily muted'
                : 'Reply without a name',
            max: AppConstants.maxReplyLength,
            draftKey: 'reply_${widget.post.id}',
            onSend: (text) async {
              if (me == null) return 'Something went wrong.';
              return guarded(() => repo.sendReply(me, widget.post.id, text));
            },
          ),
        ],
      ),
    );
  }
}
