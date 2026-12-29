import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Deep-Link URI Router & v5 What's-New Upgrade Sheet
/// Parses internal share links (gmcs://campus/popup/{id}, gmcs://campus/chai/{id},
/// gmcs://campus/crush, gmcs://campus/pulse) and displays a one-time v5.0
/// feature tour sheet for returning students upgrading from v4.0.
/// ----------------------------------------------------------------------------
enum DeepLinkKind { unknown, popupRoom, chaiTable, crushRadar, campusPulse, karmaVault }

@immutable
class ParsedCampusLink {
  const ParsedCampusLink({
    required this.kind,
    this.resourceId,
  });

  final DeepLinkKind kind;
  final String? resourceId;

  static ParsedCampusLink parse(String rawUri) {
    final uri = Uri.tryParse(rawUri.trim());
    if (uri == null) return const ParsedCampusLink(kind: DeepLinkKind.unknown);
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) {
      return const ParsedCampusLink(kind: DeepLinkKind.unknown);
    }
    switch (segments.first.toLowerCase()) {
      case 'popup':
        return ParsedCampusLink(
          kind: DeepLinkKind.popupRoom,
          resourceId: segments.length > 1 ? segments[1] : null,
        );
      case 'chai':
        return ParsedCampusLink(
          kind: DeepLinkKind.chaiTable,
          resourceId: segments.length > 1 ? segments[1] : null,
        );
      case 'crush':
        return const ParsedCampusLink(kind: DeepLinkKind.crushRadar);
      case 'pulse':
        return const ParsedCampusLink(kind: DeepLinkKind.campusPulse);
      case 'karma':
        return const ParsedCampusLink(kind: DeepLinkKind.karmaVault);
      default:
        return const ParsedCampusLink(kind: DeepLinkKind.unknown);
    }
  }
}

class V5WhatsNewSheet {
  static const String _kSeenKey = 'gmcs_v5_whats_new_seen';

  static Future<void> showIfNeeded(BuildContext context) async {
    final sp = await SharedPreferences.getInstance();
    if (sp.getBool(_kSeenKey) == true) return;
    await sp.setBool(_kSeenKey, true);
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: C.brassSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('GMCS CAMPUS v5.0', style: body(11, color: C.brass)),
              ),
              const SizedBox(height: 10),
              Text('What\'s new on campus', style: display(26)),
              const SizedBox(height: 14),
              _featureRow(
                'Chai Table Live Audio',
                'Drop-in anonymous voice rooms for up to 8 speakers with speaking rings.',
              ),
              _featureRow(
                'Crush Radar & Campus Pulse',
                'Double-opt-in SHA-256 secret crush matching + zero-GPS spot heatmaps.',
              ),
              _featureRow(
                'Pop-Up 24h Rooms & Threads',
                'Spin up temporary exam or fest rooms and keep debates in side-threads.',
              ),
              _featureRow(
                'Privacy Lock, Decoy PIN & Burn Timers',
                'Face ID/PIN lock, Anatomy Flashcards panic disguise, and DM screenshot alerts.',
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
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Explore v5.0'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _featureRow(String title, String sub) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: body(15, color: C.fg)),
          const SizedBox(height: 2),
          Text(sub, style: body(13, color: C.muted)),
        ],
      ),
    );
  }
}
