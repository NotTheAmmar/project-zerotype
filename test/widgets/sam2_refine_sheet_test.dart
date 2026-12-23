import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_zerotype/controllers/language_controller.dart';
import 'package:project_zerotype/models/sam2_refine_models.dart';
import 'package:project_zerotype/views/widgets/sam2_refine_sheet.dart';

void main() {
  testWidgets('Sam2RefineSheet sends normalized tap coords and shows fidelity', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final langCtrl = LanguageController(autoLoad: false);
    await langCtrl.setLanguagePreferences(
      mode: LanguageDisplayMode.single,
      primaryCode: 'en',
    );

    double? capturedX;
    double? capturedY;
    bool? capturedFg;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: langCtrl,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Sam2RefineSheet(
                imagePath: '',
                jobId: 'job_test_42',
                onRefineTap: (normX, normY, isForeground) async {
                  capturedX = normX;
                  capturedY = normY;
                  capturedFg = isForeground;
                  return const Sam2RefineResult(
                    jobId: 'job_test_42',
                    productId: 'prod_1',
                    status: 'COMPLETED',
                    sellerMessage: 'Edge refined successfully.',
                    maskIou: 0.98,
                    deltaE00: 1.5,
                    verified: true,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    // Switch to Remove BG mode before tapping.
    await tester.tap(find.text('Remove BG'));
    await tester.pump();

    // Tap the center of the image preview area.
    final previewFinder = find.byType(AspectRatio);
    await tester.tap(previewFinder);
    await tester.pumpAndSettle();

    expect(capturedX, isNotNull);
    expect(capturedY, isNotNull);
    expect(capturedX, inInclusiveRange(0.0, 1.0));
    expect(capturedY, inInclusiveRange(0.0, 1.0));
    expect(capturedFg, isFalse);
    expect(find.text('Edge refined successfully.'), findsOneWidget);
    expect(find.text('IoU: 98.0% • ΔE00: 1.50'), findsOneWidget);
  });
}
