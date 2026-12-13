// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin_care/views/pages/onboarding_page.dart';

void main() {
  testWidgets('onboarding shows the disclaimer gate', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingPage(onAccepted: () async {}),
      ),
    );

    expect(find.text('Welcome to DermaScan'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Continue'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Continue'), findsOneWidget);
  });
}
