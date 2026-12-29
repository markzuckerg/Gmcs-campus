import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/privacy_lock_service.dart';
import '../services/remote_config_telemetry_service.dart';
import '../services/smart_push_service.dart';
import '../services/voice_room_service.dart';
import 'campus_pulse_screen.dart';
import 'chai_table_screen.dart';
import 'crush_radar_screen.dart';
import 'karma_vault_screen.dart';
import 'popup_rooms_screen.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Home Hub Deck & Deep-Link Route Integration
/// Plugs all v5 pillars cleanly into HomeScreen, ProfileScreen, and FCM routing
/// while respecting live Remote Config kill-switches.
/// ----------------------------------------------------------------------------
Route<void>? routeForTargetV5({
  required String target,
  required String myUid,
  required String myFakeName,
  required VoiceRoomService voiceService,
}) {
  switch (target) {
    case 'crush_radar':
      return MaterialPageRoute<void>(
        builder: (_) => CrushRadarScreen(
          myUid: myUid,
          myFakeName: myFakeName,
        ),
      );
    case 'campus_pulse':
      return MaterialPageRoute<void>(
        builder: (_) => const CampusPulseScreen(),
      );
    case 'popup_rooms':
      return MaterialPageRoute<void>(
        builder: (_) => PopupRoomsScreen(
          myUid: myUid,
          myFakeName: myFakeName,
        ),
      );
    case 'chai_table':
      return MaterialPageRoute<void>(
        builder: (_) => ChaiTableLobbyScreen(
          voiceService: voiceService,
          myUid: myUid,
          myFakeName: myFakeName,
        ),
      );
    case 'karma_vault':
      return MaterialPageRoute<void>(
        builder: (_) => const KarmaVaultScreen(),
      );
  }
  return null;
}

/// Drop-in section rendered on HomeScreen showcasing the v5 viral & audio loops.
class V5HomeDeck extends StatelessWidget {
  const V5HomeDeck({
    super.key,
    required this.myUid,
    required this.myFakeName,
    required this.voiceService,
    required this.lockService,
    required this.pushService,
  });

  final String myUid;
  final String myFakeName;
  final VoiceRoomService voiceService;
  final PrivacyLockService lockService;
  final SmartPushService pushService;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: RemoteConfigTelemetryService.instance,
      builder: (context, _) {
        final flags = RemoteConfigTelemetryService.instance.flags;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('NEW IN v5.0', style: body(12, color: C.brass)),
                const Spacer(),
                GestureDetector(
                  onDoubleTap: () {
                    HapticFeedback.heavyImpact();
                    lockService.triggerQuickHidePanic();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: C.surface2,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '2x tap: Quick-Hide',
                      style: body(11, color: C.muted),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (flags.chaiTableEnabled)
              _V5DeckTile(
                title: 'Chai Table Audio',
                subtitle: 'Drop-in anonymous voice rooms (up to 8 speakers).',
                badge: 'AUDIO',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChaiTableLobbyScreen(
                      voiceService: voiceService,
                      myUid: myUid,
                      myFakeName: myFakeName,
                    ),
                  ),
                ),
              ),
            if (flags.crushRadarEnabled)
              _V5DeckTile(
                title: 'Crush Radar',
                subtitle: 'Double-opt-in SHA-256 secret crush matcher.',
                badge: 'SECRET',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CrushRadarScreen(
                      myUid: myUid,
                      myFakeName: myFakeName,
                    ),
                  ),
                ),
              ),
            if (flags.spotCheckinsEnabled)
              _V5DeckTile(
                title: 'Campus Pulse Heatmap',
                subtitle: '2-hour zero-GPS spot check-ins at Canteen & Library.',
                badge: 'LIVE',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CampusPulseScreen(),
                  ),
                ),
              ),
            if (flags.popupRoomsEnabled)
              _V5DeckTile(
                title: 'Pop-Up 24h Rooms',
                subtitle: 'Temporary student topic rooms that vanish in 24h.',
                badge: '24H',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PopupRoomsScreen(
                      myUid: myUid,
                      myFakeName: myFakeName,
                    ),
                  ),
                ),
              ),
            _V5DeckTile(
              title: 'Campus Karma & Vault',
              subtitle: 'Unlock avatar rings, reaction packs & bonus palettes.',
              badge: 'VAULT',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const KarmaVaultScreen(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _V5DeckTile extends StatelessWidget {
  const _V5DeckTile({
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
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
