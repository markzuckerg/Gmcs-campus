import 'package:intl/intl.dart';

import '../models/models.dart';
import 'constants.dart';
import 'exceptions.dart';

final RegExp _invisibleChars =
    RegExp(r'[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF\u00AD\u180E]');
final RegExp _multiSpaces = RegExp(r' +');
final RegExp _excessNewlines = RegExp(r'\n{3,}');

String? cleanName(String raw) {
  final stripped = raw.replaceAll(_invisibleChars, '');
  final name = stripped.trim().replaceAll(_multiSpaces, ' ');
  if (!RegExp(r'^[A-Za-z0-9 ]{3,16}$').hasMatch(name)) return null;
  if (!RegExp(r'[A-Za-z]').hasMatch(name)) return null;
  if (AppConstants.reservedNames
      .contains(name.toLowerCase().replaceAll(' ', ''))) {
    return null;
  }
  return name;
}

String normalizeUserText(String raw, int maxLength) {
  final text = raw
      .replaceAll(_invisibleChars, '')
      .replaceAll(_excessNewlines, '\n\n')
      .trim();
  if (text.isEmpty) throw const CampusException('Write something first.');
  if (text.length > maxLength) {
    throw CampusException('Keep it under $maxLength characters.');
  }
  return text;
}

bool validMobile(String digits) => RegExp(r'^[6-9][0-9]{9}$').hasMatch(digits);

bool validEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

String formatPhone(String? phone) {
  if (phone == null || phone.isEmpty) return '';
  if (phone.startsWith('+91') && phone.length == 13) {
    final d = phone.substring(3);
    return '+91 ${d.substring(0, 5)} ${d.substring(5)}';
  }
  return phone;
}

String prettyTime(DateTime? t, {DateTime? now}) {
  if (t == null) return '';
  final ref = now ?? DateTime.now();
  final delta = ref.difference(t);
  if (delta.isNegative || delta.inSeconds < 60) return 'now';
  if (delta.inMinutes < 60) return '${delta.inMinutes}m';
  if (delta.inHours < 24) return '${delta.inHours}h';
  return DateFormat('d MMM', 'en').format(t);
}

String clockTime(DateTime t) => DateFormat('h:mm a', 'en').format(t);

/// Wall-clock time in Asia/Kolkata (UTC+5:30), independent of the device zone.
DateTime istNow([DateTime? now]) {
  final utc = (now ?? DateTime.now()).toUtc();
  return utc.add(const Duration(hours: 5, minutes: 30));
}

String formatDurationMs(int ms) {
  final totalSec = (ms / 1000).round().clamp(0, 3599);
  final min = totalSec ~/ 60;
  final sec = totalSec % 60;
  return '$min:${sec.toString().padLeft(2, '0')}';
}

String dayLabel(DateTime t, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  bool same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  if (same(t, ref)) return 'Today';
  if (same(t, ref.subtract(const Duration(days: 1)))) return 'Yesterday';
  return DateFormat('d MMMM yyyy', 'en').format(t);
}

String joinedLabel(DateTime? t) =>
    t == null ? '' : 'Joined ${DateFormat('d MMM yyyy', 'en').format(t)}';

bool showDot(RoomPulse pulse, DateTime? opened, String me) {
  final at = pulse.updatedAt;
  if (at == null) return false;
  if (pulse.updatedBy == me) return false;
  if (opened == null) return true;
  return at.isAfter(opened);
}

bool isRecentlyActive(DateTime? lastSeen, {DateTime? now}) {
  if (lastSeen == null) return false;
  final ref = now ?? DateTime.now();
  return ref.difference(lastSeen).inMinutes.abs() <= 5;
}

sealed class ChatRow {
  const ChatRow();
}

class DayRow extends ChatRow {
  const DayRow(this.label);
  final String label;
}

class BubbleRow extends ChatRow {
  const BubbleRow({
    required this.line,
    required this.groupedWithPrev,
    required this.groupedWithNext,
  });

  final ChatLine line;
  final bool groupedWithPrev;
  final bool groupedWithNext;
}

List<ChatRow> buildChatRows(List<ChatLine> lines, {DateTime? now}) {
  final out = <ChatRow>[];
  var lastDay = '';
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final label = dayLabel(line.createdAt, now: now);
    final dayChanged = label != lastDay;
    if (dayChanged) {
      out.add(DayRow(label));
      lastDay = label;
    }

    final prev = i > 0 ? lines[i - 1] : null;
    final next = i + 1 < lines.length ? lines[i + 1] : null;

    final groupedWithPrev = !dayChanged &&
        prev != null &&
        prev.senderId == line.senderId &&
        line.createdAt.difference(prev.createdAt).inSeconds.abs() <= 120;

    final nextSameDay =
        next != null && dayLabel(next.createdAt, now: now) == label;
    final groupedWithNext = nextSameDay &&
        next.senderId == line.senderId &&
        next.createdAt.difference(line.createdAt).inSeconds.abs() <= 120;

    out.add(
      BubbleRow(
        line: line,
        groupedWithPrev: groupedWithPrev,
        groupedWithNext: groupedWithNext,
      ),
    );
  }
  return out;
}
