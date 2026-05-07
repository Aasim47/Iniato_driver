import 'package:flutter_test/flutter_test.dart';
import 'package:driver_app/main.dart';

void main() {
  testWidgets('App renders smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const IniatoDriverApp());
    expect(find.text('Iniato Driver'), findsAny);
  });
}
