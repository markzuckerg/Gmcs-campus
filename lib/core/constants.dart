/// Application-wide constants shared across repositories, rules, and UI.
abstract final class AppConstants {

  static const int maxChatLength = 500;
  static const int maxPostLength = 800;
  static const int maxReplyLength = 400;
  static const int maxReportPreviewLength = 200;
  static const int maxInboxSnippetLength = 80;
  static const int maxReplySnippetLength = 120;
  static const int maxDraftLength = 800;
  static const int editWindowSeconds = 120;

  static const int chitchatPageSize = 150;
  static const int chitchatPageStep = 100;
  static const int confessionsPageSize = 50;
  static const int confessionsPageStep = 50;
  static const int dmPageSize = 150;
  static const int dmPageStep = 100;

  static const double bottomAnchorThresholdPx = 72.0;
  static const double swipeReplyThresholdPx = 48.0;
  static const int typingTtlSeconds = 6;
  static const int maxVoiceSeconds = 60;

  static const List<String> quickReactions = ['🔥', '💀', '❤️', '😂', '👀', '🫡'];

  static const List<ConfessionTag> confessionTags = [
    ConfessionTag('all', 'All', '✨'),
    ConfessionTag('crush', 'Crush', '💘'),
    ConfessionTag('tea', 'Campus Tea', '🫖'),
    ConfessionTag('rant', 'Rant', '😤'),
    ConfessionTag('hot_take', 'Hot Take', '🔥'),
    ConfessionTag('late_night', 'Late Night', '🌙'),
    ConfessionTag('meme', 'Meme', '💀'),
  ];

  static const List<String> campusVibes = [
    '',
    '☕ At the canteen',
    '📚 Library grind',
    '🌙 Night owl',
    '🎧 Just vibing',
    '💀 Surviving exams',
    '👀 Here for the tea',
    '🏥 On clinicals',
  ];

  static const List<String> strangerIcebreakers = [
    'Unpopular opinion about GMCS — go.',
    'What is keeping you awake right now?',
    'Rate today from 1 to 10 without context.',
    'Best spot on campus when you want peace?',
    'Canteen coffee or chai? Choose carefully.',
    'Tell me something you would never say in lecture.',
  ];

  static const Set<String> reservedNames = {
    'admin',
    'owner',
    'gmcs',
    'anonymous',
    'you',
    'confession',
    'moderator',
    'system',
    'support',
  };
}

class ConfessionTag {
  const ConfessionTag(this.id, this.label, this.emoji);
  final String id;
  final String label;
  final String emoji;

  static ConfessionTag byId(String id) {
    for (final t in AppConstants.confessionTags) {
      if (t.id == id) return t;
    }
    return AppConstants.confessionTags.first;
  }
}
