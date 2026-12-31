import 'dart:async';
import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../widgets/campus_widgets.dart';

const String _campusMarker = 'gmcs-campus-nav';

final NavigatorObserver campusBrowserHistoryObserver =
    _CampusBrowserHistoryObserver();

final _CampusBackBindingObserver _bindingObserver =
    _CampusBackBindingObserver();

GlobalKey<NavigatorState>? _navigatorKey;
bool _attached = false;
bool _handlingBrowserBack = false;
bool _historyPushedByApp = false;
int _historySerial = 0;
int _routeExtras = 0;
DateTime? _exitArmedAt;
bool _gestureArmed = false;
int _ignoredAppPops = 0;
bool Function()? _rootBackHandler;

void attachCampusBrowserHistory(GlobalKey<NavigatorState> navigatorKey) {
  _navigatorKey = navigatorKey;
  if (_attached) return;
  _attached = true;
  WidgetsBinding.instance.addObserver(_bindingObserver);
  web.window.onPopState.listen((_) {
    unawaited(_onPopState());
  });
  // Arm a gesture-backed entry as soon as the user taps. Android Chrome can
  // ignore history entries that were pushed without a user gesture.
  web.window.addEventListener(
    'pointerdown',
    ((web.Event _) => _armGestureHistory()).toJS,
  );
}

/// Records a user-visible in-app step so phone Back can return to it.
void recordCampusHistoryStep() {
  _armGestureHistory();
}

/// Pushes one history entry for a startup screen change.
void pushCampusHistoryStep() {
  final alreadyArmed = _gestureArmed;
  _armGestureHistory();
  if (alreadyArmed) _pushCampusEntry();
}

/// Drops the startup history entries after the session flow is finished.
void dropCampusHistoryStep([int steps = 1]) {
  if (steps <= 0) return;
  _ignoredAppPops += steps;
  _historyPushedByApp = true;
  web.window.history.go(-steps);
}

/// Lets a root screen consume phone Back before the exit prompt.
void setCampusRootBackHandler(bool Function()? handler) {
  _rootBackHandler = handler;
}

void _armGestureHistory() {
  if (_gestureArmed) return;
  _gestureArmed = true;
  _pushCampusEntry();
}

void _pushCampusEntry() {
  _historySerial += 1;
  web.window.history.pushState(
    <String, Object?>{
      'flutter': true,
      _campusMarker: _historySerial,
    }.jsify(),
    '',
    web.window.location.href,
  );
}

Future<void> _onPopState() async {
  if (_ignoredAppPops > 0) {
    _ignoredAppPops -= 1;
    if (_ignoredAppPops == 0) _historyPushedByApp = false;
    return;
  }
  if (_historyPushedByApp) {
    _historyPushedByApp = false;
    return;
  }
  await _handleBrowserBack();
}

Future<void> _handleBrowserBack() async {
  if (_handlingBrowserBack) return;
  _handlingBrowserBack = true;
  try {
    final navigator = _navigatorKey?.currentState;
    if (navigator != null && navigator.canPop()) {
      await navigator.maybePop();
      if (_routeExtras > 0) _routeExtras -= 1;
      return;
    }
    if (_rootBackHandler != null && _rootBackHandler!()) return;
    await _handleRootBack();
  } finally {
    _handlingBrowserBack = false;
  }
}

Future<void> _handleRootBack() async {
  final now = DateTime.now();
  final armed = _exitArmedAt;
  if (armed != null && now.difference(armed) <= const Duration(seconds: 2)) {
    _exitArmedAt = null;
    web.window.history.back();
    return;
  }
  _exitArmedAt = now;
  _pushCampusEntry();
  final context = _navigatorKey?.currentContext;
  if (context != null && context.mounted) {
    showSnack(context, 'Press back again to exit');
  }
}

class _CampusBrowserHistoryObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) return;
    _routeExtras += 1;
    _pushCampusEntry();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_handlingBrowserBack) return;
    if (_routeExtras > 0) _routeExtras -= 1;
    _historyPushedByApp = true;
    web.window.history.back();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_handlingBrowserBack) return;
    if (_routeExtras > 0) _routeExtras -= 1;
    _historyPushedByApp = true;
    web.window.history.back();
  }
}

class _CampusBackBindingObserver with WidgetsBindingObserver {
  @override
  Future<bool> didPopRoute() async {
    await _handleBrowserBack();
    return true;
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    // Swallow Flutter engine pushRoute events caused by extra flutter-tagged
    // history entries so Back does not push a second Home route.
    return true;
  }
}
