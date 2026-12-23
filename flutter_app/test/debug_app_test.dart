// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bracu_transport/auth/debug_app.dart';
import 'package:bracu_transport/auth/session_controller.dart';

void main() {
  testWidgets(
    'runnable host shows server configuration and local debug password, without a role selector',
    (tester) async {
      await tester.pumpWidget(const DebugBookingApp());
      expect(find.text('Server URL'), findsOneWidget);
      expect(find.text('BRACU email'), findsOneWidget);
      expect(find.text('Local demo password'), findsOneWidget);
      expect(find.text('Authority'), findsNothing);
      expect(find.byType(DropdownButton<String>), findsNothing);
    },
  );
  testWidgets(
    'host can choose existing verified-email flow without demo password',
    (tester) async {
      await tester.pumpWidget(const DebugBookingApp());
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(find.text('Local demo password'), findsNothing);
      expect(find.text('Send sign-in email'), findsOneWidget);
    },
  );
  testWidgets(
    'invalid server input shows inline error and never authenticates',
    (tester) async {
      final controller = SessionController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(DebugBookingApp(controller: controller));
      await tester.enterText(
        find.widgetWithText(TextField, 'Server URL'),
        'http://public.example',
      );
      tester.testTextInput.hide();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Login'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.textContaining('HTTP is allowed only'), findsOneWidget);
      expect(controller.user, isNull);
    },
  );
}
