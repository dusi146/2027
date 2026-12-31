import 'package:flutter_test/flutter_test.dart';
import 'package:duvansi/main.dart';

void main() {
  testWidgets('DUVANSI intro renders and skips to onboarding', (tester) async {
    await tester.pumpWidget(const DuvansiApp());
    await tester.pump(const Duration(milliseconds: 500));

    // Tap to skip intro smoothly
    await tester.tapAt(const Offset(200, 300));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Tên hiển thị'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
  });
}
