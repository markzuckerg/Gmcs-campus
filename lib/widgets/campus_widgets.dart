import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/preferences.dart';
import '../core/theme.dart';
import '../core/theme_engine.dart';
import '../core/utils.dart';
import '../models/models.dart';
import 'media_widgets.dart';
import 'voice_recorder_bar.dart';

class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: child,
      ),
    );
  }
}

class PlainPage extends StatelessWidget {
  const PlainPage({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(24, 24, 24, 24),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: PhoneFrame(
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class CampusScaffold extends StatelessWidget {
  const CampusScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.isOffline = false,
    required this.child,
    this.actions = const [],
  });
  final String title;
  final String? subtitle;
  final bool isOffline;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: PhoneFrame(
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: C.line)),
                ),
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      icon: Icon(Icons.arrow_back, color: C.fg),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: display(21),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty)
                            Text(
                              subtitle!,
                              style: body(12, color: C.muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    ...actions,
                  ],
                ),
              ),
              OfflineBanner(isOffline: isOffline),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class Dot extends StatelessWidget {
  const Dot({super.key, this.color, this.size = 10});
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'New',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color ?? C.brass,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class HomeRow extends StatelessWidget {
  const HomeRow({
    super.key,
    required this.title,
    required this.detail,
    required this.dot,
    required this.onTap,
    this.badge,
    this.outlined = false,
  });

  final String title;
  final String detail;
  final bool dot;
  final String? badge;
  final bool outlined;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: dot
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(kRadius),
                boxShadow: [
                  BoxShadow(
                    color: C.brassGlow.withValues(alpha: 0.16),
                    blurRadius: 18,
                    spreadRadius: 0,
                  ),
                ],
              )
            : null,
        child: Material(
          color: outlined ? Colors.transparent : C.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadius),
            side: BorderSide(
              color: dot ? C.brass.withValues(alpha: 0.65) : C.line,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(kRadius),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(title, style: display(22))),
                      if (badge != null && badge!.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: C.brassSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badge!,
                            style: body(
                              11.5,
                              color: C.brass,
                              weight: FontWeight.w600,
                            ),
                          ),
                        )
                      else if (dot)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Dot(),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(detail, style: body(14, color: C.muted, height: 1.4)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ReactionStrip extends StatelessWidget {
  const ReactionStrip({
    super.key,
    required this.reactions,
    required this.myUid,
    required this.onToggle,
    this.alignEnd = false,
  });

  final Map<String, List<String>> reactions;
  final String myUid;
  final void Function(String emoji) onToggle;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();
    final entries = reactions.entries.where((e) => e.value.isNotEmpty).toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    if (entries.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 5,
        runSpacing: 4,
        alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
        children: [
          for (final entry in entries)
            GestureDetector(
              onTap: () {
                unawaited(HapticFeedback.selectionClick());
                onToggle(entry.key);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: entry.value.contains(myUid) ? C.brassSoft : C.surface2,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: entry.value.contains(myUid) ? C.brass : C.line,
                  ),
                ),
                child: Text(
                  '${entry.key} ${entry.value.length}',
                  style: body(
                    12,
                    color: entry.value.contains(myUid) ? C.brass : C.fg,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class Bubble extends StatelessWidget {
  const Bubble({
    super.key,
    required this.line,
    required this.mine,
    required this.myUid,
    this.name,
    this.groupedWithPrev = false,
    this.groupedWithNext = false,
    this.highlighted = false,
    this.onLongPress,
    this.onDoubleTap,
    this.onTapReaction,
    this.onTapQuote,
    this.onRetry,
    this.onMarkViewed,
  });

  final ChatLine line;
  final bool mine;
  final String myUid;
  final String? name;
  final bool groupedWithPrev;
  final bool groupedWithNext;
  final bool highlighted;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final void Function(String emoji)? onTapReaction;
  final VoidCallback? onTapQuote;
  final VoidCallback? onRetry;
  final VoidCallback? onMarkViewed;

  BorderRadius _bubbleRadius() {
    const r = Radius.circular(18);
    const tight = Radius.circular(6);
    if (mine) {
      return BorderRadius.only(
        topLeft: r,
        bottomLeft: r,
        topRight: groupedWithPrev ? tight : r,
        bottomRight: groupedWithNext ? tight : const Radius.circular(5),
      );
    }
    return BorderRadius.only(
      topRight: r,
      bottomRight: r,
      topLeft: groupedWithPrev ? tight : r,
      bottomLeft: groupedWithNext ? tight : const Radius.circular(5),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = ThemeEngine.instance.density == ChatDensity.compact;
    final maxW = MediaQuery.of(context).size.width.clamp(0, 430) * 0.82;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      padding: EdgeInsets.only(
        top: groupedWithPrev ? (compact ? 1 : 2) : (compact ? 5 : 8),
        bottom: groupedWithNext ? (compact ? 1 : 2) : (compact ? 3 : 5),
      ),
      decoration: BoxDecoration(
        color: highlighted ? C.brassSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (name != null && !groupedWithPrev)
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 4, bottom: 2),
              child: Text(name!, style: body(12, color: C.muted)),
            ),
          GestureDetector(
            onLongPress: line.deleted ? null : onLongPress,
            onDoubleTap: line.deleted
                ? null
                : () {
                    unawaited(HapticFeedback.lightImpact());
                    onDoubleTap?.call();
                  },
            child: Opacity(
              opacity: line.deliveryState == DeliveryState.sending ? 0.78 : 1.0,
              child: Container(
                constraints: BoxConstraints(maxWidth: maxW.toDouble()),
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 12 : 14,
                  vertical: compact ? 7 : 10,
                ),
                decoration: BoxDecoration(
                  color: line.deleted
                      ? C.surface
                      : (mine ? C.brass : C.surface),
                  borderRadius: _bubbleRadius(),
                  border: (mine && !line.deleted)
                      ? null
                      : Border.all(color: C.line.withValues(alpha: 0.7)),
                ),
                child: line.deleted
                    ? Text(
                        'Message unsent',
                        style: body(14, color: C.muted)
                            .copyWith(fontStyle: FontStyle.italic),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (line.hasReply)
                            GestureDetector(
                              onTap: onTapQuote,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 7),
                                padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? Colors.black.withValues(alpha: 0.14)
                                      : C.surface2,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border(
                                    left: BorderSide(
                                      color: mine ? C.brassInk : C.brass,
                                      width: 3,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      line.replyToName.isEmpty
                                          ? 'Message'
                                          : line.replyToName,
                                      style: body(
                                        11.5,
                                        color: mine ? C.brassInk : C.brass,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      line.replyToText,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: body(
                                        12.5,
                                        color: mine
                                            ? C.brassInk.withValues(alpha: 0.8)
                                            : C.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (line.hasMedia && line.mediaType == 'image') ...[
                            BlurToRevealMedia(
                              url: line.mediaUrl,
                              viewOnce: line.viewOnce,
                              alreadyViewed: line.viewedBy.contains(myUid),
                              mine: mine,
                              onMarkViewed: () => onMarkViewed?.call(),
                            ),
                            if (line.text.isNotEmpty) const SizedBox(height: 6),
                          ],
                          if (line.hasMedia && line.mediaType == 'voice') ...[
                            VoiceNoteBubble(
                              url: line.mediaUrl,
                              durationMs: line.audioDurationMs,
                              mine: mine,
                            ),
                            if (line.text.isNotEmpty) const SizedBox(height: 6),
                          ],
                          if (line.text.isNotEmpty)
                            Text(
                              line.text,
                              style: body(
                                15.5,
                                color: mine ? C.brassInk : C.fg,
                                height: 1.35,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (line.encrypted) ...[
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 10,
                                  color: mine
                                      ? C.brassInk.withValues(alpha: 0.65)
                                      : C.muted.withValues(alpha: 0.8),
                                ),
                                const SizedBox(width: 3),
                              ],
                              if (line.isEdited) ...[
                                Text(
                                  'edited · ',
                                  style: body(
                                    10,
                                    color: mine
                                        ? C.brassInk.withValues(alpha: 0.65)
                                        : C.muted.withValues(alpha: 0.8),
                                  ),
                                ),
                              ],
                              Text(
                                clockTime(line.createdAt),
                                style: body(
                                  10,
                                  color: mine
                                      ? C.brassInk.withValues(alpha: 0.65)
                                      : C.muted.withValues(alpha: 0.8),
                                ),
                              ),
                              if (mine) ...[
                                const SizedBox(width: 4),
                                DeliveryStatusTick(
                                  state: line.deliveryState,
                                  mine: mine,
                                  onRetry: onRetry,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          ),
          if (!line.deleted &&
              onTapReaction != null &&
              line.reactions.isNotEmpty)
            ReactionStrip(
              reactions: line.reactions,
              myUid: myUid,
              alignEnd: mine,
              onToggle: onTapReaction!,
            ),
        ],
      ),
    );
  }
}

class DayChip extends StatelessWidget {
  const DayChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: C.line.withValues(alpha: 0.6)),
          ),
          child: Text(label, style: body(11.5, color: C.muted)),
        ),
      ),
    );
  }
}

class ExpandableText extends StatefulWidget {
  const ExpandableText(this.text, {super.key, this.limit = 280});
  final String text;
  final int limit;

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final long = widget.text.length > widget.limit;
    final shown = (!long || _open)
        ? widget.text
        : '${widget.text.substring(0, widget.limit).trimRight()}…';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(shown, style: body(16, height: 1.45)),
        if (long)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Text(
                _open ? 'Show less' : 'Show more',
                style: body(14, color: C.brass, weight: FontWeight.w500),
              ),
            ),
          ),
      ],
    );
  }
}

/// v4 Composer featuring WhatsApp-grade Hold-to-Record mic button when text is empty.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.placeholder,
    required this.max,
    required this.draftKey,
    required this.onSend,
    this.replyDraft,
    this.onCancelReply,
    this.editingLine,
    this.onCancelEdit,
    this.onTypingChanged,
    this.onAttachTap,
    this.onStartVoice,
    this.onStopVoice,
    this.onCancelVoice,
    this.externalController,
  });

  final String placeholder;
  final int max;
  final String draftKey;
  final Future<String?> Function(String body) onSend;
  final ReplyDraft? replyDraft;
  final VoidCallback? onCancelReply;
  final ChatLine? editingLine;
  final VoidCallback? onCancelEdit;
  final void Function(bool typing)? onTypingChanged;
  final VoidCallback? onAttachTap;
  final Future<void> Function()? onStartVoice;
  final Future<void> Function()? onStopVoice;
  final Future<void> Function()? onCancelVoice;
  final TextEditingController? externalController;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late final TextEditingController _ctl;
  late final bool _ownsController;
  String _error = '';
  bool _busy = false;
  Timer? _typingIdleTimer;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.externalController == null;
    _ctl = widget.externalController ?? TextEditingController();
    CampusPreferences.loadDraft(widget.draftKey).then((d) {
      if (mounted && _ctl.text.isEmpty && d.isNotEmpty) {
        _ctl.text = d;
      }
    });
    _ctl.addListener(_onChanged);
  }

  void _onChanged() {
    CampusPreferences.saveDraftDebounced(widget.draftKey, _ctl.text);
    if (widget.onTypingChanged != null) {
      final hasText = _ctl.text.trim().isNotEmpty;
      widget.onTypingChanged!(hasText);
      _typingIdleTimer?.cancel();
      if (hasText) {
        _typingIdleTimer = Timer(const Duration(seconds: 4), () {
          widget.onTypingChanged?.call(false);
        });
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _typingIdleTimer?.cancel();
    widget.onTypingChanged?.call(false);
    _ctl.removeListener(_onChanged);
    if (_ownsController) _ctl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final text = _ctl.text;
    if (text.trim().isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await widget.onSend(text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) {
        _error = err;
      } else {
        _ctl.clear();
        CampusPreferences.saveDraftNow(widget.draftKey, '');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final len = _ctl.text.length;
    final hasText = _ctl.text.trim().isNotEmpty;
    final nearLimit = len >= widget.max - 80;
    final atLimit = len >= widget.max;
    final reply = widget.replyDraft;
    final editing = widget.editingLine;
    final showVoiceHold = !hasText &&
        editing == null &&
        widget.onStartVoice != null &&
        widget.onStopVoice != null &&
        widget.onCancelVoice != null;

    return Container(
      decoration: BoxDecoration(
        color: C.bg,
        border: Border(top: BorderSide(color: C.line)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (editing != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
              decoration: BoxDecoration(
                color: C.brassSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border(left: BorderSide(color: C.brass, width: 3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Editing message',
                      style: body(12.5, color: C.brass, weight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 18, color: C.brass),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onCancelEdit,
                  ),
                ],
              ),
            )
          else if (reply != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
              decoration: BoxDecoration(
                color: C.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border(left: BorderSide(color: C.brass, width: 3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Replying to ${reply.senderName}',
                          style: body(
                            12,
                            color: C.brass,
                            weight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          reply.previewText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: body(13, color: C.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 18, color: C.muted),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onCancelReply,
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (widget.onAttachTap != null && editing == null) ...[
                IconButton(
                  tooltip: 'Attach photo or poll',
                  icon: Icon(
                    Icons.add_circle_outline_rounded,
                    color: C.brass,
                    size: 26,
                  ),
                  onPressed: widget.onAttachTap,
                ),
              ],
              Expanded(
                child: TextField(
                  controller: _ctl,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(widget.max),
                  ],
                  style: body(16),
                  decoration: InputDecoration(hintText: widget.placeholder),
                ),
              ),
              const SizedBox(width: 8),
              if (showVoiceHold)
                VoiceHoldButton(
                  onStartRecord: widget.onStartVoice!,
                  onStopAndSend: widget.onStopVoice!,
                  onCancelRecord: widget.onCancelVoice!,
                )
              else
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(70, 48),
                    ),
                    onPressed: (_busy || !hasText) ? null : _send,
                    child: _busy
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: C.brassInk,
                            ),
                          )
                        : Text(editing != null ? 'Save' : 'Send'),
                  ),
                ),
            ],
          ),
          if (nearLimit)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text(
                '$len/${widget.max}',
                style: body(12, color: atLimit ? C.danger : C.muted),
              ),
            ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(_error, style: body(14, color: C.danger)),
            ),
        ],
      ),
    );
  }
}

class SheetLine {
  const SheetLine(this.label, this.onTap, {this.danger = false});
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

Future<void> showCampusSheet(
  BuildContext context,
  String title,
  List<SheetLine> lines, {
  void Function(String emoji)? onReact,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: C.surface,
    barrierColor: C.scrim,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: PhoneFrame(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (onReact != null) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: C.surface2,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        for (final emoji in AppConstants.quickReactions)
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              unawaited(HapticFeedback.lightImpact());
                              Navigator.of(ctx).pop();
                              onReact(emoji);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                  child: Text(title, style: body(14, color: C.muted)),
                ),
                for (final line in lines)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      line.onTap();
                    },
                    child: Container(
                      height: 48,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        line.label,
                        style: body(
                          16,
                          color: line.danger ? C.danger : C.fg,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text('Cancel', style: body(14, color: C.muted)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String text,
  String yes = 'Yes',
  String no = 'Cancel',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
      ),
      title: Text(title, style: display(22)),
      content: Text(text, style: body(15, color: C.muted, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(no),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            yes,
            style: TextStyle(color: danger ? C.danger : C.brass),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: C.surface2,
        content: Text(message, style: body(14)),
        duration: const Duration(seconds: 3),
      ),
    );
}

Widget emptyNote(String text) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: body(14, color: C.muted, height: 1.5),
        ),
      ),
    );

Widget loadingNote() => Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2.2, color: C.brass),
      ),
    );
