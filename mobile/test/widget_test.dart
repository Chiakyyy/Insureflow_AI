import 'package:flutter_test/flutter_test.dart';
import 'package:insureflow_mobile/main.dart';

// Verifies that the configuration error screen renders clearly when keys are absent.
void main() {
  testWidgets('Renders configuration notice when supabase keys are missing',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ConfigErrorApp());

    expect(find.text('InsureFlow AI'), findsOneWidget);
    expect(
      find.textContaining('Configuration Supabase manquante'),
      findsOneWidget,
    );
  });
}
