import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pwrlens/main.dart';

void main() {
  testWidgets('opens on the landing page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    await tester.pumpWidget(const PwrlensApp());
    await tester.pumpAndSettle();
    expect(find.text('Try the demo customer'), findsOneWidget);
    expect(find.text('Meet the makers'), findsOneWidget);
  });
}
