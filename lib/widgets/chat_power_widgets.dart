import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v5_models.dart';
import '../services/chat_power_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Power-User Chat Widgets
/// - Disappearing DM Burn Timer Picker Sheet
/// - Screenshot Alert System Pill
/// - Threaded Reply Drawer Sheet
/// - Campus Sticker Card & Picker Tray
/// ----------------------------------------------------------------------------

/// Shows a bottom sheet allowing either DM participant to pick a burn timer.
Future<void> showDmBurnTimerSheet({
  required BuildContext context,
  required DmBurnPolicy current,
  required ValueChanged<DmBurnPolicy> onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: C.surfaceElevated,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Disappearing Messages', style: display(22)),
            const SizedBox(height: 4),
            Text(
              'New messages in this Stranger DM vanish automatically after the timer.',
              style: body(13, color: C.muted),
            ),
            const SizedBox(height: 14),
            ...DmBurnPolicy.values.map((policy) {
              final selected = policy == current;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: Icon(
                  selected ? Icons.local_fire_department : Icons.timer_outlined,
                  color: selected ? C.brass : C.muted,
                ),
                title: Text(policy.shortLabel, style: body(15, color: C.fg)),
                subtitle: Text(policy.description,
                    style: body(12, color: C.muted),),
                trailing: selected
                    ? Icon(Icons.check_circle, color: C.brass, size: 20)
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(policy);
                  Navigator.of(ctx).pop();
                },
              );
            }),
          ],
        ),
      ),
    ),
  );
}

/// System banner bubble rendered inline when a screenshot is captured in a DM.
class ScreenshotAlertBanner extends StatelessWidget {
  const ScreenshotAlertBanner({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: C.danger.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: C.danger.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.screenshot_outlined, color: C.danger, size: 15),
            const SizedBox(width: 6),
            Text(message, style: body(12, color: C.danger)),
          ],
        ),
      ),
    );
  }
}

/// Interactive thread counter chip attached under any chitchat bubble.
class ThreadCountChip extends StatelessWidget {
  const ThreadCountChip({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: C.brass.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forum_outlined, color: C.brass, size: 13),
            const SizedBox(width: 5),
            Text(
              count == 1 ? '1 thread reply' : '$count thread replies',
              style: body(11, color: C.brass),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full interactive bottom sheet for reading and posting inside a message thread.
class ThreadDrawerSheet extends StatefulWidget {
  const ThreadDrawerSheet({
    super.key,
    required this.parentMessageId,
    required this.parentSender,
    required this.parentText,
    required this.myFakeName,
  });

  final String parentMessageId;
  final String parentSender;
  final String parentText;
  final String myFakeName;

  @override
  State<ThreadDrawerSheet> createState() => _ThreadDrawerSheetState();
}

class _ThreadDrawerSheetState extends State<ThreadDrawerSheet> {
  final ChatPowerService _service = ChatPowerService();
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _sendReply() async {
    final txt = _ctrl.text.trim();
    if (txt.isEmpty) return;
    _ctrl.clear();
    await _service.postThreadReply(
      parentMessageId: widget.parentMessageId,
      senderName: widget.myFakeName,
      text: txt,
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: C.bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: C.line)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: C.line,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Thread', style: display(22)),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: C.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: C.brass.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.parentSender,
                            style: body(12, color: C.brass),),
                        const SizedBox(height: 4),
                        Text(widget.parentText, style: body(14, color: C.fg)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<ThreadReply>>(
                stream: _service.watchThreadReplies(widget.parentMessageId),
                builder: (context, snap) {
                  final replies = snap.data ?? const [];
                  if (replies.isEmpty) {
                    return Center(
                      child: Text(
                        'Start the side-thread here without flooding main chat.',
                        style: body(13, color: C.muted),
                      ),
                    );
                  }
                  return ListView.separated(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                    itemCount: replies.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final r = replies[idx];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: C.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: C.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.senderName, style: body(12, color: C.brass)),
                            const SizedBox(height: 3),
                            Text(r.text, style: body(14, color: C.fg)),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                8,
                14,
                MediaQuery.of(context).viewInsets.bottom + 12,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      style: body(14, color: C.fg),
                      decoration: InputDecoration(
                        hintText: 'Reply in thread...',
                        hintStyle: body(14, color: C.muted),
                        filled: true,
                        fillColor: C.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (_) => _sendReply(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _sendReply,
                    icon: Icon(Icons.send_rounded, color: C.brass),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Visual sticker card rendered inside chat timelines and the picker tray.
class CampusStickerCard extends StatelessWidget {
  const CampusStickerCard({
    super.key,
    required this.sticker,
    this.compact = false,
  });

  final CampusSticker sticker;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = Color(sticker.accentHex);
    return Container(
      width: compact ? 148 : 210,
      padding: EdgeInsets.all(compact ? 10 : 14),
      decoration: BoxDecoration(
        color: C.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(sticker.badgeText, style: body(10, color: accent)),
          ),
          const SizedBox(height: 6),
          Text(
            sticker.title,
            style: display(compact ? 15 : 19, color: C.fg),
            maxLines: 2,
          ),
          const SizedBox(height: 4),
          Text(
            sticker.caption,
            style: body(compact ? 11 : 12, color: C.muted),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Bottom tray for picking and sending custom GMCS campus stickers.
Future<CampusSticker?> showCampusStickerPicker({
  required BuildContext context,
  required int myKarmaPoints,
}) {
  return showModalBottomSheet<CampusSticker>(
    context: context,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('GMCS Sticker Pack', style: display(22)),
            const SizedBox(height: 12),
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: ChatPowerService.stickerCatalog.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final sticker = ChatPowerService.stickerCatalog[idx];
                  final locked = myKarmaPoints < sticker.requiresKarma;
                  return Opacity(
                    opacity: locked ? 0.45 : 1.0,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: locked
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              Navigator.of(ctx).pop(sticker);
                            },
                      child: Stack(
                        children: [
                          CampusStickerCard(sticker: sticker, compact: true),
                          if (locked)
                            Positioned(
                              right: 8,
                              top: 8,
                              child: Icon(Icons.lock, color: C.muted, size: 16),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
