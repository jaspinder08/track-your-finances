import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/core/design/motion.dart';

void main() {
  testWidgets('money shows its value at once, never counting up from zero', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AnimatedMoney(520000))),
    );
    expect(find.text('₹5,200'), findsOneWidget);
  });

  testWidgets('reduce motion skips the entrance animation', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(body: FadeSlideIn(child: Text('Hello'))),
        ),
      ),
    );
    expect(find.byType(Opacity), findsNothing);
    expect(find.text('Hello'), findsOneWidget);
  });
}
