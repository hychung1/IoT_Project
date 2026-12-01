import 'package:flutter_test/flutter_test.dart';
import 'package:smarthome_app/main.dart';

void main() {
  testWidgets('app builds', (tester) async {
    await tester.pumpWidget(const SmartHomeApp());
    expect(find.text('Pair ESP32 Device'), findsOneWidget);
  });
}
