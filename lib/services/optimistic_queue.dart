import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Represents a locally queued message awaiting server acknowledgment.
class PendingOutbound {
  PendingOutbound({
    required this.localId,
    required this.line,
    required this.sendAction,
    this.retainUntilReconciled = false,
    this.errorMessage = '',
  });

  final String localId;
  ChatLine line;
  final Future<void> Function() sendAction;

  /// When true, a successful send keeps the stub until [OptimisticOutbox.reconcileWithServerIds]
  /// sees this pre-generated Firestore document id. Avoids a send-then-echo flicker.
  final bool retainUntilReconciled;
  String errorMessage;
}

/// Manages instant optimistic message rendering, delivery ticks, and tap-to-retry.
class OptimisticOutbox extends ChangeNotifier {
  final List<PendingOutbound> _items = [];
  int _seq = 0;

  List<ChatLine> get pendingLines => _items.map((e) => e.line).toList();

  /// Hides any optimistic stub whose pre-generated Firestore doc ID already arrived from server.
  void reconcileWithServerIds(Set<String> serverIds) {
    final before = _items.length;
    _items.removeWhere((e) => serverIds.contains(e.localId));
    if (_items.length != before) notifyListeners();
  }

  /// Inserts an optimistic message immediately into the chat stream, fires
  /// [sendAction], and either drops the stub (auto ids) or keeps it until
  /// [reconcileWithServerIds] when [docId] is the Firestore document id.
  Future<String?> enqueue({
    required Profile me,
    required String text,
    ReplyDraft? reply,
    MediaPayload? media,
    bool encrypted = false,
    String? docId,
    required Future<void> Function() sendAction,
  }) async {
    _seq += 1;
    final preset = docId != null && docId.isNotEmpty;
    final localId = preset
        ? docId
        : 'local_${DateTime.now().millisecondsSinceEpoch}_$_seq';
    final stub = ChatLine(
      id: localId,
      senderId: me.uid,
      senderName: me.fakeName,
      senderStreak: me.streakDays,
      text: encrypted ? '🔒 Encrypting...' : text,
      encrypted: encrypted,
      createdAt: DateTime.now(),
      replyToId: reply?.messageId ?? '',
      replyToName: reply?.senderName ?? '',
      replyToText: reply?.previewText ?? '',
      mediaUrl: media?.url ?? '',
      mediaType: media?.type ?? '',
      viewOnce: media?.viewOnce ?? false,
      audioDurationMs: media?.audioDurationMs ?? 0,
      deliveryState: DeliveryState.sending,
    );

    final entry = PendingOutbound(
      localId: localId,
      line: stub,
      sendAction: sendAction,
      retainUntilReconciled: preset,
    );
    _items.add(entry);
    notifyListeners();

    return _execute(entry);
  }

  Future<String?> retry(String localId) async {
    final idx = _items.indexWhere((e) => e.localId == localId);
    if (idx == -1) return null;
    final entry = _items[idx];
    entry.line = _copyState(entry.line, DeliveryState.sending);
    entry.errorMessage = '';
    notifyListeners();
    return _execute(entry);
  }

  void discard(String localId) {
    _items.removeWhere((e) => e.localId == localId);
    notifyListeners();
  }

  Future<String?> _execute(PendingOutbound entry) async {
    try {
      await entry.sendAction();
      if (entry.retainUntilReconciled) {
        entry.line = _copyState(entry.line, DeliveryState.sent);
      } else {
        _items.removeWhere((e) => e.localId == entry.localId);
      }
      notifyListeners();
      return null;
    } catch (e) {
      entry.line = _copyState(entry.line, DeliveryState.failed);
      entry.errorMessage = e.toString();
      notifyListeners();
      return entry.errorMessage;
    }
  }

  ChatLine _copyState(ChatLine l, DeliveryState next) => ChatLine(
        id: l.id,
        senderId: l.senderId,
        senderName: l.senderName,
        senderStreak: l.senderStreak,
        text: l.text,
        createdAt: l.createdAt,
        replyToId: l.replyToId,
        replyToName: l.replyToName,
        replyToText: l.replyToText,
        reactions: l.reactions,
        mediaUrl: l.mediaUrl,
        mediaType: l.mediaType,
        viewOnce: l.viewOnce,
        viewedBy: l.viewedBy,
        audioDurationMs: l.audioDurationMs,
        editedAt: l.editedAt,
        deleted: l.deleted,
        shadow: l.shadow,
        encrypted: l.encrypted,
        nonce: l.nonce,
        deliveryState: next,
      );
}
