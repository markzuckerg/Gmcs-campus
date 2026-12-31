import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/chat_power_service.dart';
import '../services/e2ee_x25519_service.dart';
import '../services/local_cache.dart';
import '../services/optimistic_queue.dart';
import '../services/repo.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';
import '../widgets/chat_power_widgets.dart';
import '../widgets/smart_chat_engine.dart';
import '../widgets/visual_fx.dart';

class StrangersScreen extends StatefulWidget {
  const StrangersScreen({super.key});

  @override
  State<StrangersScreen> createState() => _StrangersScreenState();
}

class _StrangersScreenState extends State<StrangersScreen> {
  late final AppController c;
  late final Repo repo;
  final List<StreamSubscription<dynamic>> _subs = [];
  int _tab = 0;
  String _query = '';
  List<Peer> _peers = const [];
  List<DirUser> _users = const [];
  Map<String, Hide> _hides = const {};
  bool _loadingPeers = true;
  bool _loadingUsers = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    c.section = 'strangers';
    _subs.add(
      repo.peersStream().listen(
        (v) {
          if (mounted) {
            setState(() {
              _loadingPeers = false;
              _peers = v;
            });
          }
        },
        onError: (Object e) {
          if (mounted) {
            setState(() {
              _loadingPeers = false;
              _error = humanError(e);
            });
          }
        },
      ),
    );
    _subs.add(
      repo.usersStream().listen(
        (v) {
          if (mounted) {
            setState(() {
              _loadingUsers = false;
              _users = v;
            });
          }
        },
        onError: (Object e) {
          if (mounted) {
            setState(() {
              _loadingUsers = false;
              _error = humanError(e);
            });
          }
        },
      ),
    );
    _subs.add(
      repo.hidesStream().listen(
        (v) {
          if (mounted) setState(() => _hides = v);
        },
        onError: (_) {},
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

  void _openDm(String uid, String name) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DmScreen(otherUid: uid, otherName: name),
      ),
    );
  }

  void _matchRandomStranger(List<DirUser> eligible) {
    if (eligible.isEmpty) {
      showSnack(context, 'No other students available yet.');
      return;
    }
    unawaited(HapticFeedback.mediumImpact());
    final active = eligible.where((u) => isRecentlyActive(u.lastSeen)).toList();
    final pool = active.isNotEmpty ? active : eligible;
    final picked = pool[Random().nextInt(pool.length)];
    showSnack(context, 'Matched with ${picked.fakeName} — say hi!');
    _openDm(picked.uid, picked.fakeName);
  }

  Future<void> _personMenu(DirUser person) async {
    unawaited(HapticFeedback.mediumImpact());
    final me = AppScope.read(context).me;
    if (me == null) return;
    final owner = c.isOwner;
    await showCampusSheet(context, person.fakeName, [
      if (owner)
        SheetLine(
          'Ban',
          () async {
            final ok = await confirmDialog(
              context,
              title: 'Ban ${person.fakeName}?',
              text: 'They lose access until you unban them.',
              yes: 'Ban',
              danger: true,
            );
            if (!ok) return;
            final err = await guarded(
              () => repo.ban(person.uid, fakeName: person.fakeName),
            );
            if (mounted && err != null) setState(() => _error = err);
          },
          danger: true,
        )
      else
        SheetLine(
          'Block',
          () async {
            final ok = await confirmDialog(
              context,
              title: 'Block ${person.fakeName}?',
              text: 'You will stop seeing each other. Neither of you is told.',
              yes: 'Block',
              danger: true,
            );
            if (!ok) return;
            final err = await guarded(
              () => repo.block(me, person.uid, person.fakeName),
            );
            if (mounted && err != null) setState(() => _error = err);
          },
          danger: true,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me;
    final q = _query.trim().toLowerCase();
    final chats =
        _peers.where((p) => !p.blocked && p.conversationId.isNotEmpty).toList();
    final eligibleAll = _users.where((u) {
      if (u.uid == me?.uid || u.banned) return false;
      final hide = _hides[u.uid];
      if (hide != null && hide.active) return false;
      return true;
    }).toList();

    final people = eligibleAll
        .where((u) => q.isEmpty || u.fakeName.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        final aOn = isRecentlyActive(a.lastSeen) ? 1 : 0;
        final bOn = isRecentlyActive(b.lastSeen) ? 1 : 0;
        if (aOn != bOn) return bOn.compareTo(aOn);
        return a.fakeName.toLowerCase().compareTo(b.fakeName.toLowerCase());
      });

    return CampusScaffold(
      title: 'College strangers',
      isOffline: app.isOffline,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                _Pill('Chats', _tab == 0, () => setState(() => _tab = 0)),
                const SizedBox(width: 8),
                _Pill('Directory', _tab == 1, () => setState(() => _tab = 1)),
                const Spacer(),
                Material(
                  color: C.brassSoft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                    side: BorderSide(color: C.brass),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _matchRandomStranger(eligibleAll),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      child: Text(
                        '🎲 Random match',
                        style: body(
                          13,
                          color: C.brass,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_tab == 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                style: body(16),
                decoration: const InputDecoration(hintText: 'Search a name'),
              ),
            ),
          Expanded(
            child: _tab == 0
                ? (_loadingPeers
                    ? loadingNote()
                    : chats.isEmpty
                        ? emptyNote(
                            'No chats yet. Tap Random match or open Directory to message anyone.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: chats.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final chat = chats[i];
                              return Material(
                                color: C.surface,
                                borderRadius: BorderRadius.circular(kRadius),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(kRadius),
                                  onTap: () => _openDm(chat.uid, chat.fakeName),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                chat.fakeName,
                                                style: body(
                                                  16,
                                                  weight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              prettyTime(chat.lastAt),
                                              style: body(12, color: C.muted),
                                            ),
                                            if (chat.unread)
                                              const Padding(
                                                padding:
                                                    EdgeInsets.only(left: 8),
                                                child: Dot(),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          chat.lastText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: body(14, color: C.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ))
                : (_loadingUsers
                    ? loadingNote()
                    : people.isEmpty
                        ? emptyNote(
                            q.isNotEmpty
                                ? 'No name matches.'
                                : "You're the first one here. Share the campus when you want company.",
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: people.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final person = people[i];
                              final online = isRecentlyActive(person.lastSeen);
                              return Material(
                                color: C.surface,
                                borderRadius: BorderRadius.circular(kRadius),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(kRadius),
                                  onTap: () =>
                                      _openDm(person.uid, person.fakeName),
                                  onLongPress: () => _personMenu(person),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      10,
                                      6,
                                      10,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  if (online) ...[
                                                    Dot(
                                                      color: C.online,
                                                      size: 8,
                                                    ),
                                                    const SizedBox(width: 7),
                                                  ],
                                                  Flexible(
                                                    child: Text(
                                                      person.streakDays >= 3
                                                          ? '${person.fakeName} · ${person.streakDays}d🔥'
                                                          : person.fakeName,
                                                      style: body(
                                                        16,
                                                        weight: FontWeight.w500,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (person.vibe.isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                    top: 2,
                                                  ),
                                                  child: Text(
                                                    person.vibe,
                                                    style: body(
                                                      12.5,
                                                      color: C.muted,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => _personMenu(person),
                                          child: Text(
                                            c.isOwner ? 'Ban' : 'Block',
                                            style: body(14, color: C.muted),
                                          ),
                                        ),
                                      ],
                                    ),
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

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.active, this.onTap);
  final String text;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? C.brass : C.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Text(
            text,
            style: body(
              14,
              color: active ? C.brassInk : C.muted,
              weight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class DmScreen extends StatefulWidget {
  const DmScreen({super.key, required this.otherUid, required this.otherName});
  final String otherUid;
  final String otherName;

  @override
  State<DmScreen> createState() => _DmScreenState();
}

class _DmScreenState extends State<DmScreen> {
  late final AppController c;
  late final Repo repo;
  late final SmartChatScrollController _chatScroll;
  final OptimisticOutbox _outbox = OptimisticOutbox();
  final TextEditingController _composerCtl = TextEditingController();
  final TextEditingController _searchCtl = TextEditingController();

  StreamSubscription<List<Peer>>? _peerSub;
  StreamSubscription<List<ChatLine>>? _dmSub;
  StreamSubscription<List<TypingUser>>? _typingSub;

  String _cid = '';
  bool _blocked = false;
  bool _e2eeEnabled = true;
  final ChatPowerService _chatPower = ChatPowerService();

  Future<void> _showSafetyNumberDialog() async {
    try {
      final e2ee = E2eeX25519Service();
      final myUid = c.me?.uid ?? '';
      final myPub = await e2ee.ensureIdentityKeyPair(
        publishForUid: myUid.isEmpty ? null : myUid,
      );
      final peerDoc = await FirebaseFirestore.instance
          .collection('e2ee_keys')
          .doc(widget.otherUid)
          .get();
      final peerB64 = peerDoc.data()?['publicKeyBase64'] as String?;
      if (!mounted) return;
      final safety = (peerB64 != null && peerB64.isNotEmpty)
          ? E2eeX25519Service.computeSafetyNumber(
              publicKeyA: Uint8List.fromList(myPub.bytes),
              publicKeyB: Uint8List.fromList(base64Decode(peerB64)),
            )
          : 'Peer key not published yet';
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: C.surfaceElevated,
          title: Text('E2EE Safety Number', style: display(22)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Verify this 12-digit number with ${widget.otherName} to confirm X25519 end-to-end encryption:',
                style: body(13, color: C.muted),
              ),
              const SizedBox(height: 14),
              SelectableText(
                safety,
                style: display(22, color: C.brass),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Close', style: body(14, color: C.brass)),
            ),
          ],
        ),
      );
    } catch (_) {}
  }

  bool _searchOpen = false;
  List<String> _searchMatches = const [];
  int _searchCursor = 0;

  List<ChatLine> _serverLines = const [];
  List<ChatRow> _cachedRows = const [];
  List<TypingUser> _typingUsers = const [];
  final Map<String, GlobalKey> _itemKeys = {};

  ReplyDraft? _replyDraft;
  ChatLine? _editingLine;
  int _limit = AppConstants.dmPageSize;
  String _error = '';

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    c.section = 'strangers';
    _chatScroll = SmartChatScrollController(reverse: true);
    _outbox.addListener(_onOutboxChanged);

    LocalCache.loadChatLines('dm_${widget.otherUid}').then((cached) {
      if (mounted && _serverLines.isEmpty && cached.isNotEmpty) {
        setState(() {
          _serverLines = cached;
          _cachedRows = buildChatRows(cached);
        });
        _chatScroll.onMessagesUpdated(
          previousCount: 0,
          newCount: cached.length,
          latestIsMine: false,
        );
      }
    });

    _peerSub = repo.peersStream().listen(
      (peers) {
        Peer? peer;
        for (final p in peers) {
          if (p.uid == widget.otherUid) peer = p;
        }
        final cid = peer?.conversationId ?? '';
        final blocked = peer?.blocked ?? false;
        if (mounted && blocked != _blocked) setState(() => _blocked = blocked);
        if (cid != _cid) _bind(cid);
        if (peer != null && peer.unread && cid.isNotEmpty) {
          unawaited(repo.markDmRead(widget.otherUid));
        }
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = humanError(e));
      },
    );
  }

  void _onOutboxChanged() {
    if (!mounted) return;
    setState(() {
      _cachedRows = buildChatRows([..._serverLines, ..._outbox.pendingLines]);
    });
  }

  void _bind(String cid) {
    _dmSub?.cancel();
    _typingSub?.cancel();
    _cid = cid;
    _chatScroll.resetForNewChat();
    if (cid.isEmpty) {
      if (mounted) {
        setState(() {
          _serverLines = const [];
          _cachedRows = buildChatRows(_outbox.pendingLines);
          _typingUsers = const [];
        });
      }
      return;
    }
    _dmSub = repo.dmStream(cid, limit: _limit).listen(
      (v) {
        if (!mounted) return;
        final prevCount = _serverLines.length;
        final latestIsMine = v.isNotEmpty && v.last.senderId == repo.uid;
        unawaited(LocalCache.saveChatLines('dm_${widget.otherUid}', v));
        _outbox.reconcileWithServerIds(v.map((line) => line.id).toSet());
        setState(() {
          _serverLines = v;
          _cachedRows = buildChatRows([...v, ..._outbox.pendingLines]);
        });
        _chatScroll.onMessagesUpdated(
          previousCount: prevCount,
          newCount: v.length,
          latestIsMine: latestIsMine,
        );
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = humanError(e));
      },
    );
    _typingSub = repo.typingStream('conversations/$cid').listen(
      (v) {
        if (mounted) setState(() => _typingUsers = v);
      },
      onError: (_) {},
    );
    unawaited(
      _chatPower.attachScreenshotGuard(
        threadId: cid,
        myFakeName: c.me?.fakeName ?? 'Someone',
        onLocalScreenshot: () {
          if (mounted) {
            showSnack(
              context,
              'Screenshot detected. The other person is notified.',
            );
          }
        },
      ),
    );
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

  void _loadOlder() {
    if (_cid.isEmpty) return;
    setState(() => _limit += AppConstants.dmPageStep);
    _bind(_cid);
  }

  GlobalKey _keyFor(String id) =>
      _itemKeys.putIfAbsent(id, () => GlobalKey(debugLabel: 'dm_$id'));

  @override
  void dispose() {
    c.section = '';
    final me = c.me;
    if (me != null && _cid.isNotEmpty) {
      unawaited(repo.setTyping('conversations/$_cid', me, false));
    }
    _outbox.removeListener(_onOutboxChanged);
    _outbox.dispose();
    unawaited(_chatPower.detachScreenshotGuard());
    _peerSub?.cancel();
    _dmSub?.cancel();
    _typingSub?.cancel();
    _chatScroll.dispose();
    _composerCtl.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  void _setReply(ChatLine line) {
    final mine = line.senderId == repo.uid;
    setState(() {
      _editingLine = null;
      _replyDraft = ReplyDraft(
        messageId: line.id,
        senderName: mine ? 'You' : widget.otherName,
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
      showCampusSheet(context, 'Send to ${widget.otherName}', [
        SheetLine('📷 Photo', () => _sendPhoto(me, viewOnce: false)),
        SheetLine('🔥 View-once photo', () => _sendPhoto(me, viewOnce: true)),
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
      () => repo.sendDm(
        me,
        widget.otherUid,
        widget.otherName,
        '${sticker.title} — ${sticker.caption}',
        encrypt: _e2eeEnabled,
      ),
    );
  }

  Future<void> _sendPhoto(Profile me, {required bool viewOnce}) async {
    final err = await guarded(() async {
      final cid =
          await repo.ensureConversation(me, widget.otherUid, widget.otherName);
      final media = await c.media.pickAndUploadImage(
        scope: 'dm',
        uid: me.uid,
        viewOnce: viewOnce,
        conversationId: cid,
      );
      if (media == null) return;
      final messageId = repo.newMessageId();
      await _outbox.enqueue(
        me: me,
        text: '',
        media: media,
        docId: messageId,
        sendAction: () => repo.sendDm(
          me,
          widget.otherUid,
          widget.otherName,
          '',
          media: media,
          messageId: messageId,
        ),
      );
    });
    if (mounted && err != null) setState(() => _error = err);
  }

  Future<void> _stopAndSendVoice() async {
    final me = c.me;
    if (me == null) return;
    final err = await guarded(() async {
      final cid =
          await repo.ensureConversation(me, widget.otherUid, widget.otherName);
      final media = await c.media.stopAndUploadVoice(
        scope: 'dm',
        uid: me.uid,
        conversationId: cid,
      );
      if (media == null) return;
      final messageId = repo.newMessageId();
      await _outbox.enqueue(
        me: me,
        text: '',
        media: media,
        docId: messageId,
        sendAction: () => repo.sendDm(
          me,
          widget.otherUid,
          widget.otherName,
          '',
          media: media,
          messageId: messageId,
        ),
      );
    });
    if (mounted && err != null) setState(() => _error = err);
  }

  Future<void> _run(Future<void> Function() fn) async {
    final err = await guarded(fn);
    if (mounted && err != null) setState(() => _error = err);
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
    unawaited(
      showCampusSheet(
        context,
        mine ? 'You' : widget.otherName,
        [
          SheetLine('Reply', () => _setReply(line)),
          if (line.text.isNotEmpty)
            SheetLine(
              'Copy',
              () => Clipboard.setData(ClipboardData(text: line.text)),
            ),
          if (line.canEditOrUnsend(myUid) &&
              line.text.isNotEmpty &&
              !line.encrypted &&
              _cid.isNotEmpty)
            SheetLine('Edit (within 2m)', () => _startEdit(line)),
          if (line.canEditOrUnsend(myUid) && _cid.isNotEmpty)
            SheetLine(
              'Unsend',
              () => _run(
                () => repo.unsendMessage(
                  scope: 'dm',
                  conversationId: _cid,
                  messageId: line.id,
                ),
              ),
              danger: true,
            ),
          if (!mine && !owner)
            SheetLine('Report', () async {
              await guarded(
                () => repo.report(
                  kind: 'dm',
                  targetId: line.id,
                  postId: _cid,
                  preview: line.encrypted
                      ? '[encrypted]'
                      : (line.text.isNotEmpty ? line.text : '[media]'),
                ),
              );
              if (mounted) showSnack(context, 'Reported. Thank you.');
            }),
          if (owner && _cid.isNotEmpty)
            SheetLine(
              'Delete',
              () => _run(() => repo.deleteDm(_cid, line.id)),
              danger: true,
            ),
          if (owner && !mine)
            SheetLine(
              'Ban',
              () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Ban ${widget.otherName}?',
                  text: 'They lose access until you unban them.',
                  yes: 'Ban',
                  danger: true,
                );
                if (ok) {
                  await _run(
                    () => repo.ban(line.senderId, fakeName: widget.otherName),
                  );
                }
              },
              danger: true,
            ),
        ],
        onReact: _cid.isNotEmpty
            ? (emoji) => _run(() => repo.toggleDmReaction(_cid, line.id, emoji))
            : null,
      ),
    );
  }

  Future<void> _blockThem() async {
    final me = c.me;
    if (me == null) return;
    final ok = await confirmDialog(
      context,
      title: 'Block ${widget.otherName}?',
      text:
          'You will stop seeing each other and this chat disappears. Neither of you is told.',
      yes: 'Block',
      danger: true,
    );
    if (!ok) return;
    final err =
        await guarded(() => repo.block(me, widget.otherUid, widget.otherName));
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me;
    final myUid = repo.uid ?? '';
    final hasMore = _serverLines.length >= _limit;

    return CampusScaffold(
      title: widget.otherName,
      subtitle: _typingUsers.isNotEmpty
          ? 'typing…'
          : (_e2eeEnabled ? '🔒 End-to-end encrypted' : null),
      isOffline: app.isOffline,
      actions: [
        IconButton(
          tooltip: 'E2EE safety number',
          icon: Icon(Icons.verified_user_outlined, color: C.brass, size: 20),
          onPressed: _showSafetyNumberDialog,
        ),
        IconButton(
          tooltip: 'Disappearing messages',
          icon: Icon(Icons.timer_outlined, color: C.fg, size: 20),
          onPressed: () async {
            final me = c.me;
            if (me == null) return;
            final cid = _cid.isNotEmpty
                ? _cid
                : await repo.ensureConversation(
                    me,
                    widget.otherUid,
                    widget.otherName,
                  );
            if (!mounted) return;
            final current = await _chatPower.watchDmBurnPolicy(cid).first;
            if (!mounted) return;
            if (!context.mounted) return;
            await showDmBurnTimerSheet(
              context: context,
              current: current,
              onSelect: (policy) {
                unawaited(
                  _chatPower.setDmBurnPolicy(
                    threadId: cid,
                    policy: policy,
                    actorName: me.fakeName,
                  ),
                );
              },
            );
          },
        ),
        IconButton(
          tooltip: _e2eeEnabled ? 'Disable E2E lock' : 'Enable E2E lock',
          icon: Icon(
            _e2eeEnabled ? Icons.lock_rounded : Icons.lock_open_rounded,
            color: _e2eeEnabled ? C.brass : C.muted,
            size: 20,
          ),
          onPressed: () {
            unawaited(HapticFeedback.selectionClick());
            setState(() => _e2eeEnabled = !_e2eeEnabled);
            showSnack(
              context,
              _e2eeEnabled
                  ? '🔒 E2E encryption enabled for outgoing messages.'
                  : 'Standard mode enabled.',
            );
          },
        ),
        IconButton(
          tooltip: 'Search chat',
          icon: Icon(
            _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: C.fg,
            size: 21,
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
        if (!_blocked)
          TextButton(
            onPressed: _blockThem,
            child: Text(
              'Block',
              style: body(13.5, color: C.danger, weight: FontWeight.w500),
            ),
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
                        hintText: 'Search messages…',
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
          Expanded(
            child: _blocked
                ? emptyNote(
                    "You can't reach ${widget.otherName}. Neither of you is told why.",
                  )
                : ListenableBuilder(
                    listenable: _chatScroll,
                    builder: (context, _) {
                      if (_cachedRows.isEmpty) {
                        return ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            const SizedBox(height: 24),
                            Text(
                              'Break the ice with ${widget.otherName}',
                              textAlign: TextAlign.center,
                              style: display(24),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Your first message goes through immediately. Tap a prompt or write your own:',
                              textAlign: TextAlign.center,
                              style: body(14, color: C.muted, height: 1.45),
                            ),
                            const SizedBox(height: 18),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final prompt
                                    in AppConstants.strangerIcebreakers)
                                  ActionChip(
                                    backgroundColor: C.surface,
                                    side: BorderSide(color: C.line),
                                    label: Text(
                                      prompt,
                                      style: body(13, color: C.fg),
                                    ),
                                    onPressed: () {
                                      unawaited(
                                        HapticFeedback.selectionClick(),
                                      );
                                      _composerCtl.text = prompt;
                                    },
                                  ),
                              ],
                            ),
                          ],
                        );
                      }
                      return Stack(
                        children: [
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
                                final row =
                                    _cachedRows[_cachedRows.length - 1 - i];
                                if (row is DayRow) return DayChip(row.label);
                                final b = row as BubbleRow;
                                final line = b.line;
                                return KeyedSubtree(
                                  key: _keyFor(line.id),
                                  child: SwipeToReply(
                                    onReply: () => _setReply(line),
                                    child: Bubble(
                                      line: line,
                                      mine: line.senderId == myUid,
                                      myUid: myUid,
                                      groupedWithPrev: b.groupedWithPrev,
                                      groupedWithNext: b.groupedWithNext,
                                      highlighted:
                                          _chatScroll.highlightedMessageId ==
                                              line.id,
                                      onLongPress: () => _menu(line),
                                      onRetry: () => _outbox.retry(line.id),
                                      onMarkViewed: _cid.isNotEmpty
                                          ? () => _run(
                                                () => repo.markMediaViewed(
                                                  scope: 'dm',
                                                  conversationId: _cid,
                                                  messageId: line.id,
                                                ),
                                              )
                                          : null,
                                      onDoubleTap: _cid.isNotEmpty
                                          ? () {
                                              showEmojiBurst(context);
                                              unawaited(
                                                _run(
                                                  () => repo.toggleDmReaction(
                                                    _cid,
                                                    line.id,
                                                    '🔥',
                                                  ),
                                                ),
                                              );
                                            }
                                          : null,
                                      onTapReaction: _cid.isNotEmpty
                                          ? (emoji) => _run(
                                                () => repo.toggleDmReaction(
                                                  _cid,
                                                  line.id,
                                                  emoji,
                                                ),
                                              )
                                          : null,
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
          if (!_blocked)
            Composer(
              placeholder: me?.isMuted == true
                  ? 'You are temporarily muted'
                  : (_e2eeEnabled
                      ? '🔒 Encrypted message…'
                      : 'Message ${widget.otherName}'),
              max: AppConstants.maxChatLength,
              draftKey: 'dm_${widget.otherUid}',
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
                if (me != null && _cid.isNotEmpty) {
                  unawaited(repo.setTyping('conversations/$_cid', me, typing));
                }
              },
              onSend: (text) async {
                if (me == null) return 'Something went wrong.';
                if (_editingLine != null && _cid.isNotEmpty) {
                  final target = _editingLine!;
                  final err = await guarded(
                    () => repo.editMessage(
                      scope: 'dm',
                      conversationId: _cid,
                      messageId: target.id,
                      newText: text,
                    ),
                  );
                  if (err == null && mounted) {
                    setState(() => _editingLine = null);
                  }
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
                  sendAction: () => repo.sendDm(
                    me,
                    widget.otherUid,
                    widget.otherName,
                    text,
                    reply: activeReply,
                    encrypt: _e2eeEnabled,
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
