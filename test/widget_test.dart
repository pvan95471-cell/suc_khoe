import 'package:flutter_test/flutter_test.dart';
import 'package:smart_health/main.dart';

void main() {
  testWidgets('SmartHealthApp smoke test', (WidgetTester tester) async {
    // Kiểm tra widget gốc SmartHealthApp khởi chạy thành công
    await tester.pumpWidget(const SmartHealthApp());
    expect(find.byType(SmartHealthApp), findsOneWidget);
  });
}
