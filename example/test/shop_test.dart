import 'package:flutter_test/flutter_test.dart';
import 'package:manba_example/shop.dart';

void main() {
  testWidgets('the shop works even when Manba was never started', (
    tester,
  ) async {
    await tester.pumpWidget(const DemoShopApp());
    await tester.pumpAndSettle();
    expect(find.text('not known yet'), findsOneWidget);
    await tester.tap(find.text('Buy').first);
    await tester.pump();
    expect(find.text('Bought: Coffee'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
