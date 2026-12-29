import 'dart:async';
import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'browser_history_controller.dart';

const String _historyMarker = 'gmcs-campus-nav';

final BrowserHistoryController _controller = BrowserHistoryController(
  pushHistoryEntry: _pushHistoryEntry,
  goBackInHistory: _goBackInHistory,
);

final NavigatorObserver campusBrowserHistoryObserver =
    _CampusBrowserHistoryObserver();

GlobalKey<NavigatorState>? _navigatorKey;
bool _attached = false;

void attachCampusBrowserHistory(GlobalKey<NavigatorState> navigatorKey) {
  _navigatorKey = navigatorKey;
  if (_attached) return;
  _attached = true;
  web.window.history
      .replaceState(_historyMarker.toJS, '', web.window.location.href);
  web.window.onPopState.listen((_) {
    unawaited(_onPopState());
  });
}

void _pushHistoryEntry() {
  web.window.history.pushState(
    _historyMarker.toJS,
    '',
    web.window.location.href,
  );
}

void _goBackInHistory() {
  web.window.history.back();
}

Future<void> _onPopState() async {
  if (_controller.consumeAppInitiatedPopState()) return;

  final navigator = _navigatorKey?.currentState;
  if (navigator == null || !navigator.canPop()) return;

  _controller.handlingBrowserBack = true;
  final popped = await navigator.maybePop();
  _controller.handlingBrowserBack = false;
  if (!popped) {
    _controller.restoreHistoryAfterBlockedPop();
  }
}

class _CampusBrowserHistoryObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) {
      _controller.onRootPush();
      return;
    }
    _controller.onPush();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _controller.onPopOrRemove();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _controller.onPopOrRemove();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    // Replacement keeps the same stack depth, so browser history stays put.
  }
}
