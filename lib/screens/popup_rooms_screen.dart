import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v5_models.dart';
import '../services/viral_loops_service.dart';
import '../widgets/smart_chat_engine.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Ephemeral 24-Hour Pop-Up Rooms Lobby & Live Chat
/// Students spin up temporary topic rooms (e.g. Anatomy Viva Panic, Fest Night)
/// that auto-archive after 24 hours.
/// ----------------------------------------------------------------------------
class PopupRoomsScreen extends StatefulWidget {
  const PopupRoomsScreen({
    super.key,
    required this.myUid,
    required this.myFakeName,
  });

  final String myUid;
  final String myFakeName;

  @override
  State<PopupRoomsScreen> createState() => _PopupRoomsScreenState();
}

class _PopupRoomsScreenState extends State<PopupRoomsScreen> {
  final ViralLoopsService _service = ViralLoopsService();
  String _selectedTopic = 'All';

  void _openCreateSheet() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String topic = ViralLoopsService.popupTopicTags.first;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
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
              Text('Launch 24h Pop-Up Room', style: display(24)),
              const SizedBox(height: 6),
              Text(
                'Auto-destructs in 24 hours. Great for exam cramming, fest hype, or hostel banter.',
                style: body(13, color: C.muted),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titleCtrl,
                maxLength: 60,
                style: body(15, color: C.fg),
                decoration: InputDecoration(
                  hintText: 'Room title (e.g. Anatomy Viva Panic)',
                  hintStyle: body(14, color: C.muted),
                  filled: true,
                  fillColor: C.surface2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                maxLength: 140,
                style: body(14, color: C.fg),
                decoration: InputDecoration(
                  hintText: 'Short vibe or ground rule (optional)',
                  hintStyle: body(14, color: C.muted),
                  filled: true,
                  fillColor: C.surface2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ViralLoopsService.popupTopicTags.map((tag) {
                  final active = tag == topic;
                  return ChoiceChip(
                    label: Text(tag),
                    selected: active,
                    selectedColor: C.brass,
                    backgroundColor: C.surface,
                    labelStyle: body(12, color: active ? C.brassInk : C.fg),
                    onSelected: (_) => setModalState(() => topic = tag),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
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
                    if (titleCtrl.text.trim().length < 4) return;
                    final id = await _service.createPopupRoom(
                      title: titleCtrl.text.trim(),
                      topicTag: topic,
                      description: descCtrl.text.trim(),
                      creatorName: widget.myFakeName,
                    );
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    if (!mounted) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PopupRoomChatScreen(
                          roomId: id,
                          roomTitle: titleCtrl.text.trim(),
                          myUid: widget.myUid,
                          myFakeName: widget.myFakeName,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Room for 24h'),
                ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      descCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final filters = ['All', ...ViralLoopsService.popupTopicTags];
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Pop-Up Rooms', style: display(24)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _openCreateSheet,
              icon: Icon(Icons.add_circle_outline, color: C.brass, size: 18),
              label: Text('New 24h', style: body(14, color: C.brass)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final f = filters[idx];
                final active = f == _selectedTopic;
                return ChoiceChip(
                  label: Text(f),
                  selected: active,
                  selectedColor: C.brass,
                  backgroundColor: C.surface,
                  labelStyle: body(12, color: active ? C.brassInk : C.fg),
                  onSelected: (_) => setState(() => _selectedTopic = f),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: StreamBuilder<List<PopupRoom>>(
              stream:
                  _service.watchActivePopupRooms(topicFilter: _selectedTopic),
              builder: (context, snap) {
                final rooms = snap.data ?? const [];
                if (rooms.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'No active pop-up rooms here',
                            style: display(22),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Spin up a 24-hour room for tonight\'s viva, match, or hostel debate.',
                            style: body(14, color: C.muted),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _openCreateSheet,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: C.brass,
                              foregroundColor: C.brassInk,
                            ),
                            child: const Text('Create Pop-Up Room'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  itemCount: rooms.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final room = rooms[idx];
                    return InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PopupRoomChatScreen(
                              roomId: room.id,
                              roomTitle: room.title,
                              myUid: widget.myUid,
                              myFakeName: widget.myFakeName,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: C.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: room.isPinnedByOwner ? C.brass : C.line,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: C.brassSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    room.topicTag,
                                    style: body(11, color: C.brass),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  room.remainingLabel,
                                  style: body(12, color: C.online),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(room.title, style: display(22)),
                            if (room.description.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                room.description,
                                style: body(13, color: C.muted),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: 10),
                            Text(
                              'Started by ${room.creatorName} • ${room.messageCount} messages',
                              style: body(12, color: C.muted),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Live chat view inside a 24-hour Pop-Up Room using v4's SmartChatScrollController.
class PopupRoomChatScreen extends StatefulWidget {
  const PopupRoomChatScreen({
    super.key,
    required this.roomId,
    required this.roomTitle,
    required this.myUid,
    required this.myFakeName,
  });

  final String roomId;
  final String roomTitle;
  final String myUid;
  final String myFakeName;

  @override
  State<PopupRoomChatScreen> createState() => _PopupRoomChatScreenState();
}

class _PopupRoomChatScreenState extends State<PopupRoomChatScreen> {
  final ViralLoopsService _service = ViralLoopsService();
  final SmartChatScrollController _scroll =
      SmartChatScrollController(reverse: true);
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _scroll.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final txt = _ctrl.text.trim();
    if (txt.isEmpty) return;
    _ctrl.clear();
    await _service.sendPopupMessage(
      roomId: widget.roomId,
      senderName: widget.myFakeName,
      text: txt,
    );
    _scroll.jumpToLatest();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.roomTitle, style: display(20)),
            Text('24h Ephemeral Room', style: body(11, color: C.brass)),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<PopupRoomMessage>>(
              stream: _service.watchPopupMessages(widget.roomId),
              builder: (context, snap) {
                final msgs = snap.data ?? const [];
                if (msgs.isEmpty) {
                  return Center(
                    child: Text(
                      'Room is live. Drop the first message.',
                      style: body(14, color: C.muted),
                    ),
                  );
                }
                return ListView.builder(
                  controller: _scroll.scrollController,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: msgs.length,
                  itemBuilder: (context, idx) {
                    final m = msgs[idx];
                    final mine = m.uid == widget.myUid;
                    return Align(
                      alignment:
                          mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.78,
                        ),
                        decoration: BoxDecoration(
                          color: mine ? C.brass : C.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: mine ? null : Border.all(color: C.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!mine)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  m.senderName,
                                  style: body(11, color: C.brass),
                                ),
                              ),
                            Text(
                              m.text,
                              style: body(
                                15,
                                color: mine ? C.brassInk : C.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: BoxDecoration(
                color: C.bg,
                border: Border(top: BorderSide(color: C.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      style: body(15, color: C.fg),
                      decoration: InputDecoration(
                        hintText: 'Say something before the room vanishes...',
                        hintStyle: body(14, color: C.muted),
                        filled: true,
                        fillColor: C.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _send,
                    icon: Icon(Icons.send_rounded, color: C.brass),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
