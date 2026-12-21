import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:eklavya_app/app.dart';
import 'package:eklavya_app/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App launches and displays scaffold without errors', (tester) async {
    await app.main();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(EklavyaApp), findsOneWidget);
  });
}
