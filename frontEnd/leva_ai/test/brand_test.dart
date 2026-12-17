import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leva_ai/mvp/ui.dart';

void main() {
  testWidgets('a identidade visual mostra o nome RotaCerta', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Brand())));
    expect(find.text('RotaCerta'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('RotaCerta')).style?.fontFamily,
      'Outfit',
    );
    expect(find.text('LevaAí'), findsNothing);
  });
}
