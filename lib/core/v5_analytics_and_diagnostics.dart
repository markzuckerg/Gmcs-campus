import 'package:material_ui/material_ui.dart';

import '../services/media_compression_service.dart';
import '../services/remote_config_telemetry_service.dart';
import 'theme.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Owner Kill-Switch & Live Telemetry Inspector Sheet
/// Lets the app owner inspect active Remote Config flags, toggle kill-switches
/// locally for testing, and check live network compression budgets.
/// ----------------------------------------------------------------------------
class OwnerKillSwitchInspectorSheet extends StatefulWidget {
  const OwnerKillSwitchInspectorSheet({super.key});

  @override
  State<OwnerKillSwitchInspectorSheet> createState() =>
      _OwnerKillSwitchInspectorSheetState();
}

class _OwnerKillSwitchInspectorSheetState
    extends State<OwnerKillSwitchInspectorSheet> {
  final MediaCompressionService _media = MediaCompressionService();
  NetworkTier _tier = NetworkTier.wifiFast;

  @override
  void initState() {
    super.initState();
    _detectTier();
  }

  Future<void> _detectTier() async {
    final t = await _media.detectNetworkTier();
    if (mounted) setState(() => _tier = t);
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = RemoteConfigTelemetryService.instance;
    return AnimatedBuilder(
      animation: telemetry,
      builder: (context, _) {
        final flags = telemetry.flags;
        final profile = AdaptiveMediaProfile.forTier(_tier);
        return SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            decoration: BoxDecoration(
              color: C.bg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(26)),
              border: Border(top: BorderSide(color: C.line)),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Remote Config Kill-Switches', style: display(22)),
                  const SizedBox(height: 4),
                  Text(
                    'Network Tier: ${_tier.name} • Max Photo: ${profile.maxWidth}px (${profile.webpQuality}% WebP) • Voice: ${profile.voiceBitrateBps ~/ 1000} kbps',
                    style: body(12, color: C.muted),
                  ),
                  const SizedBox(height: 14),
                  _flagToggle(
                    'Maintenance Mode (Global Lock)',
                    flags.maintenanceMode,
                    (v) => telemetry.applyLocalOverride(
                      flags.copyWith(maintenanceMode: v),
                    ),
                  ),
                  _flagToggle(
                    'Chai Table Live Audio Rooms',
                    flags.chaiTableEnabled,
                    (v) => telemetry.applyLocalOverride(
                      flags.copyWith(chaiTableEnabled: v),
                    ),
                  ),
                  _flagToggle(
                    'Crush Radar Double-Opt-In',
                    flags.crushRadarEnabled,
                    (v) => telemetry.applyLocalOverride(
                      flags.copyWith(crushRadarEnabled: v),
                    ),
                  ),
                  _flagToggle(
                    'Campus Pulse Spot Check-Ins',
                    flags.spotCheckinsEnabled,
                    (v) => telemetry.applyLocalOverride(
                      flags.copyWith(spotCheckinsEnabled: v),
                    ),
                  ),
                  _flagToggle(
                    '24-Hour Pop-Up Rooms',
                    flags.popupRoomsEnabled,
                    (v) => telemetry.applyLocalOverride(
                      flags.copyWith(popupRoomsEnabled: v),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: C.brass,
                            side: BorderSide(color: C.brass),
                          ),
                          onPressed: telemetry.refreshFlags,
                          child: const Text('Sync Remote Config'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _flagToggle(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeThumbColor: C.brass,
      title: Text(label, style: body(14, color: C.fg)),
      value: value,
      onChanged: onChanged,
    );
  }
}
