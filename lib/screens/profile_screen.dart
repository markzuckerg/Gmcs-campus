import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../core/theme.dart';
import '../core/theme_engine.dart';
import '../core/utils.dart';
import '../core/v5_analytics_and_diagnostics.dart';
import '../models/models.dart';
import '../services/repo.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';
import 'karma_vault_screen.dart';
import 'owner_dashboard_screen.dart';
import 'privacy_and_push_settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final AppController c;
  late final Repo repo;
  final List<StreamSubscription<dynamic>> _subs = [];
  Map<String, Hide> _hides = const {};
  String _error = '';

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    _subs.add(
      repo.hidesStream().listen(
        (v) {
          if (mounted) setState(() => _hides = v);
        },
        onError: (Object e) {
          if (mounted) setState(() => _error = humanError(e));
        },
      ),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _setVibe(String vibe) async {
    unawaited(HapticFeedback.selectionClick());
    final err = await guarded(() => repo.setVibe(vibe));
    if (mounted && err != null) setState(() => _error = err);
  }

  Future<void> _unblock(Hide hide) async {
    final me = c.me;
    if (me == null) return;
    final name = hide.fakeName.isEmpty ? 'this person' : hide.fakeName;
    final ok = await confirmDialog(
      context,
      title: 'Unblock $name?',
      text:
          'They show up in the directory again. The old chat does not come back.',
      yes: 'Unblock',
    );
    if (!ok) return;
    final err = await guarded(() => repo.unblock(me, hide.uid));
    if (mounted && err != null) setState(() => _error = err);
  }

  Future<void> _logout() async {
    final ok = await confirmDialog(
      context,
      title: 'Log out?',
      text: 'Your fake name stays on this number.',
      yes: 'Log out',
      no: 'Stay',
    );
    if (ok) await c.logOut();
  }

  Future<void> _deleteAccount() async {
    final ok = await confirmDialog(
      context,
      title: 'Delete your account?',
      text:
          'This removes your name, number and chats from your side. Your old posts stay nameless on campus. '
          'This cannot be undone.',
      yes: 'Delete',
      danger: true,
    );
    if (!ok) return;
    final err = await guarded(() async {
      await repo.deleteAccount();
      await c.afterAccountDeleted();
    });
    if (mounted && err != null) setState(() => _error = err);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me;
    final owner = app.isOwner;
    final myUid = me?.uid ?? '';
    final blocked =
        _hides.values.where((h) => h.active && h.canUnblock(myUid)).toList();

    return ListenableBuilder(
      listenable: ThemeEngine.instance,
      builder: (context, _) {
        final te = ThemeEngine.instance;
        return CampusScaffold(
          title: 'Profile & Themes',
          isOffline: app.isOffline,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
            children: [
              Row(
                children: [
                  Text(
                    owner ? 'OWNER · LOCKED NAME' : 'LOCKED NAME',
                    style: label(),
                  ),
                  const Spacer(),
                  if (me != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: C.brassSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '🔥 ${me.streakDays}-day streak',
                        style: body(
                          12,
                          color: C.brass,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(me?.fakeName ?? '…', style: display(36)),
              const SizedBox(height: 4),
              Text(
                (repo.phone != null && repo.phone!.isNotEmpty)
                    ? formatPhone(repo.phone)
                    : (repo.email ?? ''),
                style: body(14, color: C.brass),
              ),
              if (me?.createdAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    joinedLabel(me!.createdAt!.toDate()),
                    style: body(12, color: C.muted),
                  ),
                ),
              if (me?.isMuted == true)
                Container(
                  margin: const EdgeInsets.only(top: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: C.danger.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: C.danger),
                  ),
                  child: Text(
                    'You are temporarily muted until ${clockTime(me!.mutedUntil!.toDate())}.',
                    style: body(13, color: C.danger),
                  ),
                ),
              if (owner) ...[
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OwnerDashboardScreen(),
                    ),
                  ),
                  child: const Text('Open Owner Command Center'),
                ),
              ],
              const SizedBox(height: 22),
              Text(
                'Appearance & Theme',
                style: body(14, color: C.muted, weight: FontWeight.w500),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in CampusPalettes.all)
                    GestureDetector(
                      onTap: () {
                        unawaited(HapticFeedback.selectionClick());
                        unawaited(te.setTheme(p.id));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: te.palette.id == p.id ? p.accent : p.line,
                            width: te.palette.id == p.id ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: p.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              p.name,
                              style: body(
                                13,
                                color: p.fg,
                                weight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(kRadius),
                  border: Border.all(color: C.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Font size',
                          style: body(14, weight: FontWeight.w500),
                        ),
                        const Spacer(),
                        Text(
                          '${(te.fontScale * 100).round()}%',
                          style: body(13, color: C.brass),
                        ),
                      ],
                    ),
                    Slider(
                      value: te.fontScale,
                      min: 0.85,
                      max: 1.25,
                      divisions: 8,
                      activeColor: C.brass,
                      onChanged: (v) => unawaited(te.setFontScale(v)),
                    ),
                    Text(
                      'Chat density',
                      style: body(14, weight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<ChatDensity>(
                      segments: const [
                        ButtonSegment(
                          value: ChatDensity.comfortable,
                          label: Text('Cozy'),
                        ),
                        ButtonSegment(
                          value: ChatDensity.compact,
                          label: Text('Compact'),
                        ),
                      ],
                      selected: {te.density},
                      onSelectionChanged: (s) =>
                          unawaited(te.setDensity(s.first)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Campus vibe',
                style: body(14, color: C.muted, weight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final vibe in AppConstants.campusVibes)
                    ChoiceChip(
                      selected: (me?.vibe ?? '') == vibe,
                      selectedColor: C.brassSoft,
                      backgroundColor: C.surface,
                      side: BorderSide(
                        color: (me?.vibe ?? '') == vibe ? C.brass : C.line,
                      ),
                      label: Text(
                        vibe.isEmpty ? 'None' : vibe,
                        style: body(
                          13,
                          color: (me?.vibe ?? '') == vibe ? C.brass : C.fg,
                        ),
                      ),
                      onSelected: (_) => _setVibe(vibe),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(kRadius),
                  border: Border.all(color: C.line),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Alerts',
                            style: body(16, weight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Stranger messages, confession replies & room alerts.',
                            style: body(13, color: C.muted),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: me?.alertsOn ?? true,
                      activeThumbColor: C.brassInk,
                      activeTrackColor: C.brass,
                      onChanged: (v) async {
                        final err = await guarded(() => repo.setAlerts(v));
                        if (mounted && err != null) {
                          setState(() => _error = err);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              Text(
                'Blocked',
                style: body(14, color: C.muted, weight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              if (blocked.isEmpty)
                Text(
                  'Nobody blocked. A block hides you from each other, and the old chat stays gone.',
                  style: body(14, color: C.muted, height: 1.4),
                )
              else
                for (final h in blocked)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.only(left: 16, right: 4),
                      decoration: BoxDecoration(
                        color: C.surface,
                        borderRadius: BorderRadius.circular(kRadius),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              h.fakeName.isEmpty ? 'Hidden name' : h.fakeName,
                              style: body(16),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _unblock(h),
                            child: const Text('Unblock'),
                          ),
                        ],
                      ),
                    ),
                  ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error, style: body(14, color: C.danger)),
                ),
              const SizedBox(height: 20),
              Material(
                color: Colors.transparent,
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.shield_outlined, color: C.brass),
                      title: Text(
                        'Privacy Lock, Decoy PIN & Smart Push',
                        style: body(15, color: C.fg),
                      ),
                      trailing: Icon(Icons.chevron_right, color: C.muted),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PrivacyAndPushSettingsScreen(
                            lockService: app.privacyLock,
                            pushService: app.smartPush,
                          ),
                        ),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading:
                          Icon(Icons.auto_awesome_outlined, color: C.brass),
                      title: Text(
                        'Campus Karma & Cosmetics Vault',
                        style: body(15, color: C.fg),
                      ),
                      trailing: Icon(Icons.chevron_right, color: C.muted),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const KarmaVaultScreen(),
                        ),
                      ),
                    ),
                    if (owner)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.tune_rounded, color: C.brass),
                        title: Text(
                          'Remote Config Kill-Switches',
                          style: body(15, color: C.fg),
                        ),
                        trailing: Icon(Icons.chevron_right, color: C.muted),
                        onTap: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => const OwnerKillSwitchInspectorSheet(),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              TextButton(onPressed: _logout, child: const Text('Log out')),
              if (!owner)
                TextButton(
                  onPressed: _deleteAccount,
                  child: Text(
                    'Delete my account',
                    style: body(14, color: C.danger),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
