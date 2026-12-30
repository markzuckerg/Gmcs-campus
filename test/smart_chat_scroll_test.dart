import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/widgets/smart_chat_engine.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('reversed chat list opens on the newest message', (tester) async {
    final scroll = SmartChatScrollController(reverse: true);
    addTearDown(scroll.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            controller: scroll.scrollController,
            reverse: true,
            itemCount: 40,
            itemBuilder: (context, i) => SizedBox(
              height: 48,
              child: Text(i == 0 ? 'newest' : 'msg $i'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    scroll.onMessagesUpdated(
      previousCount: 0,
      newCount: 40,
      latestIsMine: false,
    );
    await tester.pump();

    expect(find.text('newest'), findsOneWidget);
    expect(scroll.scrollController.offset, 0);
    expect(scroll.isAtBottom, isTrue);
  });
}
