import 'package:corazon_clean/main.dart';
import 'package:corazon_clean/register_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('splash transitions to the sign-in screen', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('CORAZON APP'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('SIGN IN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registration remains usable on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: RegisterPage()),
    );

    expect(find.text('REGISTER'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
