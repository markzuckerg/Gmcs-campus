import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/preferences.dart';
import '../core/theme.dart';
import '../services/privacy_lock_service.dart';
import '../services/smart_push_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Privacy Lock, Decoy PIN & Smart Push Control Center
/// Lets students configure Face ID / Fingerprint lock, 4-digit PIN, optional
/// Decoy PIN (Anatomy Flashcards disguise), Quick-Hide Panic test, lock-screen
/// notification redaction, DND Quiet Hours, and Hostel Data Saver mode.
/// ----------------------------------------------------------------------------
class PrivacyAndPushSettingsScreen extends StatefulWidget {
  const PrivacyAndPushSettingsScreen({
    super.key,
    required this.lockService,
    required this.pushService,
  });

  final PrivacyLockService lockService;
  final SmartPushService pushService;

  @override
  State<PrivacyAndPushSettingsScreen> createState() =>
      _PrivacyAndPushSettingsScreenState();
}

class _PrivacyAndPushSettingsScreenState
    extends State<PrivacyAndPushSettingsScreen> {
  bool _hostelDataSaver = false;

  @override
  void initState() {
    super.initState();
    CampusPreferences.hostelDataSaver().then((enabled) {
      if (mounted) setState(() => _hostelDataSaver = enabled);
    });
  }

  void _openPinSetupSheet() {
    final pinCtrl = TextEditingController();
    final decoyCtrl = TextEditingController();
    bool useBiometrics = widget.lockService.biometricEnabled;
    String? error;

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
              Text('Configure App Lock & Decoy PIN', style: display(22)),
              const SizedBox(height: 6),
              Text(
                'Your primary PIN unlocks GMCS CAMPUS. Your optional Decoy PIN opens an MBBS Anatomy Flashcards screen instead.',
                style: body(13, color: C.muted),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                style: body(16, color: C.fg),
                decoration: InputDecoration(
                  labelText: 'Primary 4-digit PIN',
                  labelStyle: body(13, color: C.muted),
                  filled: true,
                  fillColor: C.surface2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: decoyCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                style: body(16, color: C.fg),
                decoration: InputDecoration(
                  labelText: 'Optional Decoy 4-digit PIN',
                  labelStyle: body(13, color: C.muted),
                  filled: true,
                  fillColor: C.surface2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: C.brass,
                title: Text('Enable Fingerprint / Face ID',
                    style: body(14, color: C.fg),),
                value: useBiometrics,
                onChanged: (v) => setModalState(() => useBiometrics = v),
              ),
              if (error != null) ...[
                Text(error!, style: body(13, color: C.danger)),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 10),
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
                    try {
                      await widget.lockService.configurePins(
                        primaryPin: pinCtrl.text.trim(),
                        decoyPin: decoyCtrl.text.trim(),
                        enableBiometrics: useBiometrics,
                      );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                    } catch (e) {
                      setModalState(() {
                        error = e.toString().replaceFirst('Invalid argument(s): ', '');
                      });
                    }
                  },
                  child: const Text('Save Privacy Lock'),
                ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      pinCtrl.dispose();
      decoyCtrl.dispose();
    });
  }

  String _formatHour(int hour) {
    final h = hour % 24;
    final suffix = h >= 12 ? 'PM' : 'AM';
    final displayHour = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$displayHour:00 $suffix';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Privacy & Smart Push', style: display(24)),
      ),
      body: AnimatedBuilder(
        animation: Listenable.merge([widget.lockService, widget.pushService]),
        builder: (context, _) {
          final lock = widget.lockService;
          final prefs = widget.pushService.prefs;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Text('BIOMETRIC LOCK & QUICK-HIDE',
                  style: body(12, color: C.brass),),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: C.line),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.fingerprint, color: C.brass),
                      title: Text(
                        lock.lockEnabled ? 'App Lock Active' : 'Set Up App Lock',
                        style: body(15, color: C.fg),
                      ),
                      subtitle: Text(
                        lock.hasDecoyPin
                            ? 'Primary PIN + Anatomy Decoy PIN armed'
                            : 'Protect chats with Face ID, Fingerprint, or PIN',
                        style: body(12, color: C.muted),
                      ),
                      trailing: TextButton(
                        onPressed: _openPinSetupSheet,
                        child: Text(
                          lock.lockEnabled ? 'Edit' : 'Enable',
                          style: body(13, color: C.brass),
                        ),
                      ),
                    ),
                    if (lock.lockEnabled)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: lock.disableLock,
                          child: Text(
                            'Disable Lock',
                            style: body(12, color: C.danger),
                          ),
                        ),
                      ),
                    Divider(color: C.line),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.visibility_off_outlined, color: C.brass),
                      title: Text('Test Quick-Hide Panic Switch',
                          style: body(15, color: C.fg),),
                      subtitle: Text(
                        'Instantly disguises app as MBBS Anatomy Flashcards. Triple-tap title to return.',
                        style: body(12, color: C.muted),
                      ),
                      trailing: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: C.brass,
                          side: BorderSide(color: C.brass),
                        ),
                        onPressed: () {
                          HapticFeedback.heavyImpact();
                          lock.triggerQuickHidePanic();
                        },
                        child: const Text('Test'),
                      ),
                    ),
                  ],
                ),
                ),
              ),
              const SizedBox(height: 24),
              Text('PRIVACY-FIRST PUSH ALERTS (FCM)',
                  style: body(12, color: C.brass),),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: C.line),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: Column(
                  children: [
                    SwitchListTile(
                      activeThumbColor: C.brass,
                      title: Text('Lock-Screen Redaction',
                          style: body(15, color: C.fg),),
                      subtitle: Text(
                        'Show "New whisper on GMCS CAMPUS" instead of message text.',
                        style: body(12, color: C.muted),
                      ),
                      value: prefs.redactLockScreen,
                      onChanged: (v) => widget.pushService.updatePreferences(
                        prefs.copyWith(redactLockScreen: v),
                      ),
                    ),
                    SwitchListTile(
                      activeThumbColor: C.brass,
                      title: Text('DND Quiet Hours',
                          style: body(15, color: C.fg),),
                      subtitle: Text(
                        'Silence non-critical alerts from ${_formatHour(prefs.quietStartHour)} to ${_formatHour(prefs.quietEndHour)}.',
                        style: body(12, color: C.muted),
                      ),
                      value: prefs.quietHoursEnabled,
                      onChanged: (v) => widget.pushService.updatePreferences(
                        prefs.copyWith(quietHoursEnabled: v),
                      ),
                    ),
                    SwitchListTile(
                      activeThumbColor: C.brass,
                      title: Text('Chai Table Audio Alerts',
                          style: body(15, color: C.fg),),
                      value: prefs.voiceRoomAlerts,
                      onChanged: (v) => widget.pushService.updatePreferences(
                        prefs.copyWith(voiceRoomAlerts: v),
                      ),
                    ),
                    SwitchListTile(
                      activeThumbColor: C.brass,
                      title: Text('Crush Radar Match Alerts',
                          style: body(15, color: C.fg),),
                      value: prefs.crushAlerts,
                      onChanged: (v) => widget.pushService.updatePreferences(
                        prefs.copyWith(crushAlerts: v),
                      ),
                    ),
                  ],
                ),
                ),
              ),
              const SizedBox(height: 24),
              Text('HOSTEL WI-FI MEDIA ENGINE', style: body(12, color: C.brass)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: C.line),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
                  activeThumbColor: C.brass,
                  title: Text('Hostel Data Saver Mode',
                      style: body(15, color: C.fg),),
                  subtitle: Text(
                    'Aggressively compresses photos to 720px WebP & voice notes to 32 kbps AAC with blur-up previews.',
                    style: body(12, color: C.muted),
                  ),
                  value: _hostelDataSaver,
                  onChanged: (v) {
                    setState(() => _hostelDataSaver = v);
                    CampusPreferences.setHostelDataSaver(v);
                  },
                ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
