import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'marketplace_screen.dart';
import 'notes_and_attendance_screens.dart';
import 'quiz_and_capsule_screens.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Home Hub Section & Deep-Link Route Dispatcher
/// Connects Track 1 (Notes/PYQ Vault, 75% Attendance Calculator, Marketplace)
/// and Track 2 (Midnight Quiz Duel, Time Capsule) directly into HomeScreen.
/// ----------------------------------------------------------------------------
Route<void>? routeForTargetV6({
  required String target,
  required String myUid,
  required String myFakeName,
}) {
  switch (target) {
    case 'notes_vault':
      return MaterialPageRoute<void>(
        builder: (_) => NotesVaultScreen(myUid: myUid, myFakeName: myFakeName),
      );
    case 'attendance':
      return MaterialPageRoute<void>(
        builder: (_) => const AttendanceCalculatorScreen(),
      );
    case 'marketplace':
      return MaterialPageRoute<void>(
        builder: (_) =>
            CampusMarketplaceScreen(myUid: myUid, myFakeName: myFakeName),
      );
    case 'quiz_duel':
      return MaterialPageRoute<void>(
        builder: (_) => MidnightQuizDuelScreen(myFakeName: myFakeName),
      );
    case 'time_capsule':
      return MaterialPageRoute<void>(
        builder: (_) => const TimeCapsuleScreen(),
      );
  }
  return null;
}

class V6CampusSurvivalDeck extends StatelessWidget {
  const V6CampusSurvivalDeck({
    super.key,
    required this.myUid,
    required this.myFakeName,
  });

  final String myUid;
  final String myFakeName;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('CAMPUS SURVIVAL & RITUALS (v6.0)',
            style: body(12, color: C.brass),),
        const SizedBox(height: 10),
        _V6Tile(
          title: 'Notes & Viva PYQ Vault',
          subtitle: 'Subject-tagged MBBS summaries, mnemonics & viva traps.',
          badge: 'STUDY',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  NotesVaultScreen(myUid: myUid, myFakeName: myFakeName),
            ),
          ),
        ),
        _V6Tile(
          title: '75% Bunk Calculator',
          subtitle: 'Private on-device attendance & safe-bunk tracker.',
          badge: '75%+',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AttendanceCalculatorScreen(),
            ),
          ),
        ),
        _V6Tile(
          title: 'Campus Buy/Sell & Lost-Found',
          subtitle: 'Second-hand books, stethoscopes, aprons & lost IDs.',
          badge: 'BOARD',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  CampusMarketplaceScreen(myUid: myUid, myFakeName: myFakeName),
            ),
          ),
        ),
        _V6Tile(
          title: 'Midnight Quiz Duel',
          subtitle: '2-minute MBBS + campus lore battle & weekly leaderboard.',
          badge: 'PLAY',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MidnightQuizDuelScreen(myFakeName: myFakeName),
            ),
          ),
        ),
        _V6Tile(
          title: 'Campus Time Capsule',
          subtitle: 'Seal anonymous notes that unlock after Profs or Convocation.',
          badge: 'SEAL',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const TimeCapsuleScreen(),
            ),
          ),
        ),
      ],
    );
  }
}

class _V6Tile extends StatelessWidget {
  const _V6Tile({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: C.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: display(20)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: body(13, color: C.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: C.brassSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(badge, style: body(11, color: C.brass)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
