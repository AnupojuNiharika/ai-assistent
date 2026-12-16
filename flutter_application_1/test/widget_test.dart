import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart';

void main() {
  testWidgets('dashboard offers navigation to the assistant pages', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AIAssistant());

    expect(find.text('Good ideas start here.'), findsOneWidget);
    expect(find.text('Start a conversation'), findsOneWidget);

    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    expect(find.text('Pick up where you left off.'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Assistant server'), findsOneWidget);
    expect(find.byKey(const ValueKey('server-endpoint-input')), findsOneWidget);
  });

  testWidgets('chat page provides a message composer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AIAssistant());

    await tester.tap(find.text('Chat').last);
    await tester.pumpAndSettle();

    expect(find.text('What’s on your mind?'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-message-input')), findsOneWidget);
  });
}
