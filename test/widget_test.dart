import 'package:flutter_test/flutter_test.dart';
import 'package:test_flutter_project/main.dart';
import 'package:test_flutter_project/screens/airport_gate_screen.dart';

void main() {
  testWidgets(
    'host app renders developer, customer, and airport gate portals',
    (tester) async {
      await tester.pumpWidget(const HostApp(initialRoute: '/'));

      expect(find.text('ePass Identity Gateway'), findsOneWidget);
      expect(find.text('Developer Portal'), findsOneWidget);
      expect(find.text('Customer Portal'), findsOneWidget);
      expect(find.text('Airport Gate Portal'), findsOneWidget);
    },
  );

  test('parseGateToken accepts EPGATE:<48-hex> and rejects standard QRs', () {
    const token = '0123456789abcdef0123456789abcdef0123456789abcdef';
    expect(AirportGateScreen.parseGateToken('EPGATE:$token'), token);
    expect(AirportGateScreen.parseGateToken(token), isNull);
    expect(AirportGateScreen.parseGateToken('{"qrnumber1":1}'), isNull);
    expect(AirportGateScreen.parseGateToken('EPGATE:short'), isNull);
  });
}
