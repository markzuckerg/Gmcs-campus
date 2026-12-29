import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/notifications.dart';
import '../services/remote_config_telemetry_service.dart';
import '../services/v5_onboarding_and_deeplink.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';
import '../widgets/media_widgets.dart';
import '../widgets/v5_micro_interactions.dart';
import 'after_hours_screen.dart';
import 'ama_screens.dart';
import 'chai_table_screen.dart';
import 'chitchat_screen.dart';
import 'confession_screens.dart';
import 'owner_dashboard_screen.dart';
import 'profile_screen.dart';
import 'strangers_screens.dart';
import 'v5_hub_integration.dart';
import 'v6_hub_deck.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AppController c;
  final List<StreamSubscription<dynamic>> _subs = [];
  RoomPulse _chitchat = const RoomPulse(null, '');
  RoomPulse _confessions = const RoomPulse(null, '');
  List<Peer> _peers = const [];
  DailyPrompt? _prompt;
  int _activeCount = 0;

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    final repo = c.repo;
    _subs.add(
      repo.roomPulse('chitchats').listen(
        (v) {
          if (mounted) setState(() => _chitchat = v);
        },
        onError: (_) {},
      ),
    );
    _subs.add(
      repo.roomPulse('confessions').listen(
        (v) {
          if (mounted) setState(() => _confessions = v);
        },
        onError: (_) {},
      ),
    );
    _subs.add(
      repo.peersStream().listen(
        (v) {
          if (mounted) setState(() => _peers = v);
        },
        onError: (_) {},
      ),
    );
    _subs.add(
      repo.dailyPromptStream().listen(
        (p) {
          if (mounted) setState(() => _prompt = p);
        },
        onError: (_) {},
      ),
    );
    _subs.add(
      repo.usersStream().listen(
        (users) {
          final now = DateTime.now();
          final count = users
              .where((u) => !u.banned && isRecentlyActive(u.lastSeen, now: now))
              .length;
          if (mounted) setState(() => _activeCount = count);
        },
        onError: (_) {},
      ),
    );
    if (!c.askedPermission) {
      c.askedPermission = true;
      unawaited(CampusNotifications.requestPermission());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(V5WhatsNewSheet.showIfNeeded(context));
    });
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me;
    final id = me?.uid ?? '';
    final unreadDms = _peers.where((p) => p.unread && !p.blocked).length;
    final afterHoursEnabled =
        RemoteConfigTelemetryService.instance.flags.afterHoursEnabled;
    final afterHoursOpen = afterHoursEnabled && AfterHoursScreen.isOpenNow();

    return PlainPage(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: ListView(
        children: [
          OfflineBanner(isOffline: app.isOffline),
          if (app.isOffline) const SizedBox(height: 12),
          Row(
            children: [
              Dot(color: C.online, size: 8),
              const SizedBox(width: 8),
              Text(
                _activeCount <= 1
                    ? 'CAMPUS LIVE NOW'
                    : '$_activeCount STUDENTS ACTIVE NOW',
                style: label(color: C.online),
              ),
              const Spacer(),
              if (me != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: C.brassSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '🔥 ${me.streakDays}d streak',
                    style: body(11.5, color: C.brass, weight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text('GMCS CAMPUS', style: display(38)),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 18),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    me == null
                        ? 'Your campus. Not your real name.'
                        : 'Signed in as ${me.fakeName}',
                    style: body(15, color: C.muted),
                  ),
                ),
                if (me != null)
                  GestureDetector(
                    onTap: () => _open(const ProfileScreen()),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: C.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: C.line),
                      ),
                      child: Text(
                        me.vibe.isEmpty ? '+ Set vibe' : me.vibe,
                        style: body(
                          12,
                          color: me.vibe.isEmpty ? C.muted : C.brass,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_prompt != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: C.brassSoft,
                borderRadius: BorderRadius.circular(kRadius),
                border: Border.all(color: C.brass.withValues(alpha: 0.55)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TONIGHT ON CAMPUS', style: label()),
                  const SizedBox(height: 6),
                  Text(_prompt!.question, style: display(18)),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => _open(const ConfessionsScreen()),
                    child: Text(
                      'Drop a nameless answer →',
                      style: body(13.5, color: C.brass, weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          HomeRow(
            title: 'Anonymous chitchats',
            detail: 'Live room with polls, voice notes, view-once snaps & search.',
            dot: me != null &&
                showDot(_chitchat, me.lastOpenChitchat?.toDate(), id),
            badge: (me != null &&
                    showDot(_chitchat, me.lastOpenChitchat?.toDate(), id))
                ? 'LIVE'
                : null,
            onTap: () => _open(const ChitchatScreen()),
          ),
          HomeRow(
            title: '🌙 After Hours',
            detail: '10 PM – 4 AM ephemeral room. Wipes clean at sunrise.',
            dot: afterHoursOpen,
            badge: !afterHoursEnabled
                ? 'OFF'
                : (afterHoursOpen ? 'OPEN' : AfterHoursScreen.timeUntilOpen()),
            onTap: afterHoursEnabled
                ? () => _open(const AfterHoursScreen())
                : () {},
          ),
          HomeRow(
            title: 'Chat with your college stranger',
            detail: 'Random match, icebreakers, voice notes & optional E2E lock.',
            dot: unreadDms > 0,
            badge: unreadDms > 0 ? '$unreadDms unread' : null,
            onTap: () => _open(const StrangersScreen()),
          ),
          HomeRow(
            title: 'Confessions & Polls',
            detail: 'Nameless drops, mood tags, shareable Story cards & polls.',
            dot: me != null &&
                showDot(_confessions, me.lastOpenConfessions?.toDate(), id),
            badge: (me != null &&
                    showDot(_confessions, me.lastOpenConfessions?.toDate(), id))
                ? 'NEW'
                : null,
            onTap: () => _open(const ConfessionsScreen()),
          ),
          HomeRow(
            title: '🔥 Hot Seat AMAs',
            detail: 'Host a 24h anonymous Q&A or grill a senior anonymously.',
            dot: false,
            onTap: () => _open(const AmaFeedScreen()),
          ),
          const SizedBox(height: 16),
          ChaiTableMiniDock(
            voiceService: app.voiceRooms,
            onExpand: () {
              final rid = app.voiceRooms.activeRoomId;
              if (rid == null) return;
              _open(
                ChaiTableStageScreen(
                  voiceService: app.voiceRooms,
                  roomId: rid,
                  initialTitle: app.voiceRooms.activeRoomTitle ?? 'Chai Table',
                  myUid: id,
                ),
              );
            },
          ),
          V5HomeDeck(
            myUid: id,
            myFakeName: me?.fakeName ?? 'Student',
            voiceService: app.voiceRooms,
            lockService: app.privacyLock,
            pushService: app.smartPush,
          ),
          const SizedBox(height: 16),
          V6CampusSurvivalDeck(
            myUid: id,
            myFakeName: me?.fakeName ?? 'Student',
          ),
          const SizedBox(height: 6),
          if (app.isOwner)
            HomeRow(
              title: 'Owner Command Center',
              detail: 'Analytics, auto-mod reports, timed mutes, shadow-bans & audit log.',
              dot: false,
              badge: 'ADMIN',
              onTap: () => _open(const OwnerDashboardScreen()),
            ),
          HomeRow(
            title: 'Profile & Themes',
            detail: '5 color themes, font size, density, streak, vibe & alerts.',
            dot: false,
            outlined: true,
            onTap: () => _open(const ProfileScreen()),
          ),
        ],
      ),
    );
  }
}
