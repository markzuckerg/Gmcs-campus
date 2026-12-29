import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/exceptions.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/repo.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';

/// Pro Owner Moderation & Analytics Command Center.
class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({super.key});

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  late final AppController c;
  late final Repo repo;
  final List<StreamSubscription<dynamic>> _subs = [];

  CampusStats _stats = const CampusStats();
  List<Report> _reports = const [];
  List<DirUser> _users = const [];
  List<AuditEntry> _logs = const [];
  int _tab = 0; // 0: Overview & Reports, 1: Users (Mute/Shadow/Ban), 2: Audit Log
  String _error = '';

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    repo = c.repo;
    _subs.add(
      repo.statsStream().listen(
        (s) {
          if (mounted) setState(() => _stats = s);
        },
        onError: (_) {},
      ),
    );
    _subs.add(
      repo.reportsStream().listen(
        (r) {
          if (mounted) setState(() => _reports = r);
        },
        onError: (Object e) {
          if (mounted) setState(() => _error = humanError(e));
        },
      ),
    );
    _subs.add(
      repo.usersStream().listen(
        (u) {
          if (mounted) setState(() => _users = u);
        },
        onError: (_) {},
      ),
    );
    _subs.add(
      repo.auditLogsStream().listen(
        (l) {
          if (mounted) setState(() => _logs = l);
        },
        onError: (_) {},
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

  Future<void> _run(Future<void> Function() fn, String successMsg) async {
    final err = await guarded(fn);
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
    } else {
      showSnack(context, successMsg);
    }
  }

  void _moderateUser(DirUser u) {
    unawaited(
      showCampusSheet(context, u.fakeName, [
        if (u.isMuted)
          SheetLine(
            'Unmute',
            () => _run(
              () => repo.clearMute(u.uid, fakeName: u.fakeName),
              'Unmuted ${u.fakeName}.',
            ),
          )
        else ...[
          SheetLine(
            'Mute 1 hour',
            () => _run(
              () => repo.muteUser(
                u.uid,
                const Duration(hours: 1),
                fakeName: u.fakeName,
              ),
              'Muted ${u.fakeName} for 1h.',
            ),
          ),
          SheetLine(
            'Mute 24 hours',
            () => _run(
              () => repo.muteUser(
                u.uid,
                const Duration(hours: 24),
                fakeName: u.fakeName,
              ),
              'Muted ${u.fakeName} for 24h.',
            ),
          ),
        ],
        SheetLine(
          u.shadowBanned ? 'Remove shadow-ban' : 'Shadow-ban (silent)',
          () => _run(
            () => repo.setShadowBan(
              u.uid,
              !u.shadowBanned,
              fakeName: u.fakeName,
            ),
            u.shadowBanned
                ? 'Removed shadow-ban on ${u.fakeName}.'
                : 'Shadow-banned ${u.fakeName}.',
          ),
        ),
        SheetLine(
          u.banned ? 'Unban' : 'Ban permanently',
          () => _run(
            () => u.banned
                ? repo.unban(u.uid, fakeName: u.fakeName)
                : repo.ban(u.uid, fakeName: u.fakeName),
            u.banned ? 'Unbanned ${u.fakeName}.' : 'Banned ${u.fakeName}.',
          ),
          danger: !u.banned,
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeNow = _users
        .where((u) => !u.banned && isRecentlyActive(u.lastSeen))
        .length;

    return CampusScaffold(
      title: 'Owner Command Center',
      subtitle: 'Analytics · Auto-Mod · Audit Log',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                _TabBtn('Overview', _tab == 0, () => setState(() => _tab = 0)),
                const SizedBox(width: 8),
                _TabBtn('Users', _tab == 1, () => setState(() => _tab = 1)),
                const SizedBox(width: 8),
                _TabBtn('Audit Log', _tab == 2, () => setState(() => _tab = 2)),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.8,
                        children: [
                          _StatTile('STUDENTS', '${_stats.totalUsers}', '$activeNow active'),
                          _StatTile('CHITCHATS', '${_stats.totalChitchats}', 'live room'),
                          _StatTile('CONFESSIONS', '${_stats.totalConfessions}', 'nameless'),
                          _StatTile('OPEN REPORTS', '${_reports.length}', 'triage'),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text('MODERATION QUEUE', style: label()),
                      const SizedBox(height: 10),
                      if (_reports.isEmpty)
                        Text('All clear. Zero pending reports.', style: body(14, color: C.muted))
                      else
                        for (final r in _reports)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: C.surface,
                              borderRadius: BorderRadius.circular(kRadius),
                              border: Border.all(color: C.line),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r.kind.toUpperCase()} · ${prettyTime(r.createdAt)}',
                                  style: label(),
                                ),
                                const SizedBox(height: 6),
                                Text(r.preview, style: body(14.5, height: 1.4)),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    TextButton(
                                      onPressed: () => _run(() async {
                                        if (r.kind == 'chitchat') {
                                          await repo.deleteChitchat(r.targetId);
                                        } else if (r.kind == 'confession') {
                                          await repo.deletePost(r.targetId);
                                        } else if (r.kind == 'reply') {
                                          await repo.deleteReply(r.postId, r.targetId);
                                        } else if (r.kind == 'dm') {
                                          await repo.deleteDm(r.postId, r.targetId);
                                        } else if (r.kind == 'poll') {
                                          await repo.deletePoll(r.targetId);
                                        }
                                        await repo.dismissReport(r.id);
                                      }, 'Content removed.',),
                                      child: Text(
                                        'Delete content',
                                        style: body(13.5, color: C.danger),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => _run(
                                        () => repo.dismissReport(r.id),
                                        'Report dismissed.',
                                      ),
                                      child: const Text('Dismiss'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                    ],
                  )
                : _tab == 1
                    ? ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _users.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final u = _users[i];
                          final flags = <String>[
                            if (u.banned) 'BANNED',
                            if (u.shadowBanned) 'SHADOW',
                            if (u.isMuted) 'MUTED',
                          ];
                          return Material(
                            color: C.surface,
                            borderRadius: BorderRadius.circular(kRadius),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(kRadius),
                              onTap: u.uid == repo.uid
                                  ? null
                                  : () => _moderateUser(u),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        u.fakeName,
                                        style: body(15.5, weight: FontWeight.w500),
                                      ),
                                    ),
                                    if (flags.isNotEmpty)
                                      Text(
                                        flags.join(' · '),
                                        style: body(
                                          11.5,
                                          color: C.danger,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      )
                    : (_logs.isEmpty
                        ? emptyNote('No moderation actions logged yet.')
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _logs.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final log = _logs[i];
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: C.surface,
                                  borderRadius: BorderRadius.circular(kRadius),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${log.action} · ${prettyTime(log.createdAt)}',
                                      style: label(),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${log.targetName.isNotEmpty ? '${log.targetName}: ' : ''}${log.detail}',
                                      style: body(14, color: C.muted),
                                    ),
                                  ],
                                ),
                              );
                            },
                          )),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error, style: body(13.5, color: C.danger)),
            ),
        ],
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  const _TabBtn(this.text, this.active, this.onTap);
  final String text;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? C.brass : C.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: body(
            13,
            color: active ? C.brassInk : C.muted,
            weight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.title, this.value, this.sub);
  final String title;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: C.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(title, style: label()),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: display(26)),
              const SizedBox(width: 6),
              Text(sub, style: body(11.5, color: C.muted)),
            ],
          ),
        ],
      ),
    );
  }
}
