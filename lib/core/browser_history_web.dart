import 'dart:async';
import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'browser_history_state.dart';

const String _fallbackMarker = 'gmcs-campus-nav';

final NavigatorObserver campusBrowserHistoryObserver = NavigatorObserver();

GlobalKey<NavigatorState>? _navigatorKey;
bool _attached = false;
bool _fallbackActive = false;
bool _handlingFallbackPop = false;

void attachCampusBrowserHistory(GlobalKey<NavigatorState> navigatorKey) {
  _navigatorKey = navigatorKey;
  if (_attached) return;
  _attached = true;
  unawaited(_installFallbackIfNeeded());
}

Future<void> _installFallbackIfNeeded() async {
  // Flutter Web already maps Back to popRoute for MaterialApp. Wait until the
  // engine has written its history markers before deciding a fallback is needed.
  for (var attempt = 0; attempt < 20; attempt++) {
    if (_flutterManagesHistory()) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  if (_flutterManagesHistory() || _fallbackActive) return;
  _fallbackActive = true;
  _pushFallbackEntry();
  web.window.onPopState.listen((_) {
    unawaited(_onFallbackPopState());
  });
}

bool _flutterManagesHistory() {
  return isFlutterHistoryState(web.window.history.state?.dartify());
}

void _pushFallbackEntry() {
  web.window.history.pushState(
    _fallbackMarker.toJS,
    '',
    web.window.location.href,
  );
}

Future<void> _onFallbackPopState() async {
  if (_handlingFallbackPop) return;
  if (_flutterManagesHistory()) return;

  final navigator = _navigatorKey?.currentState;
  if (navigator == null || !navigator.canPop()) return;

  _handlingFallbackPop = true;
  final popped = await navigator.maybePop();
  _handlingFallbackPop = false;
  if (popped || navigator.canPop()) {
    _pushFallbackEntry();
  }
}
