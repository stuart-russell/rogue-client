import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rogue/theme.dart';
import 'package:rogue/ui/loading_overlay.dart';

void main() {
  testWidgets('blocking overlay absorbs pointer input', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: ElevatedButton(
                  onPressed: () => pressed = true,
                  child: const Text('Under'),
                ),
              ),
              const BlockingLoadingOverlay(),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Loading TV guide…'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(ElevatedButton)));
    await tester.pump();
    expect(pressed, isFalse);
  });

  testWidgets('blocking overlay consumes keyboard shortcuts', (tester) async {
    var escaped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                escaped = true,
          },
          child: const Scaffold(body: BlockingLoadingOverlay()),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(escaped, isFalse);
  });
}
