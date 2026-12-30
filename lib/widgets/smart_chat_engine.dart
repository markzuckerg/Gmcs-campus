import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'visual_fx.dart';

class SmartChatScrollController extends ChangeNotifier
    with WidgetsBindingObserver {
  SmartChatScrollController({this.reverse = false}) {
    scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    _lastBottomInset = _currentBottomInset();
  }

  /// When true, the chat [ListView] is reversed and offset 0 is the newest end.
  final bool reverse;

  final ScrollController scrollController = ScrollController();

  bool _isAtBottom = true;
  bool _primed = false;
  int _unreadCount = 0;
  double _lastBottomInset = 0.0;
  String? _highlightedMessageId;
  Timer? _highlightTimer;

  bool get isAtBottom => _isAtBottom;
  int get unreadCount => _unreadCount;
  String? get highlightedMessageId => _highlightedMessageId;
  bool get showJumpToBottom => !_isAtBottom;

  double _currentBottomInset() {
    final views = ui.PlatformDispatcher.instance.views;
    if (views.isEmpty) return 0.0;
    final v = views.first;
    final dpr = v.devicePixelRatio == 0 ? 1.0 : v.devicePixelRatio;
    return v.viewInsets.bottom / dpr;
  }

  double _distanceFromBottom(ScrollPosition pos) {
    return reverse ? pos.pixels : (pos.maxScrollExtent - pos.pixels);
  }

  double _latestOffset(ScrollPosition pos) {
    return reverse ? 0.0 : pos.maxScrollExtent;
  }

  void syncFromScroll() => _onScroll();

  void _onScroll() {
    if (!scrollController.hasClients) return;
    final pos = scrollController.position;
    final distanceFromBottom = _distanceFromBottom(pos);
    final nowAtBottom =
        distanceFromBottom <= AppConstants.bottomAnchorThresholdPx;

    var changed = false;
    if (nowAtBottom != _isAtBottom) {
      _isAtBottom = nowAtBottom;
      changed = true;
    }
    if (nowAtBottom && _unreadCount != 0) {
      _unreadCount = 0;
      changed = true;
    }
    if (changed || !nowAtBottom) notifyListeners();
  }

  @override
  void didChangeMetrics() {
    final nextInset = _currentBottomInset();
    final delta = nextInset - _lastBottomInset;
    _lastBottomInset = nextInset;

    if (delta == 0 || !scrollController.hasClients) return;

    if (delta > 0 && _isAtBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        final pos = scrollController.position;
        final target = reverse
            ? (pos.pixels - delta).clamp(0.0, pos.maxScrollExtent)
            : (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
        scrollController.jumpTo(target);
      });
    } else if (delta < 0 && _isAtBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        final pos = scrollController.position;
        if (pos.pixels > pos.maxScrollExtent) {
          scrollController.jumpTo(pos.maxScrollExtent);
        }
      });
    }
  }

  void onMessagesUpdated({
    required int previousCount,
    required int newCount,
    required bool latestIsMine,
  }) {
    final added = newCount - previousCount;
    final shouldFollow = !_primed || _isAtBottom || latestIsMine;

    if (shouldFollow) {
      if (_unreadCount != 0) {
        _unreadCount = 0;
        notifyListeners();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        final target = _latestOffset(scrollController.position);
        if (!_primed) {
          scrollController.jumpTo(target);
          if (newCount > 0) _primed = true;
        } else {
          scrollController.animateTo(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      });
    } else if (added > 0) {
      _unreadCount += added;
      notifyListeners();
    }
  }

  void jumpToLatest() {
    unawaited(HapticFeedback.selectionClick());
    _unreadCount = 0;
    _isAtBottom = true;
    notifyListeners();
    if (!scrollController.hasClients) return;
    scrollController.animateTo(
      _latestOffset(scrollController.position),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void flashMessage(String messageId, BuildContext? targetContext) {
    unawaited(HapticFeedback.lightImpact());
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
        alignment: 0.35,
      );
    }
    _highlightTimer?.cancel();
    _highlightedMessageId = messageId;
    notifyListeners();
    _highlightTimer = Timer(const Duration(milliseconds: 1200), () {
      _highlightedMessageId = null;
      notifyListeners();
    });
  }

  void resetForNewChat() {
    _primed = false;
    _isAtBottom = true;
    _unreadCount = 0;
    _highlightedMessageId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    scrollController.removeListener(_onScroll);
    scrollController.dispose();
    super.dispose();
  }
}

class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    super.key,
    required this.onReply,
    required this.child,
  });

  final VoidCallback onReply;
  final Widget child;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  double _dragOffset = 0.0;
  bool _triggered = false;

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final next = (_dragOffset + details.delta.dx * 0.65).clamp(0.0, 68.0);
    if (next >= AppConstants.swipeReplyThresholdPx && !_triggered) {
      _triggered = true;
      unawaited(HapticFeedback.lightImpact());
    } else if (next < AppConstants.swipeReplyThresholdPx && _triggered) {
      _triggered = false;
    }
    setState(() => _dragOffset = next);
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_triggered) widget.onReply();
    setState(() {
      _dragOffset = 0.0;
      _triggered = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final progress =
        (_dragOffset / AppConstants.swipeReplyThresholdPx).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 2)
            Positioned(
              left: 6,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.65 + (0.35 * progress),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _triggered ? C.brass : C.surface2,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      size: 18,
                      color: _triggered ? C.brassInk : C.fg,
                    ),
                  ),
                ),
              ),
            ),
          AnimatedContainer(
            duration: _dragOffset == 0
                ? const Duration(milliseconds: 180)
                : Duration.zero,
            curve: Curves.easeOutBack,
            transform: Matrix4.translationValues(_dragOffset, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class TypingIndicatorBar extends StatefulWidget {
  const TypingIndicatorBar({super.key, required this.typingUsers});
  final List<TypingUser> typingUsers;

  @override
  State<TypingIndicatorBar> createState() => _TypingIndicatorBarState();
}

class _TypingIndicatorBarState extends State<TypingIndicatorBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  String _label() {
    final active = widget.typingUsers;
    if (active.isEmpty) return '';
    if (active.length == 1) return '${active.first.fakeName} is typing';
    if (active.length == 2) {
      return '${active[0].fakeName} and ${active[1].fakeName} are typing';
    }
    return '${active.length} students are typing';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.typingUsers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _anim,
            builder: (context, _) {
              return Row(
                children: List.generate(3, (i) {
                  final phase = (_anim.value + i * 0.25) % 1.0;
                  final dy = phase < 0.5
                      ? -3.0 * (phase * 2)
                      : -3.0 * ((1 - phase) * 2);
                  return Transform.translate(
                    offset: Offset(0, dy),
                    child: Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.only(right: 3),
                      decoration: BoxDecoration(
                        color: C.brass,
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                }),
              );
            },
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _label(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body(12.5, color: C.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class JumpToLatestPill extends StatelessWidget {
  const JumpToLatestPill({
    super.key,
    required this.unreadCount,
    required this.onTap,
  });

  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassSurface(
        borderColor: C.brass.withValues(alpha: 0.7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (unreadCount > 0) ...[
              Text(
                '$unreadCount new',
                style: body(13, color: C.brass, weight: FontWeight.w600),
              ),
              const SizedBox(width: 6),
            ],
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: C.brass,
            ),
          ],
        ),
      ),
    );
  }
}
