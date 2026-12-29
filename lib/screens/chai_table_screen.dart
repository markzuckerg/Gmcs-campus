import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v5_models.dart';
import '../services/voice_room_service.dart';
import '../services/webrtc_audio_engine.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Chai Table Drop-In Voice Rooms UI
/// Lobby + Live Stage with animated speaking rings, raise-hand queue, and
/// host moderation controls.
/// ----------------------------------------------------------------------------
class ChaiTableLobbyScreen extends StatefulWidget {
  const ChaiTableLobbyScreen({
    super.key,
    required this.voiceService,
    required this.myUid,
    required this.myFakeName,
    this.myRingCosmeticId,
  });

  final VoiceRoomService voiceService;
  final String myUid;
  final String myFakeName;
  final String? myRingCosmeticId;

  @override
  State<ChaiTableLobbyScreen> createState() => _ChaiTableLobbyScreenState();
}

class _ChaiTableLobbyScreenState extends State<ChaiTableLobbyScreen> {
  void _openCreateTableSheet() {
    final titleCtrl = TextEditingController();
    String selectedVibe = VoiceRoomService.vibeTags.first;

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
              Text('Start a Chai Table', style: display(24)),
              const SizedBox(height: 6),
              Text(
                'Anonymous drop-in audio room. Up to 8 speakers; closes automatically when empty.',
                style: body(13, color: C.muted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: titleCtrl,
                maxLength: 56,
                style: body(15, color: C.fg),
                decoration: InputDecoration(
                  hintText: 'Table topic (e.g. 2 AM Hostel Guitar & Stories)',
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: VoiceRoomService.vibeTags.map((tag) {
                  final active = tag == selectedVibe;
                  return ChoiceChip(
                    label: Text(tag),
                    selected: active,
                    selectedColor: C.brass,
                    backgroundColor: C.surface,
                    labelStyle: body(12, color: active ? C.brassInk : C.fg),
                    onSelected: (_) => setModalState(() => selectedVibe = tag),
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
                    final title = titleCtrl.text.trim();
                    if (title.length < 3) return;
                    final id = await widget.voiceService.createRoom(
                      title: title,
                      vibeTag: selectedVibe,
                      hostName: widget.myFakeName,
                      ringCosmeticId: widget.myRingCosmeticId,
                    );
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    if (!mounted) return;
                    _pushStage(id, title);
                  },
                  child: const Text('Go Live'),
                ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(titleCtrl.dispose);
  }

  void _pushStage(String roomId, String title) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChaiTableStageScreen(
          voiceService: widget.voiceService,
          roomId: roomId,
          initialTitle: title,
          myUid: widget.myUid,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Chai Table Audio', style: display(24)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _openCreateTableSheet,
              icon: Icon(Icons.mic_none_rounded, color: C.brass, size: 18),
              label: Text('Host', style: body(14, color: C.brass)),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<VoiceRoom>>(
        stream: widget.voiceService.watchLiveRooms(),
        builder: (context, snap) {
          final rooms = snap.data ?? const [];
          if (rooms.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.graphic_eq_rounded, color: C.brass, size: 44),
                    const SizedBox(height: 12),
                    Text('No live tables right now', style: display(22)),
                    const SizedBox(height: 6),
                    Text(
                      'Start an anonymous Chai Table for late-night hostel chatter or exam debriefs.',
                      style: body(14, color: C.muted),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: _openCreateTableSheet,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: C.brass,
                        foregroundColor: C.brassInk,
                      ),
                      child: const Text('Start a Chai Table'),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            itemCount: rooms.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, idx) {
              final r = rooms[idx];
              return InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () async {
                  unawaited(HapticFeedback.mediumImpact());
                  await widget.voiceService.joinRoom(
                    room: r,
                    myFakeName: widget.myFakeName,
                    ringCosmeticId: widget.myRingCosmeticId,
                  );
                  if (!mounted) return;
                  _pushStage(r.id, r.title);
                },
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: C.brass.withValues(alpha: 0.45)),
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
                              color: C.online.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'LIVE • ${r.vibeTag}',
                              style: body(11, color: C.online),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${r.totalParticipants} listening',
                            style: body(12, color: C.brass),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(r.title, style: display(22)),
                      const SizedBox(height: 6),
                      Text(
                        'Hosted by ${r.hostName} • ${r.speakerCount}/${r.maxSpeakers} on mic',
                        style: body(13, color: C.muted),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Active live audio stage screen with animated speaking rings & raise-hand queue.
class ChaiTableStageScreen extends StatefulWidget {
  const ChaiTableStageScreen({
    super.key,
    required this.voiceService,
    required this.roomId,
    required this.initialTitle,
    required this.myUid,
  });

  final VoiceRoomService voiceService;
  final String roomId;
  final String initialTitle;
  final String myUid;

  @override
  State<ChaiTableStageScreen> createState() => _ChaiTableStageScreenState();
}

class _ChaiTableStageScreenState extends State<ChaiTableStageScreen> {
  WebRtcAudioEngine get _rtc => widget.voiceService.rtc;
  StreamSubscription<List<VoiceParticipant>>? _partSub;
  VoiceRole? _seenRole;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      if (_rtc.roomId != widget.roomId) {
        await _rtc.startSession(
          roomId: widget.roomId,
          startWithMic: widget.voiceService.localRole != VoiceRole.listener,
        );
      }
    } catch (_) {}
    if (!mounted) return;
    _partSub = widget.voiceService
        .watchParticipants(widget.roomId)
        .listen(_onParticipants);
  }

  void _onParticipants(List<VoiceParticipant> all) {
    VoiceParticipant? me;
    final live = <String>{};
    for (final p in all) {
      if (p.uid == widget.myUid) {
        me = p;
      } else {
        live.add(p.uid);
      }
    }
    if (me != null) {
      final prev = _seenRole;
      _seenRole = me.role;
      widget.voiceService.applyRemoteSelf(me);
      final speaker = me.role != VoiceRole.listener;
      final becameSpeaker = speaker && prev == VoiceRole.listener;
      final needsMic = speaker && prev == null && !_rtc.hasLocalAudio;
      if (becameSpeaker || needsMic) {
        _rtc.ensureMicrophone(enabled: !me.isMuted);
      }
    }
    for (final uid in live) {
      _rtc.connectToPeer(uid);
    }
    _rtc.dropPeersExcept(live);
  }

  @override
  void dispose() {
    _partSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final voiceService = widget.voiceService;
    final roomId = widget.roomId;
    final initialTitle = widget.initialTitle;
    final myUid = widget.myUid;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text(initialTitle, style: display(20)),
        actions: [
          TextButton(
            onPressed: () async {
              await voiceService.leaveActiveRoom(
                closeIfHost: voiceService.localRole == VoiceRole.host,
              );
              if (context.mounted) Navigator.of(context).pop();
            },
            child: Text('Leave', style: body(14, color: C.danger)),
          ),
        ],
      ),
      body: StreamBuilder<List<VoiceParticipant>>(
        stream: voiceService.watchParticipants(roomId),
        builder: (context, snap) {
          final all = snap.data ?? const [];
          final speakers = all.where((p) => p.role != VoiceRole.listener).toList();
          final listeners =
              all.where((p) => p.role == VoiceRole.listener).toList();
          final raisedHands = listeners.where((p) => p.handRaised).toList();
          final isHost = all.any(
            (p) => p.uid == myUid && p.role == VoiceRole.host,
          );

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  children: [
                    Text('ON STAGE (${speakers.length}/8)',
                        style: body(12, color: C.brass),),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: speakers
                          .map((p) => _SpeakerTile(
                                participant: p,
                                canModerate: isHost && p.uid != myUid,
                                onDemote: () => voiceService.demoteToListener(
                                  roomId: roomId,
                                  targetUid: p.uid,
                                ),
                              ),)
                          .toList(),
                    ),
                    if (isHost && raisedHands.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text('HANDS RAISED (${raisedHands.length})',
                          style: body(12, color: C.online),),
                      const SizedBox(height: 10),
                      ...raisedHands.map(
                        (p) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: C.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: C.online.withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(p.fakeName,
                                    style: body(14, color: C.fg),),
                              ),
                              TextButton(
                                onPressed: () => voiceService.promoteToSpeaker(
                                  roomId: roomId,
                                  targetUid: p.uid,
                                ),
                                child: Text('Give Mic',
                                    style: body(13, color: C.online),),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Text('LISTENERS (${listeners.length})',
                        style: body(12, color: C.muted),),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: listeners
                          .map(
                            (p) => Chip(
                              backgroundColor: C.surface,
                              side: BorderSide(
                                color: p.handRaised ? C.brass : C.line,
                              ),
                              label: Text(
                                p.handRaised
                                    ? '${p.fakeName} (Hand up)'
                                    : p.fakeName,
                                style: body(12, color: C.fg),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
              _VoiceControlBar(
                voiceService: voiceService,
                onToggleMute: () async {
                  await voiceService.toggleMute();
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SpeakerTile extends StatelessWidget {
  const _SpeakerTile({
    required this.participant,
    required this.canModerate,
    required this.onDemote,
  });

  final VoiceParticipant participant;
  final bool canModerate;
  final VoidCallback onDemote;

  @override
  Widget build(BuildContext context) {
    final speaking = participant.isSpeaking;
    return GestureDetector(
      onLongPress: canModerate ? onDemote : null,
      child: SizedBox(
        width: 96,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: speaking ? C.online : C.line,
                  width: speaking ? 3 : 1.5,
                ),
              ),
              child: CircleAvatar(
                radius: 30,
                backgroundColor: C.surface2,
                child: Text(
                  participant.fakeName.isNotEmpty
                      ? participant.fakeName[0].toUpperCase()
                      : '?',
                  style: display(24, color: C.brass),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              participant.fakeName,
              style: body(12, color: C.fg),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              participant.role == VoiceRole.host
                  ? 'Host'
                  : (participant.isMuted ? 'Muted' : 'Speaking'),
              style: body(
                10,
                color: participant.isMuted ? C.muted : C.online,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceControlBar extends StatelessWidget {
  const _VoiceControlBar({
    required this.voiceService,
    required this.onToggleMute,
  });
  final VoiceRoomService voiceService;
  final Future<void> Function() onToggleMute;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: voiceService,
      builder: (context, _) {
        final isListener = voiceService.localRole == VoiceRole.listener;
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: C.surface,
              border: Border(top: BorderSide(color: C.line)),
            ),
            child: Row(
              children: [
                if (isListener)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: voiceService.toggleRaiseHand,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: voiceService.handRaised
                            ? C.brass
                            : C.surface2,
                        foregroundColor:
                            voiceService.handRaised ? C.brassInk : C.fg,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: const Icon(Icons.pan_tool_alt_outlined, size: 18),
                      label: Text(
                        voiceService.handRaised
                            ? 'Lower Hand'
                            : 'Raise Hand to Speak',
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onToggleMute,
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            voiceService.localMuted ? C.surface2 : C.online,
                        foregroundColor:
                            voiceService.localMuted ? C.fg : C.brassInk,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: Icon(
                        voiceService.localMuted ? Icons.mic_off : Icons.mic,
                        size: 20,
                      ),
                      label: Text(
                        voiceService.localMuted ? 'Unmute Mic' : 'Mic Live',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
