import 'package:flutter_test/flutter_test.dart';

import 'package:agrivision_ai/app.dart';
import 'package:agrivision_ai/core/constants/app_constants.dart';

void main() {
  testWidgets('AgriVisionApp renders foundation screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AgriVisionApp());

    expect(find.text(AppConstants.appName), findsAtLeastNWidgets(1));
    expect(find.text(AppConstants.milestoneLabel), findsOneWidget);
  });
}
