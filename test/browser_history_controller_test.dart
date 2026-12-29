import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/core/browser_history.dart';
import 'package:gmcs_campus/core/browser_history_controller.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('stub attach is a no-op on VM and native platforms', () {
    attachCampusBrowserHistory(GlobalKey<NavigatorState>());
    expect(campusBrowserHistoryObserver, isA<NavigatorObserver>());
  });

  group('BrowserHistoryController', () {
    late int pushes;
    late int backs;
    late BrowserHistoryController controller;

    setUp(() {
      pushes = 0;
      backs = 0;
      controller = BrowserHistoryController(
        pushHistoryEntry: () => pushes += 1,
        goBackInHistory: () => backs += 1,
      );
      controller.onRootPush();
    });

    test('pushing a route adds one browser history entry', () {
      controller.onPush();
      expect(controller.routeCount, 2);
      expect(controller.historyExtras, 1);
      expect(pushes, 1);
      expect(backs, 0);
    });

    test('in-app pop asks the browser to go back once', () {
      controller.onPush();
      controller.onPopOrRemove();
      expect(controller.routeCount, 1);
      expect(controller.historyExtras, 0);
      expect(backs, 1);
      expect(controller.consumeAppInitiatedPopState(), isTrue);
      expect(controller.consumeAppInitiatedPopState(), isFalse);
    });

    test('browser back pops Flutter without calling history.back again', () {
      controller.onPush();
      expect(controller.consumeAppInitiatedPopState(), isFalse);
      controller.handlingBrowserBack = true;
      controller.onPopOrRemove();
      controller.handlingBrowserBack = false;
      expect(controller.routeCount, 1);
      expect(controller.historyExtras, 0);
      expect(backs, 0);
    });

    test('blocked browser back restores the history entry', () {
      controller.onPush();
      controller.restoreHistoryAfterBlockedPop();
      expect(controller.historyExtras, 1);
      expect(pushes, 2);
    });

    test('pushAndRemoveUntil-style removes keep history in sync', () {
      controller.onPush();
      controller.onPush();
      expect(controller.historyExtras, 2);
      controller.onPush();
      controller.onPopOrRemove();
      controller.onPopOrRemove();
      expect(controller.routeCount, 2);
      expect(controller.historyExtras, 1);
      expect(backs, 2);
    });
  });
}
