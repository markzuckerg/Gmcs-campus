import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/optimistic_queue.dart';
import '../services/remote_config_telemetry_service.dart';
import '../services/repo.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';
import '../widgets/smart_chat_engine.dart';
import '../widgets/visual_fx.dart';

/// Late-Night "After Hours" ephemeral room: unlocks 10:00 PM – 4:00 AM IST
/// and wipes automatically at sunrise via Cloud Function.
class AfterHoursScreen extends StatefulWidget {
  const AfterHoursScreen({super.key});

  static bool isOpenNow([DateTime? now]) {
    final t = istNow(now);
    return t.hour >= 22 || t.hour < 4;
  }

  static String timeUntilOpen([DateTime? now]) {
    final t = istNow(now);
    if (isOpenNow(now)) return 'Open now';
    final target = DateTime.utc(t.year, t.month, t.day, 22);
    final diff = target.difference(t);
    if (diff.isNegative) return 'Open now';
    return '${diff.inHours}h ${diff.inMinutes % 60}m';
  }

  @override
  State<AfterHoursScreen> createState() => _AfterHoursScreenState();
}

class _AfterHoursScreenState extends State<AfterHoursScreen> {
  late final AppController c;
  late final Repo repo;
  late final SmartChatScrollController _chatScroll;
  final OptimisticOutbox _outbox = OptimisticOutbox();

  StreamSubscription<List<ChatLine>>? _chatSub;
  List<ChatLine> _serverLines = const [];
  List<ChatRow> _cachedRows = const [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    _chatScroll = SmartChatScrollController(reverse: true);
    _outbox.addListener(_rebuildRows);

    final featureOn =
        RemoteConfigTelemetryService.instance.flags.afterHoursEnabled;
    if ((featureOn && AfterHoursScreen.isOpenNow()) || c.isOwner) {
      _chatSub = repo.afterHoursStream().listen(
        (v) {
          if (!mounted) return;
          final prev = _serverLines.length;
          final latestIsMine = v.isNotEmpty && v.last.senderId == repo.uid;
          _outbox.reconcileWithServerIds(v.map((line) => line.id).toSet());
          setState(() {
            _loading = false;
            _serverLines = v;
            _cachedRows = buildChatRows([...v, ..._outbox.pendingLines]);
          });
          _chatScroll.onMessagesUpdated(
            previousCount: prev,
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
  }

  void _rebuildRows() {
    if (!mounted) return;
    setState(() {
      _cachedRows = buildChatRows([..._serverLines, ..._outbox.pendingLines]);
    });
  }

  @override
  void dispose() {
    _outbox.removeListener(_rebuildRows);
    _outbox.dispose();
    _chatSub?.cancel();
    _chatScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me;
    final myUid = repo.uid ?? '';
    final featureOn =
        RemoteConfigTelemetryService.instance.flags.afterHoursEnabled;
    final unlocked = (featureOn && AfterHoursScreen.isOpenNow()) || app.isOwner;

    return CampusScaffold(
      title: '🌙 After Hours',
      subtitle: '10 PM – 4 AM · Wipes automatically at sunrise',
      isOffline: app.isOffline,
      child: !unlocked
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('🌙', style: display(54)),
                    const SizedBox(height: 14),
                    Text('Room is sleeping', style: display(28)),
                    const SizedBox(height: 8),
                    Text(
                      'After Hours opens every night from 10:00 PM to 4:00 AM. Everything said here disappears at sunrise.',
                      textAlign: TextAlign.center,
                      style: body(14.5, color: C.muted, height: 1.5),
                    ),
                    const SizedBox(height: 18),
                    GlassSurface(
                      child: Text(
                        'Opens in ${AfterHoursScreen.timeUntilOpen()}',
                        style:
                            body(14, color: C.brass, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: ListenableBuilder(
                    listenable: _chatScroll,
                    builder: (context, _) {
                      if (_loading) return loadingNote();
                      if (_cachedRows.isEmpty) {
                        return emptyNote(
                          'After Hours is live. Everything here vanishes at 4:00 AM.',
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
                              itemCount: _cachedRows.length,
                              itemBuilder: (context, i) {
                                final row =
                                    _cachedRows[_cachedRows.length - 1 - i];
                                if (row is DayRow) return DayChip(row.label);
                                final b = row as BubbleRow;
                                final line = b.line;
                                final mine = line.senderId == myUid;
                                return SpringBubbleEntrance(
                                  child: Bubble(
                                    line: line,
                                    mine: mine,
                                    myUid: myUid,
                                    name: mine
                                        ? 'You'
                                        : line.displayNameWithFlair,
                                    groupedWithPrev: b.groupedWithPrev,
                                    groupedWithNext: b.groupedWithNext,
                                    onRetry: () => _outbox.retry(line.id),
                                    onDoubleTap: () {
                                      showEmojiBurst(context);
                                      unawaited(
                                        repo.toggleRoomReaction(
                                          'after_hours',
                                          line.id,
                                          '🔥',
                                        ),
                                      );
                                    },
                                    onTapReaction: (emoji) => guarded(
                                      () => repo.toggleRoomReaction(
                                        'after_hours',
                                        line.id,
                                        emoji,
                                      ),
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
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(_error, style: body(14, color: C.danger)),
                    ),
                  ),
                Composer(
                  placeholder: 'Say it before sunrise…',
                  max: AppConstants.maxChatLength,
                  draftKey: 'after_hours',
                  onSend: (text) async {
                    if (me == null) return 'Something went wrong.';
                    unawaited(HapticFeedback.selectionClick());
                    final messageId = repo.newMessageId();
                    return _outbox.enqueue(
                      me: me,
                      text: text,
                      docId: messageId,
                      sendAction: () => repo.sendAfterHours(
                        me,
                        text,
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
