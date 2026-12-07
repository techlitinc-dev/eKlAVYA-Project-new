import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:eklavya_app/app.dart';
import 'package:eklavya_app/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App launches and displays scaffold without errors', (tester) async {
    app.main();
    await tester.pumpAndSettle();
    expect(find.byType(EklavyaApp), findsOneWidget);
  });
}
