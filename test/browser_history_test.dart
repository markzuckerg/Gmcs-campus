import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/core/browser_history.dart';
import 'package:gmcs_campus/core/browser_history_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('stub attach is a no-op on VM and native platforms', () {
    attachCampusBrowserHistory(GlobalKey<NavigatorState>());
    recordCampusHistoryStep();
    expect(campusBrowserHistoryObserver, isA<NavigatorObserver>());
  });

  test('recognizes Flutter Web engine history markers', () {
    expect(isFlutterHistoryState(<String, Object?>{'flutter': true}), isTrue);
    expect(
      isFlutterHistoryState(<String, Object?>{'origin': true, 'state': null}),
      isTrue,
    );
    expect(isFlutterHistoryState('gmcs-campus-nav'), isFalse);
    expect(isFlutterHistoryState(null), isFalse);
  });
}
