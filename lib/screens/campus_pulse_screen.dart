import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v5_models.dart';
import '../services/viral_loops_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Live Anonymous Campus Spot Check-Ins & Heatmap
/// Zero GPS tracking: students voluntarily tap a real campus spot for a 2h vibe.
/// ----------------------------------------------------------------------------
class CampusPulseScreen extends StatefulWidget {
  const CampusPulseScreen({super.key});

  @override
  State<CampusPulseScreen> createState() => _CampusPulseScreenState();
}

class _CampusPulseScreenState extends State<CampusPulseScreen> {
  final ViralLoopsService _service = ViralLoopsService();
  String _selectedVibe = ViralLoopsService.spotVibeChips.first;
  bool _busy = false;

  Future<void> _toggleSpot(SpotPulseSummary summary) async {
    if (_busy) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _busy = true);
    try {
      if (summary.myCheckedIn) {
        await _service.clearSpotCheckin();
      } else {
        await _service.checkInAtSpot(
          spotId: summary.spot.id,
          vibe: _selectedVibe,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Campus Pulse', style: display(24)),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: Text(
              'Tap where you are hanging out (auto-clears in 2 hours, zero GPS).',
              style: body(13, color: C.muted),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: ViralLoopsService.spotVibeChips.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final vibe = ViralLoopsService.spotVibeChips[idx];
                final active = vibe == _selectedVibe;
                return ChoiceChip(
                  label: Text(vibe),
                  selected: active,
                  selectedColor: C.brass,
                  backgroundColor: C.surface,
                  labelStyle: body(
                    13,
                    color: active ? C.brassInk : C.fg,
                  ),
                  side: BorderSide(color: active ? C.brass : C.line),
                  onSelected: (_) => setState(() => _selectedVibe = vibe),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: StreamBuilder<List<SpotPulseSummary>>(
              stream: _service.watchCampusHeatmap(),
              builder: (context, snap) {
                final list = snap.data ?? const [];
                if (list.isEmpty) {
                  return Center(
                    child: CircularProgressIndicator(color: C.brass),
                  );
                }
                final maxCount = list.fold<int>(
                  1,
                  (prev, e) => e.activeCount > prev ? e.activeCount : prev,
                );
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final item = list[idx];
                    final heat = item.heatRatio(maxCount);
                    final accent = Color(item.spot.accentHex);
                    return InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _toggleSpot(item),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: item.myCheckedIn ? C.surfaceElevated : C.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: item.myCheckedIn ? accent : C.line,
                            width: item.myCheckedIn ? 1.5 : 1,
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
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    item.spot.iconCode,
                                    style: body(11, color: accent),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(item.spot.name, style: display(20)),
                                      Text(
                                        item.spot.zone,
                                        style: body(12, color: C.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: C.surface2,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${item.activeCount} here',
                                    style: body(12, color: accent),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: heat.clamp(0.06, 1.0),
                                minHeight: 6,
                                backgroundColor: C.surface2,
                                valueColor: AlwaysStoppedAnimation<Color>(accent),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.topVibes.isEmpty
                                        ? item.spot.tagline
                                        : 'Top vibes: ${item.topVibes.join(" • ")}',
                                    style: body(12, color: C.muted),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (item.myCheckedIn)
                                  Text(
                                    'Checked in • Tap to leave',
                                    style: body(11, color: C.online),
                                  ),
                              ],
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
