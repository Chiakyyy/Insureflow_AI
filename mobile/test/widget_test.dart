import 'package:flutter_test/flutter_test.dart';
import 'package:insureflow_mobile/main.dart';

// Verifies that the home screen renders the title, banner, and smoke-test actions.
void main() {
  testWidgets('Renders InsureFlow AI home screen and smoke-test actions',
      (WidgetTester tester) async {
    await tester.pumpWidget(const InsureFlowApp());

    expect(find.text('InsureFlow AI'), findsOneWidget);
    expect(
      find.text(
        'Application de démonstration — données fictives uniquement, sans valeur contractuelle',
      ),
      findsOneWidget,
    );
    expect(find.text('Tester la caméra'), findsNWidgets(2));
    expect(find.text('Tester la position GPS'), findsNWidgets(2));
  });
}
