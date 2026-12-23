import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:project_zerotype/controllers/language_controller.dart';
import 'package:project_zerotype/models/system2_models.dart';
import 'package:project_zerotype/views/widgets/sam2_refinement_sheet.dart';

void main() {
  testWidgets(
    'Sam2RefinementSheet sends Keep (+), Remove (-), Undo, Reset, and Save callbacks',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final calls = <Map<String, dynamic>>[];
      String? savedUrl;
      int refineCounter = 0;

      final langCtrl = LanguageController(autoLoad: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<LanguageController>.value(
          value: langCtrl,
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 860,
                child: Sam2RefinementSheet(
                  onRequestRefine:
                      ({required points, resetToAuto = false, assetId}) async {
                        refineCounter++;
                        calls.add({
                          'points': points
                              .map((p) => (p.normX, p.normY, p.isForeground))
                              .toList(),
                          'reset': resetToAuto,
                        });
                        return CutoutRefinementResult(
                          catalogId: 'cat_1',
                          assetId: 'asset_1',
                          studioImageUrl:
                              'https://example.com/refined_$refineCounter.webp',
                          methodUsed: resetToAuto
                              ? 'RESET_TO_BIREFNET_AUTO'
                              : 'SAM2_FP16',
                          latencyMs: 112.0,
                        );
                      },
                  onSaveCutout: (finalUrl) async {
                    savedUrl = finalUrl;
                    return true;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Tap canvas with default Keep (+) tool
      final canvasFinder = find.byKey(const Key('sam2_tap_canvas'));
      expect(canvasFinder, findsOneWidget);
      await tester.tapAt(tester.getCenter(canvasFinder));
      await tester.pumpAndSettle();

      expect(calls.length, equals(1));
      expect((calls[0]['points'] as List).length, equals(1));
      final firstPin =
          (calls[0]['points'] as List).first as (double, double, bool);
      expect(firstPin.$3, isTrue);
      expect(firstPin.$1, inInclusiveRange(0.45, 0.55));
      expect(firstPin.$2, inInclusiveRange(0.45, 0.55));

      // 2. Switch to Remove (-) tool and tap again
      final removeFinder = find.ancestor(
        of: find.textContaining('Remove (-)'),
        matching: find.byType(ChoiceChip),
      );
      await tester.ensureVisible(removeFinder);
      await tester.tap(removeFinder);
      await tester.pumpAndSettle();
      await tester.ensureVisible(canvasFinder);
      await tester.tapAt(
        tester.getTopLeft(canvasFinder) + const Offset(20, 20),
      );
      await tester.pumpAndSettle();

      expect(calls.length, equals(2));
      expect((calls[1]['points'] as List).length, equals(2));
      final secondPin =
          (calls[1]['points'] as List)[1] as (double, double, bool);
      expect(secondPin.$3, isFalse);

      // 3. Undo removes second pin and re-runs with 1 pin
      final undoFinder = find.textContaining('Undo');
      await tester.ensureVisible(undoFinder);
      await tester.tap(undoFinder);
      await tester.pumpAndSettle();
      expect(calls.length, equals(3));
      expect((calls[2]['points'] as List).length, equals(1));
      expect(calls[2]['reset'], isFalse);

      // 4. Reset clears all pins and sends reset_to_auto=true
      final resetFinder = find.textContaining('Reset');
      await tester.ensureVisible(resetFinder);
      await tester.tap(resetFinder);
      await tester.pumpAndSettle();
      expect(calls.length, equals(4));
      expect((calls[3]['points'] as List), isEmpty);
      expect(calls[3]['reset'], isTrue);

      // 5. Save sends final refined preview URL
      final saveFinder = find.textContaining('Save Cutout');
      await tester.ensureVisible(saveFinder);
      await tester.tap(saveFinder);
      await tester.pumpAndSettle();
      expect(savedUrl, equals('https://example.com/refined_4.webp'));
    },
  );
}
