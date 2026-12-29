import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v5_models.dart';
import '../services/viral_loops_service.dart';
import '../widgets/visual_fx.dart';
import 'strangers_screens.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Double-Opt-In Crush Radar Screen
/// Students can secretly lock in up to 3 campus fake names. Nothing is ever
/// revealed unless the other person also picks you — zero embarrassment.
/// ----------------------------------------------------------------------------
class CrushRadarScreen extends StatefulWidget {
  const CrushRadarScreen({
    super.key,
    required this.myUid,
    required this.myFakeName,
    this.onOpenMatchDm,
  });

  final String myUid;
  final String myFakeName;
  final void Function(String dmThreadId, String partnerName)? onOpenMatchDm;

  @override
  State<CrushRadarScreen> createState() => _CrushRadarScreenState();
}

class _CrushRadarScreenState extends State<CrushRadarScreen> {
  final ViralLoopsService _service = ViralLoopsService();
  final TextEditingController _nameCtrl = TextEditingController();
  bool _submitting = false;
  String? _statusMsg;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitCrush() async {
    final target = _nameCtrl.text.trim();
    if (target.isEmpty || _submitting) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _submitting = true;
      _statusMsg = null;
    });
    try {
      final matched = await _service.submitCrush(
        myFakeName: widget.myFakeName,
        targetFakeName: target,
      );
      _nameCtrl.clear();
      if (!mounted) return;
      if (matched) {
        unawaited(HapticFeedback.heavyImpact());
        _showMutualMatchDialog(target);
      } else {
        setState(() {
          _statusMsg =
              'Locked secretly with SHA-256. They will never know unless they pick you too.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMsg = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showMutualMatchDialog(String matchedName) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: C.brass, width: 1.5),
        ),
        title: Text(
          'Mutual Crush Match',
          style: display(28, color: C.brass),
        ),
        content: Text(
          '$matchedName also had you on their Crush Radar. A private Stranger DM thread has been unlocked for both of you.',
          style: body(15, color: C.fg),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Awesome', style: body(15, color: C.brass)),
          ),
        ],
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
        title: Text('Crush Radar', style: display(24)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          _buildPrivacyHeroCard(),
          const SizedBox(height: 18),
          _buildInputCard(),
          if (_statusMsg != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: C.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: C.brass.withValues(alpha: 0.5)),
              ),
              child: Text(_statusMsg!, style: body(13, color: C.fg)),
            ),
          ],
          const SizedBox(height: 24),
          Text('MUTUAL MATCHES', style: body(12, color: C.brass)),
          const SizedBox(height: 10),
          StreamBuilder<List<CrushMatch>>(
            stream: _service.watchMyMatches(),
            builder: (context, snap) {
              final matches = snap.data ?? const [];
              if (matches.isEmpty) {
                return _buildEmptyBox(
                  'No mutual matches yet',
                  'When someone you picked also picks ${widget.myFakeName}, it unlocks here.',
                );
              }
              return Column(
                children: matches.map(_buildMatchCard).toList(),
              );
            },
          ),
          const SizedBox(height: 24),
          Text('YOUR SECRET SLOTS (MAX ${ViralLoopsService.maxActiveCrushes})',
              style: body(12, color: C.muted),),
          const SizedBox(height: 10),
          StreamBuilder<List<CrushEntry>>(
            stream: _service.watchMyCrushes(),
            builder: (context, snap) {
              final crushes = snap.data ?? const [];
              if (crushes.isEmpty) {
                return _buildEmptyBox(
                  'All 3 secret slots are open',
                  'Enter any GMCS locked fake name above to arm your radar.',
                );
              }
              return Column(
                children: crushes.map(_buildCrushSlotCard).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyHeroCard() {
    return GlassSurface(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      borderColor: C.brass.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: C.brassSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('DOUBLE OPT-IN', style: body(11, color: C.brass)),
              ),
              const Spacer(),
              Icon(Icons.verified_user_outlined, color: C.brass, size: 18),
            ],
          ),
          const SizedBox(height: 12),
          Text('Zero-embarrassment campus match.', style: display(24)),
          const SizedBox(height: 6),
          Text(
            'Every pick is hashed with salted SHA-256. Unrequited crushes stay invisible forever — only mutual picks reveal.',
            style: body(13, color: C.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildInputCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: C.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Enter their locked fake name', style: body(13, color: C.muted)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameCtrl,
                  style: body(16, color: C.fg),
                  decoration: InputDecoration(
                    hintText: 'e.g. Stargazer',
                    hintStyle: body(15, color: C.muted),
                    filled: true,
                    fillColor: C.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _submitting ? null : _submitCrush,
                style: ElevatedButton.styleFrom(
                  backgroundColor: C.brass,
                  foregroundColor: C.brassInk,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _submitting
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: C.brassInk,
                        ),
                      )
                    : const Text('Lock In'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMatchCard(CrushMatch match) {
    final partner = match.partnerNameFor(widget.myUid);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.brassSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: C.brass, width: 1.2),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: C.brass,
            foregroundColor: C.brassInk,
            child: const Icon(Icons.favorite, size: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(partner, style: display(20, color: C.fg)),
                Text('Mutual match unlocked', style: body(12, color: C.brass)),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              _service.markMatchRevealed(match.id);
              final partnerUid = match.partnerUidFor(widget.myUid);
              if (widget.onOpenMatchDm != null) {
                widget.onOpenMatchDm!(match.dmThreadId, partner);
                return;
              }
              if (partnerUid.isEmpty) return;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DmScreen(
                    otherUid: partnerUid,
                    otherName: partner,
                  ),
                ),
              );
            },
            child: Text('Open DM', style: body(14, color: C.brass)),
          ),
        ],
      ),
    );
  }

  Widget _buildCrushSlotCard(CrushEntry entry) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: entry.matched ? C.brass : C.line),
      ),
      child: Row(
        children: [
          Icon(
            entry.matched ? Icons.favorite : Icons.lock_outline,
            color: entry.matched ? C.brass : C.muted,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.matched
                      ? (entry.matchedFakeName ?? entry.targetDisplayHint)
                      : entry.targetDisplayHint,
                  style: body(15, color: C.fg),
                ),
                Text(
                  entry.matched
                      ? 'Matched!'
                      : 'SHA-256 armed • Waiting silently',
                  style: body(12, color: C.muted),
                ),
              ],
            ),
          ),
          if (!entry.matched)
            IconButton(
              icon: Icon(Icons.close, color: C.muted, size: 18),
              onPressed: () => _service.removeCrush(entry.id),
              tooltip: 'Remove silently',
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyBox(String title, String sub) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: body(15, color: C.fg)),
          const SizedBox(height: 4),
          Text(sub, style: body(13, color: C.muted)),
        ],
      ),
    );
  }
}
