import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/local_cache.dart';
import '../services/optimistic_queue.dart';
import '../services/repo.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';
import '../widgets/chat_power_widgets.dart';
import '../widgets/poll_widgets.dart';
import '../widgets/smart_chat_engine.dart';
import '../widgets/visual_fx.dart';

class ChitchatScreen extends StatefulWidget {
  const ChitchatScreen({super.key});

  @override
  State<ChitchatScreen> createState() => _ChitchatScreenState();
}

class _ChitchatScreenState extends State<ChitchatScreen> {
  late final AppController c;
  late final Repo repo;
  late final SmartChatScrollController _chatScroll;
  final OptimisticOutbox _outbox = OptimisticOutbox();
  final TextEditingController _composerCtl = TextEditingController();
  final TextEditingController _searchCtl = TextEditingController();

  StreamSubscription<List<ChatLine>>? _chatSub;
  StreamSubscription<Map<String, Hide>>? _hideSub;
  StreamSubscription<List<TypingUser>>? _typingSub;
  StreamSubscription<List<CampusPoll>>? _pollSub;
  StreamSubscription<RoomPulse>? _pulseSub;

  List<ChatLine> _serverLines = const [];
  Map<String, Hide> _hides = const {};
  List<ChatRow> _cachedRows = const [];
  List<TypingUser> _typingUsers = const [];
  List<CampusPoll> _polls = const [];
  String _pinnedText = '';
  final Map<String, int?> _myVotes = {};
  final Map<String, GlobalKey> _itemKeys = {};

  bool _searchOpen = false;
  List<String> _searchMatches = const [];
  int _searchCursor = 0;

  ReplyDraft? _replyDraft;
  ChatLine? _editingLine;
  int _limit = AppConstants.chitchatPageSize;
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    c.section = 'chitchats';
    _chatScroll = SmartChatScrollController(reverse: true);
    _outbox.addListener(_onOutboxChanged);
    unawaited(repo.markRoomOpened('chitchats'));

    // Zero-spinner offline-first hydration from LocalCache.
    LocalCache.loadChatLines('chitchats').then((cached) {
      if (mounted && _serverLines.isEmpty && cached.isNotEmpty) {
        setState(() {
          _loading = false;
          _serverLines = cached;
          _recomputeRows();
        });
        _chatScroll.onMessagesUpdated(
          previousCount: 0,
          newCount: cached.length,
          latestIsMine: false,
        );
      }
    });

    _subscribeChats();
    _pulseSub = repo.roomPulse('chitchats').listen(
      (p) {
        if (mounted && p.pinnedText != _pinnedText) {
          setState(() => _pinnedText = p.pinnedText);
        }
      },
      onError: (_) {},
    );
    _hideSub = repo.hidesStream().listen(
      (v) {
        if (!mounted) return;
        setState(() {
          _hides = v;
          _recomputeRows();
        });
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = humanError(e));
      },
    );
    _typingSub = repo.typingStream('rooms/chitchats').listen(
      (v) {
        if (mounted) setState(() => _typingUsers = v);
      },
      onError: (_) {},
    );
    _pollSub = repo.pollsStream('chitchats').listen(
      (v) {
        if (!mounted) return;
        setState(() => _polls = v);
        for (final poll in v.take(3)) {
          if (!_myVotes.containsKey(poll.id)) {
            repo.myPollVote(poll.id).then((idx) {
              if (mounted) setState(() => _myVotes[poll.id] = idx);
            });
          }
        }
      },
      onError: (_) {},
    );
  }

  void _onOutboxChanged() {
    if (!mounted) return;
    setState(_recomputeRows);
  }

  void _subscribeChats() {
    _chatSub?.cancel();
    _chatSub = repo.chitchatStream(limit: _limit).listen(
      (v) {
        if (!mounted) return;
        final prevCount = _serverLines.length;
        final latestIsMine = v.isNotEmpty && v.last.senderId == repo.uid;
        unawaited(LocalCache.saveChatLines('chitchats', v));
        _outbox.reconcileWithServerIds(v.map((line) => line.id).toSet());
        setState(() {
          _loading = false;
          _serverLines = v;
          _recomputeRows();
        });
        _chatScroll.onMessagesUpdated(
          previousCount: prevCount,
          newCount: v.length,
          latestIsMine: latestIsMine,
        );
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

  void _loadOlder() {
    setState(() => _limit += AppConstants.chitchatPageStep);
    _subscribeChats();
  }

  void _recomputeRows() {
    final me = repo.uid;
    final visibleServer = _serverLines.where((line) {
      if (line.shadow && !c.isOwner && line.senderId != me) return false;
      if (c.isOwner || line.senderId == me) return true;
      final until = _hides[line.senderId]?.until;
      return until == null || !line.createdAt.isBefore(until);
    }).toList();
    final combined = [...visibleServer, ..._outbox.pendingLines];
    _cachedRows = buildChatRows(combined);
  }

  void _updateSearch(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() {
        _searchMatches = const [];
        _searchCursor = 0;
      });
      return;
    }
    final matches = _serverLines
        .where((l) => !l.deleted && l.text.toLowerCase().contains(q))
        .map((l) => l.id)
        .toList();
    setState(() {
      _searchMatches = matches;
      _searchCursor = matches.isEmpty ? 0 : matches.length - 1;
    });
    if (matches.isNotEmpty) {
      final id = matches[_searchCursor];
      _chatScroll.flashMessage(id, _itemKeys[id]?.currentContext);
    }
  }

  void _stepSearch(int delta) {
    if (_searchMatches.isEmpty) return;
    final next = (_searchCursor + delta) % _searchMatches.length;
    setState(() => _searchCursor = next < 0 ? _searchMatches.length - 1 : next);
    final id = _searchMatches[_searchCursor];
    _chatScroll.flashMessage(id, _itemKeys[id]?.currentContext);
  }

  Future<void> _editPinDialog() async {
    final ctl = TextEditingController(text: _pinnedText);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
        ),
        title: Text('Pinned announcement', style: display(22)),
        content: TextField(
          controller: ctl,
          maxLength: 140,
          autofocus: true,
          style: body(15),
          decoration: const InputDecoration(
            hintText: 'Leave blank to unpin',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _run(() => repo.setPinnedAnnouncement('chitchats', ctl.text));
    }
    ctl.dispose();
  }

  GlobalKey _keyFor(String id) =>
      _itemKeys.putIfAbsent(id, () => GlobalKey(debugLabel: 'chat_$id'));

  @override
  void dispose() {
    c.section = '';
    unawaited(repo.markRoomOpened('chitchats'));
    final me = c.me;
    if (me != null) unawaited(repo.setTyping('rooms/chitchats', me, false));
    _outbox.removeListener(_onOutboxChanged);
    _outbox.dispose();
    _chatSub?.cancel();
    _hideSub?.cancel();
    _typingSub?.cancel();
    _pollSub?.cancel();
    _pulseSub?.cancel();
    _chatScroll.dispose();
    _composerCtl.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() fn) async {
    final err = await guarded(fn);
    if (mounted && err != null) setState(() => _error = err);
  }

  void _setReply(ChatLine line) {
    final mine = line.senderId == repo.uid;
    setState(() {
      _editingLine = null;
      _replyDraft = ReplyDraft(
        messageId: line.id,
        senderName: mine ? 'You' : line.senderName,
        previewText: line.text.isNotEmpty
            ? line.text
            : (line.mediaType == 'voice' ? '🎤 Voice note' : '📷 Photo'),
      );
    });
  }

  void _startEdit(ChatLine line) {
    setState(() {
      _replyDraft = null;
      _editingLine = line;
      _composerCtl.text = line.text;
    });
  }

  void _openAttachSheet() {
    final me = c.me;
    if (me == null) return;
    unawaited(
      showCampusSheet(context, 'Share to chitchats', [
        SheetLine('📷 Photo', () => _sendPhoto(me, viewOnce: false)),
        SheetLine('🔥 View-once photo', () => _sendPhoto(me, viewOnce: true)),
        SheetLine('📊 Launch a campus poll', () => _openCreatePoll(me)),
        SheetLine('🏷️ Campus sticker', () => _sendSticker(me)),
      ]),
    );
  }

  Future<void> _sendSticker(Profile me) async {
    final sticker = await showCampusStickerPicker(
      context: context,
      myKarmaPoints: 0,
    );
    if (sticker == null) return;
    await _run(
      () => repo.sendChitchat(me, '${sticker.title} — ${sticker.caption}'),
    );
  }

  Future<void> _sendPhoto(Profile me, {required bool viewOnce}) async {
    final err = await guarded(() async {
      final media = await c.media.pickAndUploadImage(
        scope: 'chitchats',
        uid: me.uid,
        viewOnce: viewOnce,
      );
      if (media == null) return;
      final messageId = repo.newMessageId();
      await _outbox.enqueue(
        me: me,
        text: '',
        media: media,
        docId: messageId,
        sendAction: () =>
            repo.sendChitchat(me, '', media: media, messageId: messageId),
      );
    });
    if (mounted && err != null) setState(() => _error = err);
  }

  Future<void> _stopAndSendVoice() async {
    final me = c.me;
    if (me == null) return;
    final err = await guarded(() async {
      final media = await c.media.stopAndUploadVoice(
        scope: 'chitchats',
        uid: me.uid,
      );
      if (media == null) return;
      final messageId = repo.newMessageId();
      await _outbox.enqueue(
        me: me,
        text: '',
        media: media,
        docId: messageId,
        sendAction: () =>
            repo.sendChitchat(me, '', media: media, messageId: messageId),
      );
    });
    if (mounted && err != null) setState(() => _error = err);
  }

  void _openCreatePoll(Profile me) {
    unawaited(
      showCreatePollSheet(
        context,
        onCreate: (q, opts) => guarded(
          () => repo.createPoll(
            me: me,
            scope: 'chitchats',
            question: q,
            options: opts,
          ),
        ),
      ),
    );
  }

  void _menu(ChatLine line) {
    if (line.deliveryState != DeliveryState.sent) {
      if (line.deliveryState == DeliveryState.failed) {
        unawaited(
          showCampusSheet(context, 'Failed message', [
            SheetLine('Retry send', () => _outbox.retry(line.id)),
            SheetLine('Discard', () => _outbox.discard(line.id), danger: true),
          ]),
        );
      }
      return;
    }

    unawaited(HapticFeedback.mediumImpact());
    final myUid = repo.uid ?? '';
    final mine = line.senderId == myUid;
    final owner = c.isOwner;
    final me = c.me;
    final lines = <SheetLine>[
      SheetLine('Reply', () => _setReply(line)),
      SheetLine('Open thread', () {
        final name = c.me?.fakeName ?? 'Student';
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: C.bg,
          builder: (_) => ThreadDrawerSheet(
            parentMessageId: line.id,
            parentSender: line.senderName,
            parentText: line.text,
            myFakeName: name,
          ),
        );
      }),
      if (line.text.isNotEmpty)
        SheetLine(
          'Copy',
          () => Clipboard.setData(ClipboardData(text: line.text)),
        ),
      if (line.canEditOrUnsend(myUid) && line.text.isNotEmpty)
        SheetLine('Edit (within 2m)', () => _startEdit(line)),
      if (line.canEditOrUnsend(myUid))
        SheetLine(
          'Unsend',
          () => _run(
            () => repo.unsendMessage(scope: 'chitchats', messageId: line.id),
          ),
          danger: true,
        ),
    ];
    if (!mine && !owner) {
      lines.add(
        SheetLine('Report', () async {
          await _run(
            () => repo.report(
              kind: 'chitchat',
              targetId: line.id,
              preview: line.text.isNotEmpty ? line.text : '[media]',
            ),
          );
          if (mounted) showSnack(context, 'Reported. Thank you.');
        }),
      );
    }
    if (owner) {
      lines.add(
        SheetLine(
          'Delete',
          () => _run(() => repo.deleteChitchat(line.id)),
          danger: true,
        ),
      );
    }
    if (!mine && me != null) {
      if (owner) {
        lines.add(
          SheetLine(
            'Mute 1 hour',
            () => _run(
              () => repo.muteUser(
                line.senderId,
                const Duration(hours: 1),
                fakeName: line.senderName,
              ),
            ),
          ),
        );
        lines.add(
          SheetLine(
            'Ban',
            () async {
              final ok = await confirmDialog(
                context,
                title: 'Ban ${line.senderName}?',
                text: 'They lose access until you unban them.',
                yes: 'Ban',
                danger: true,
              );
              if (ok) {
                await _run(
                  () => repo.ban(line.senderId, fakeName: line.senderName),
                );
              }
            },
            danger: true,
          ),
        );
      } else {
        lines.add(
          SheetLine(
            'Block',
            () async {
              final ok = await confirmDialog(
                context,
                title: 'Block ${line.senderName}?',
                text:
                    'You will stop seeing each other. Neither of you is told.',
                yes: 'Block',
                danger: true,
              );
              if (ok) {
                await _run(
                  () => repo.block(me, line.senderId, line.senderName),
                );
              }
            },
            danger: true,
          ),
        );
      }
    }
    unawaited(
      showCampusSheet(
        context,
        mine ? 'You' : line.senderName,
        lines,
        onReact: (emoji) =>
            _run(() => repo.toggleChitchatReaction(line.id, emoji)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me;
    final myUid = repo.uid ?? '';
    final hasMore = _serverLines.length >= _limit;
    final latestPoll = _polls.isNotEmpty ? _polls.first : null;

    return CampusScaffold(
      title: 'Anonymous chitchats',
      subtitle: 'Swipe to reply · Double-tap 🔥 · Hold mic for voice',
      isOffline: app.isOffline,
      actions: [
        IconButton(
          tooltip: 'Search messages',
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: C.fg,
          ),
          onPressed: () {
            setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) {
                _searchCtl.clear();
                _searchMatches = const [];
              }
            });
          },
        ),
        if (app.isOwner)
          IconButton(
            tooltip: 'Pin announcement',
            icon: Icon(Icons.push_pin_outlined, color: C.brass),
            onPressed: _editPinDialog,
          ),
      ],
      child: Column(
        children: [
          if (_searchOpen)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: C.surface,
                border: Border(bottom: BorderSide(color: C.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtl,
                      autofocus: true,
                      onChanged: _updateSearch,
                      style: body(14.5),
                      decoration: const InputDecoration(
                        hintText: 'Search chitchats…',
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_searchMatches.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${_searchCursor + 1}/${_searchMatches.length}',
                      style: body(12.5, color: C.brass),
                    ),
                    IconButton(
                      icon: Icon(Icons.keyboard_arrow_up_rounded, color: C.fg),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _stepSearch(-1),
                    ),
                    IconButton(
                      icon:
                          Icon(Icons.keyboard_arrow_down_rounded, color: C.fg),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _stepSearch(1),
                    ),
                  ],
                ],
              ),
            ),
          if (_pinnedText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
              child: GlassSurface(
                borderRadius: 14,
                borderColor: C.brass.withValues(alpha: 0.45),
                child: Row(
                  children: [
                    Icon(Icons.push_pin_rounded, size: 15, color: C.brass),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _pinnedText,
                        style: body(13, color: C.fg, weight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (latestPoll != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: CampusPollCard(
                poll: latestPoll,
                myVoteIndex: _myVotes[latestPoll.id],
                isOwner: app.isOwner,
                onDelete: () => _run(() => repo.deletePoll(latestPoll.id)),
                onVote: (idx) async {
                  setState(() => _myVotes[latestPoll.id] = idx);
                  await _run(() => repo.votePoll(latestPoll.id, idx));
                },
              ),
            ),
          Expanded(
            child: ListenableBuilder(
              listenable: _chatScroll,
              builder: (context, _) {
                return Stack(
                  children: [
                    if (_loading)
                      loadingNote()
                    else if (_cachedRows.isEmpty)
                      emptyNote(
                        'Nobody has spoken yet. Your fake name sits on every line.',
                      )
                    else
                      NotificationListener<ScrollNotification>(
                        onNotification: (_) {
                          _chatScroll.syncFromScroll();
                          return false;
                        },
                        child: ListView.builder(
                          controller: _chatScroll.scrollController,
                          reverse: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          itemCount: _cachedRows.length + (hasMore ? 1 : 0),
                          itemBuilder: (context, i) {
                            if (hasMore && i == _cachedRows.length) {
                              return Center(
                                child: TextButton(
                                  onPressed: _loadOlder,
                                  child: const Text('Load older messages'),
                                ),
                              );
                            }
                            final row = _cachedRows[_cachedRows.length - 1 - i];
                            if (row is DayRow) return DayChip(row.label);
                            final b = row as BubbleRow;
                            final line = b.line;
                            final mine = line.senderId == myUid;
                            return KeyedSubtree(
                              key: _keyFor(line.id),
                              child: SwipeToReply(
                                onReply: () => _setReply(line),
                                child: Bubble(
                                  line: line,
                                  mine: mine,
                                  myUid: myUid,
                                  name:
                                      mine ? 'You' : line.displayNameWithFlair,
                                  groupedWithPrev: b.groupedWithPrev,
                                  groupedWithNext: b.groupedWithNext,
                                  highlighted:
                                      _chatScroll.highlightedMessageId ==
                                          line.id,
                                  onLongPress: () => _menu(line),
                                  onRetry: () => _outbox.retry(line.id),
                                  onMarkViewed: () => _run(
                                    () => repo.markMediaViewed(
                                      scope: 'chitchats',
                                      messageId: line.id,
                                    ),
                                  ),
                                  onDoubleTap: () {
                                    showEmojiBurst(context);
                                    unawaited(
                                      _run(
                                        () => repo.toggleChitchatReaction(
                                          line.id,
                                          '🔥',
                                        ),
                                      ),
                                    );
                                  },
                                  onTapReaction: (emoji) => _run(
                                    () => repo.toggleChitchatReaction(
                                      line.id,
                                      emoji,
                                    ),
                                  ),
                                  onTapQuote: line.hasReply
                                      ? () => _chatScroll.flashMessage(
                                            line.replyToId,
                                            _itemKeys[line.replyToId]
                                                ?.currentContext,
                                          )
                                      : null,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    if (_chatScroll.showJumpToBottom)
                      Positioned(
                        bottom: 12,
                        right: 14,
                        child: JumpToLatestPill(
                          unreadCount: _chatScroll.unreadCount,
                          onTap: _chatScroll.jumpToLatest,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          TypingIndicatorBar(typingUsers: _typingUsers),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(_error, style: body(14, color: C.danger)),
              ),
            ),
          Composer(
            placeholder: me?.isMuted == true
                ? 'You are temporarily muted'
                : 'Say it under your name',
            max: AppConstants.maxChatLength,
            draftKey: 'chitchat',
            externalController: _composerCtl,
            replyDraft: _replyDraft,
            editingLine: _editingLine,
            onCancelReply: () => setState(() => _replyDraft = null),
            onCancelEdit: () {
              _composerCtl.clear();
              setState(() => _editingLine = null);
            },
            onAttachTap: _openAttachSheet,
            onStartVoice: () async {
              await _run(() async => c.media.startVoiceRecording());
            },
            onStopVoice: _stopAndSendVoice,
            onCancelVoice: () => c.media.cancelVoiceRecording(),
            onTypingChanged: (typing) {
              if (me != null) {
                unawaited(repo.setTyping('rooms/chitchats', me, typing));
              }
            },
            onSend: (text) async {
              if (me == null) return 'Something went wrong.';
              if (_editingLine != null) {
                final target = _editingLine!;
                final err = await guarded(
                  () => repo.editMessage(
                    scope: 'chitchats',
                    messageId: target.id,
                    newText: text,
                  ),
                );
                if (err == null && mounted) setState(() => _editingLine = null);
                return err;
              }
              final activeReply = _replyDraft;
              if (mounted) setState(() => _replyDraft = null);
              final messageId = repo.newMessageId();
              return _outbox.enqueue(
                me: me,
                text: text,
                reply: activeReply,
                docId: messageId,
                sendAction: () => repo.sendChitchat(
                  me,
                  text,
                  reply: activeReply,
                  messageId: messageId,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
