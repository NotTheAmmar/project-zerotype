import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_zerotype/models/catalog_item.dart';
import 'package:project_zerotype/models/system2_models.dart';
import 'package:project_zerotype/views/widgets/system2_verification_card.dart';

void main() {
  testWidgets(
    'System2IntelligenceSection renders seals, duplicate warning, and submits selected MCQ option',
    (tester) async {
      Map<String, dynamic>? submittedAnswers;

      final item = CatalogItem(
        id: 'widget_test_001',
        createdAt: DateTime(2026, 12, 2),
        titleEn: 'Handloom Silk Saree',
        system2Status: 'completed',
        exportDomainCode: 'ONDC:RET12',
        certificationSeals: const ['Silk Mark', 'GI Tag'],
        craftTechniques: const ['zari_brocade'],
        needsSellerReview: const ['materials[0].material_name'],
        duplicateMatches: const [
          System2DuplicateMatch(
            productId: 'dup_01',
            similarity: 0.92,
            titleEn: 'Earlier Gold Border Silk Saree',
          ),
        ],
        verificationQuestions: const [
          System2Mcq(
            questionId: 'verify_primary_material',
            targetField: 'materials[0].material_name',
            purpose: 'verify_prediction',
            questionText: 'Confirm silk type:',
            options: [
              System2McqOption(
                optionId: 'opt_0',
                label: 'Mulberry Silk',
                value: 'Mulberry Silk',
                isModelPrediction: true,
              ),
              System2McqOption(
                optionId: 'opt_1',
                label: 'Tussar Silk',
                value: 'Tussar Silk',
              ),
            ],
            defaultOptionId: 'opt_0',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: System2IntelligenceSection(
                item: item,
                onSubmitMcqs: (answers) async {
                  submittedAnswers = answers;
                  return true;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Silk Mark'), findsOneWidget);
      expect(find.text('GI Tag'), findsOneWidget);
      expect(find.text('Zari Brocade'), findsOneWidget);
      expect(find.textContaining('Possible duplicate listing (92% match)'), findsOneWidget);
      expect(find.textContaining('Quick Catalog Verification (1 check)'), findsOneWidget);

      await tester.tap(find.text('Tussar Silk'));
      await tester.pump();

      await tester.tap(find.text('Confirm & Update Catalog'));
      await tester.pump();

      expect(submittedAnswers, isNotNull);
      expect(submittedAnswers!['verify_primary_material'], equals('Tussar Silk'));
    },
  );

  testWidgets(
    'System2IntelligenceSection hides edit MCQs when isReadOnly is true while preserving seals',
    (tester) async {
      final item = CatalogItem(
        id: 'widget_test_ro',
        createdAt: DateTime(2026, 12, 2),
        titleEn: 'Published Silk Saree',
        system2Status: 'completed',
        certificationSeals: const ['Silk Mark'],
        needsSellerReview: const ['materials[0].material_name'],
        verificationQuestions: const [
          System2Mcq(
            questionId: 'verify_primary_material',
            targetField: 'materials[0].material_name',
            purpose: 'verify_prediction',
            questionText: 'Confirm silk type:',
            options: [
              System2McqOption(optionId: 'opt_0', label: 'Mulberry Silk'),
              System2McqOption(optionId: 'opt_1', label: 'Tussar Silk'),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: System2IntelligenceSection(
              item: item,
              isReadOnly: true,
              onSubmitMcqs: (_) async => true,
            ),
          ),
        ),
      );

      expect(find.text('Silk Mark'), findsOneWidget);
      expect(find.text('Confirm & Update Catalog'), findsNothing);
    },
  );
}

