import 'package:flutter_test/flutter_test.dart';
import 'package:duvansi/main.dart';

void main() {
  testWidgets('DUVANSI signature intro flies straight into Home', (tester) async {
    await tester.pumpWidget(const DuvansiApp());
    await tester.pump(const Duration(milliseconds: 600));

    // Tap to skip signature intro straight to Home (no login/onboarding screen)
    await tester.tapAt(const Offset(200, 300));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Hôm nay'), findsWidgets);
    expect(find.text('Gần đây'), findsOneWidget);
  });
}
