import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_zerotype/controllers/catalog_controller.dart';
import 'package:project_zerotype/models/catalog_item.dart';
import 'package:project_zerotype/models/pricing_corridor.dart';
import 'package:project_zerotype/models/sam2_refine_models.dart';
import 'package:project_zerotype/models/seller_profile.dart';
import 'package:project_zerotype/models/system2_models.dart';
import 'package:project_zerotype/services/api_service.dart';
import 'package:project_zerotype/services/audio_service.dart';
import 'package:project_zerotype/services/bhashini_service.dart';
import 'package:project_zerotype/services/storage_service.dart';

class FakeApiService implements ApiService {
  @override
  Future<Sam2RefineResult?> refineCutoutWithSam2({
    required String jobId,
    required double normX,
    required double normY,
    bool isForeground = true,
  }) async => null;

  @override
  Future<bool> upsertSellerProfile(SellerProfile profile) async => true;

  bool kaggleHealthy = false;
  bool enableSystem2 = false;
  PricingCorridor? lastPublishedPricing;
  int draftSyncCalls = 0;
  int updateSyncCalls = 0;
  int kaggleProcessCalls = 0;

  @override
  Future<CatalogProcessResult> processCatalog({
    required String imagePath,
    required String audioPath,
    List<String>? audioPaths,
    List<String>? galleryImagePaths,
    String? manualDimensions,
    String? catalogId,
    String voiceLanguage = 'hi',
    String primaryLanguage = 'en',
    String? secondaryLanguage = 'hi',
    String? precomputedRawUrl,
    String? precomputedStudioUrl,
    System2StatusResult? precomputedSystem2,
    StageCallback? onStageComplete,
  }) async {
    return CatalogProcessResult(
      titleEn: 'Handmade Silk Shawl',
      titleHi: 'हस्तनिर्मित सिल्क शॉल',
      descriptionEn: 'Pure Chanderi silk with zari work',
      descriptionHi: 'शुद्ध चंदेरी रेशम ज़री कार्य सहित',
      pricing: PricingCorridor.compute(rawMaterialCost: 500, laborDays: 3),
      rawImagePath: 'https://example.com/raw-craft-images/${catalogId}_raw.jpg',
      rawGalleryImages: [
        for (int i = 0; i < (galleryImagePaths?.length ?? 0); i++)
          'https://example.com/raw-craft-images/${catalogId}_raw_gallery_$i.jpg',
      ],
      studioImagePath: kaggleHealthy
          ? 'https://example.com/processed-craft-images/${catalogId}_studio.jpg'
          : null,
      galleryImages: kaggleHealthy
          ? [
              for (int i = 0; i < (galleryImagePaths?.length ?? 0); i++)
                'https://example.com/processed-craft-images/${catalogId}_gallery_$i.jpg',
            ]
          : const [],
      catalogId: catalogId,
      system2Result: enableSystem2
          ? System2StatusResult(
              productId: catalogId ?? 's2_prod_001',
              status: 'completed',
              exportDomainCode: 'ONDC:RET12',
              needsSellerReview: const ['materials[0].material_name'],
              verificationQuestions: const [
                System2Mcq(
                  questionId: 'verify_primary_material',
                  targetField: 'materials[0].material_name',
                  purpose: 'verify_prediction',
                  questionText: 'Confirm primary material:',
                  options: [
                    System2McqOption(
                      optionId: 'opt_0',
                      label: 'Chanderi Silk',
                      value: 'Chanderi Silk',
                      isModelPrediction: true,
                    ),
                    System2McqOption(
                      optionId: 'opt_1',
                      label: 'Art Silk',
                      value: 'Art Silk',
                    ),
                  ],
                  defaultOptionId: 'opt_0',
                ),
              ],
              result: const {
                'product_identity': {
                  'apparent_product': 'Silk Shawl',
                  'catalog_title_en': 'Handwoven Chanderi Silk Shawl',
                  'description_en':
                      'Pure handwoven Chanderi silk shawl with zari border.',
                },
                'ondc_taxonomy': {
                  'domain_code': 'ONDC:RET12',
                  'category': 'Sarees & Ethnic Shawls',
                  'subcategory': 'Silk Shawl',
                  'generic_name': 'Silk Shawl',
                },
                'materials': [
                  {
                    'material_name': 'Chanderi Silk',
                    'material_family': 'Textile',
                    'confidence': 0.72,
                  },
                ],
                'pattern_and_craft': {
                  'craft_techniques': ['zari_brocade'],
                },
                'text_and_seals': {
                  'certification_seals': ['Silk Mark', 'Handloom Mark'],
                },
              },
            )
          : null,
    );
  }

  @override
  Future<String> transcribeAudio(
    String audioPath, {
    String sourceLanguage = 'hi',
  }) async {
    return 'कीमत ₹650 कर दो';
  }

  @override
  Future<CatalogItem> updateCatalogWithInstruction({
    required CatalogItem currentItem,
    required String instruction,
    List<String> targetLanguages = const [],
  }) async {
    return currentItem.copyWith(
      titleEn: 'Updated Brass Craft',
      titleHi: 'अपडेटेड पीतल शिल्प',
      localizedTitles: const {
        'en': 'Updated Brass Craft',
        'hi': 'अपडेटेड पीतल शिल्प',
      },
      pricing: PricingCorridor.compute(
        rawMaterialCost: currentItem.pricing?.rawMaterialCost ?? 100,
        laborDays: currentItem.pricing?.laborDays ?? 1,
        sellerProposedPrice: 650,
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> publishToOndc({
    required CatalogItem item,
    required PricingCorridor pricing,
    required int availableQuantity,
  }) async {
    lastPublishedPricing = pricing;
    return {'status': 'PUBLISHED', 'catalog_id': item.id};
  }

  @override
  Future<Map<String, dynamic>> saveDraftToBackend(CatalogItem item) async {
    draftSyncCalls++;
    return {'status': 'DRAFT', 'catalog_id': item.id};
  }

  @override
  Future<Map<String, dynamic>> updateListingOnBackend(CatalogItem item) async {
    updateSyncCalls++;
    return {'status': 'PUBLISHED', 'catalog_id': item.id};
  }

  @override
  Future<bool> unlistFromOndc(String catalogId) async => true;

  @override
  Future<bool> deleteFromOndc(String catalogId) async => true;

  @override
  Future<List<CatalogItem>> fetchPublishedListings() async => [];

  @override
  Future<String?> uploadImage(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
  }) async => 'https://example.com/mock.jpg';

  @override
  Future<ImageUploadResult?> uploadImageWithDetails(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
    String? baseUrl,
  }) async => ImageUploadResult(
    url: 'https://example.com/mock.jpg',
    rawImageUrl: 'https://example.com/mock_raw.jpg',
    studioImageUrl: 'https://example.com/mock_studio.jpg',
    thumbnailUrl: 'https://example.com/mock_thumb.jpg',
    catalogId: catalogId,
  );

  @override
  Future<bool> isKaggleHealthy() async => kaggleHealthy;

  @override
  Future<String?> processImageWithKaggle(
    String sourcePathOrUrl, {
    String? catalogId,
    String imageType = 'studio',
  }) async {
    kaggleProcessCalls++;
    return 'https://example.com/processed-craft-images/${catalogId}_$imageType.jpg';
  }

  @override
  Future<bool> triggerSystem2Analysis({
    required String productId,
    bool force = false,
    bool translateHomeDecorForGateway = false,
  }) async => true;

  @override
  Future<System2StatusResult?> getSystem2Status(String productId) async =>
      System2StatusResult(
        productId: productId,
        status: 'completed',
        exportDomainCode: 'ONDC:RET12',
      );

  @override
  Future<System2StatusResult?> submitSystem2McqAnswers({
    required String productId,
    required Map<String, dynamic> answers,
  }) async => System2StatusResult(
        productId: productId,
        status: 'completed',
        exportDomainCode: 'ONDC:RET12',
        needsSellerReview: const [],
        catalogSpecs: Map<String, dynamic>.from(answers),
        result: {
          'materials': [
            {
              'material_name':
                  answers['verify_primary_material']?.toString() ?? 'Chanderi Silk',
            },
          ],
          if (answers.containsKey('verify_certification_seals'))
            'text_and_seals': {
              'certification_seals':
                  (answers['verify_certification_seals'] is List
                          ? (answers['verify_certification_seals'] as List)
                          : [answers['verify_certification_seals']])
                      .where(
                        (e) =>
                            e != null &&
                            !e.toString().toLowerCase().contains('no certification'),
                      )
                      .toList(),
            },
        },
      );

  @override
  Future<CutoutRefinementResult?> refineCutout({
    required String productId,
    String? sourceRawImagePathOrUrl,
    List<Sam2TapPin> points = const [],
    bool resetToAuto = false,
    String? assetId,
  }) async {
    final v = points.length + (resetToAuto ? 0 : 1);
    return CutoutRefinementResult(
      catalogId: productId,
      assetId: assetId ?? 'asset_fake',
      studioImageUrl:
          'https://example.com/processed-craft-images/${productId}_refined_$v.webp',
      rawImageUrl: sourceRawImagePathOrUrl ?? '',
      methodUsed: resetToAuto ? 'RESET_TO_BIREFNET_AUTO' : 'SAM2_FP16',
      latencyMs: 95.0,
    );
  }

  @override
  Future<String?> persistStudioPreviewUrl(
    String previewUrl, {
    required String catalogId,
    String imageType = 'studio',
  }) async =>
      'https://example.com/processed-craft-images/${catalogId}_${imageType}_saved.webp';

  @override
  Future<CatalogItem> synthesizeRichDescription({
    required CatalogItem item,
    System2StatusResult? system2,
    List<String> targetLanguages = const [],
  }) async {
    final enrichedEn =
        '${item.descriptionEn ?? ''} ${(system2?.materialNames ?? const []).join(", ")}'.trim();
    return item.copyWith(
      descriptionEn: enrichedEn.isNotEmpty ? enrichedEn : item.descriptionEn,
      localizedDescriptions: {
        ...item.localizedDescriptions,
        if (enrichedEn.isNotEmpty) 'en': enrichedEn,
      },
    );
  }
}

class FakeBhashiniService extends BhashiniService {
  @override
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    return '[$targetLanguage] $text';
  }
}

class FakeAudioService extends AudioService {
  Completer<void>? pendingSpeakCompleter;
  bool stopAllCalled = false;

  @override
  Future<void> playFile(String path) async {
    if (pendingSpeakCompleter != null) {
      await pendingSpeakCompleter!.future;
    }
  }

  @override
  Future<void> speakText(
    String text, {
    String locale = 'hi-IN',
  }) async {
    if (pendingSpeakCompleter != null) {
      await pendingSpeakCompleter!.future;
    }
  }

  @override
  Future<void> stopAllAudio() async {
    stopAllCalled = true;
    if (pendingSpeakCompleter != null && !pendingSpeakCompleter!.isCompleted) {
      pendingSpeakCompleter!.complete();
    }
  }

  @override
  Future<void> stopTts() async {}

  @override
  Future<void> dispose() async {}
}

class FakeStorageService extends StorageService {
  final List<CatalogItem> _saved = [];

  @override
  Future<List<CatalogItem>> loadCatalogs() async => _saved;

  @override
  Future<void> saveCatalog(CatalogItem item) async {
    _saved.add(item);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CatalogController Tests', () {
    late FakeApiService apiService;
    late FakeAudioService audioService;
    late FakeStorageService storageService;
    late FakeBhashiniService bhashiniService;
    late CatalogController controller;

    setUp(() {
      apiService = FakeApiService();
      audioService = FakeAudioService();
      storageService = FakeStorageService();
      bhashiniService = FakeBhashiniService();
      controller = CatalogController(
        apiService: apiService,
        audioService: audioService,
        storageService: storageService,
        bhashiniService: bhashiniService,
      );
    });

    tearDown(() {
      controller.dispose();
    });

    test('Initial stage is notStarted and currentItem is null', () {
      expect(controller.stage, equals(ProcessingStage.notStarted));
      expect(controller.currentItem, isNull);
    });

    test('createFallbackDraft constructs valid draft preserving artisan photo and defaults', () async {
      await controller.createFallbackDraft(
        imagePath: '/tmp/artisan_craft.jpg',
        audioPath: '/tmp/artisan_voice.wav',
        category: 'Pottery',
      );

      expect(controller.stage, equals(ProcessingStage.done));
      expect(controller.currentItem, isNotNull);
      expect(
        controller.currentItem!.rawImagePath,
        equals('/tmp/artisan_craft.jpg'),
      );
      expect(controller.currentItem!.studioImagePath, isNull);
      expect(controller.currentItem!.titleHi, contains('हस्तनिर्मित'));
      expect(
        controller.currentItem!.craftAttributes?.category,
        equals('Pottery'),
      );
      expect(controller.currentItem!.pricing?.fairPrice, greaterThan(0));
    });

    test(
      'processCatalog pipeline executes stages and stores current item',
      () async {
        await controller.processCatalog(
          imagePath: '/tmp/image.jpg',
          audioPath: '/tmp/audio.wav',
        );

        expect(controller.stage, equals(ProcessingStage.done));
        expect(controller.currentItem, isNotNull);
        expect(controller.currentItem!.titleEn, equals('Handmade Silk Shawl'));
      },
    );

    test('updateCurrentItem updates item and persists', () async {
      await controller.createFallbackDraft(imagePath: '/tmp/craft.jpg');
      final updated = controller.currentItem!.copyWith(
        titleHi: 'संशोधित मिट्टी का दीया',
      );

      await controller.updateCurrentItem(updated);
      expect(controller.currentItem!.titleHi, equals('संशोधित मिट्टी का दीया'));
    });

    test('applyVoiceUpdate invokes AI update and sets new corridor', () async {
      await controller.createFallbackDraft(imagePath: '/tmp/craft.jpg');
      await controller.applyVoiceUpdate('कीमत ₹650 कर दो');

      expect(controller.currentItem!.pricing?.sellerProposedPrice, equals(650));
      expect(controller.currentItem!.pricing?.fairPrice, equals(650));
    });

    test(
      'publishToOndc persists both raw and studio photos to storage',
      () async {
        await controller.createFallbackDraft(
          imagePath: '/tmp/original_craft.jpg',
        );
        expect(
          controller.currentItem!.rawImagePath,
          equals('/tmp/original_craft.jpg'),
        );

        await controller.publishToOndc();
        expect(controller.publishSuccess, isTrue);
        expect(controller.currentItem!.status, equals(CatalogStatus.published));

        final savedCatalogs = await storageService.loadCatalogs();
        expect(savedCatalogs.isNotEmpty, isTrue);
        final lastSaved = savedCatalogs.last;
        expect(lastSaved.rawImagePath, isNotNull);
        expect(lastSaved.studioImagePath, isNull);
      },
    );

    test(
      'speakReadback stays isSpeaking=true while playing and stops on stopReadback',
      () async {
        await controller.createFallbackDraft(imagePath: '/tmp/craft.jpg');
        audioService.pendingSpeakCompleter = Completer<void>();

        final speakFuture = controller.speakReadback();
        await Future<void>.delayed(Duration.zero);

        expect(controller.isSpeaking, isTrue);

        await controller.stopReadback();
        await speakFuture;

        expect(audioService.stopAllCalled, isTrue);
        expect(controller.isSpeaking, isFalse);
      },
    );

    test(
      'updating price persists to savedCatalogs, storage, and publishToOndc',
      () async {
        await controller.createFallbackDraft(imagePath: '/tmp/craft.jpg');
        final item = controller.currentItem!;
        final updatedPricing = item.pricing!.copyWith(
          fairPrice: 999,
          sellerProposedPrice: 999,
        );
        await controller.updateCurrentItem(item.copyWith(pricing: updatedPricing));

        expect(controller.currentItem!.pricing!.fairPrice, equals(999));
        expect(
          controller.savedCatalogs.firstWhere((c) => c.id == item.id).pricing!.fairPrice,
          equals(999),
        );
        final saved = await storageService.loadCatalogs();
        expect(saved.last.pricing!.fairPrice, equals(999));

        await controller.publishToOndc();
        expect(apiService.lastPublishedPricing?.fairPrice, equals(999));
      },
    );

    test(
      'syncs draft and published updates to backend and keeps raw/studio separated',
      () async {
        await controller.createFallbackDraft(imagePath: '/tmp/raw_craft.jpg');
        expect(apiService.draftSyncCalls, greaterThanOrEqualTo(1));

        await controller.publishToOndc();
        final beforeUpdate = apiService.updateSyncCalls;
        await controller.updateCurrentItem(
          controller.currentItem!.copyWith(titleEn: 'Updated Brass Lamp'),
        );
        expect(apiService.updateSyncCalls, equals(beforeUpdate + 1));

        final restored = CatalogItem.fromBppListing({
          'catalog_id': 'c_1',
          'title_en': 'Lamp',
          'description_en': 'Desc',
          'floor_price': 100,
          'fair_price': 200,
          'premium_price': 250,
          'raw_image_url': 'https://example.com/raw-craft-images/c_1_raw.jpg',
          'studio_image_url': '',
          'status': 'DRAFT',
        });
        expect(restored.status, equals(CatalogStatus.draft));
        expect(restored.rawImagePath, contains('raw-craft-images'));
        expect(restored.studioImagePath, isNull);
      },
    );

    test(
      'processes missing studio image in background when Kaggle comes online',
      () async {
        // 1. Kaggle offline when draft is created
        apiService.kaggleHealthy = false;
        await controller.createFallbackDraft(imagePath: '/tmp/raw_pottery.jpg');
        final offlineItem = controller.currentItem!;
        expect(offlineItem.studioImagePath, isNull);

        // Save to simulate a draft with null studioImagePath & raw Supabase URL
        final withoutStudio = CatalogItem(
          id: offlineItem.id,
          createdAt: offlineItem.createdAt,
          rawImagePath: 'https://example.com/raw-craft-images/p1_raw.jpg',
          studioImagePath: null,
          titleEn: 'Clay Vase',
          pricing: offlineItem.pricing,
        );
        await controller.updateCurrentItem(withoutStudio);

        final updatesBefore = apiService.updateSyncCalls;

        // 2. Kaggle comes back online later -> background sync processes raw photo
        apiService.kaggleHealthy = true;
        final syncedCount = await controller.syncPendingWithBackendAndKaggle();

        expect(syncedCount, equals(1));
        expect(apiService.kaggleProcessCalls, greaterThanOrEqualTo(1));
        expect(
          controller.currentItem?.studioImagePath,
          contains('processed-craft-images'),
        );
        expect(apiService.updateSyncCalls, greaterThanOrEqualTo(updatesBefore));
      },
    );

    test(
      'buildUpdatedLocalizedMaps keeps localizedTitles & localizedDescriptions in sync on edit (Issue #40)',
      () async {
        final original = CatalogItem(
          id: 'craft_issue40',
          createdAt: DateTime.now(),
          titleEn: 'Old Clay Pot',
          titleHi: 'पुराना मिट्टी का घड़ा',
          descriptionEn: 'Old clay description',
          descriptionHi: 'पुराना विवरण',
          localizedTitles: const {
            'en': 'Old Clay Pot',
            'hi': 'पुराना मिट्टी का घड़ा',
            'ta': 'பழைய மண் பானை',
          },
          localizedDescriptions: const {
            'en': 'Old clay description',
            'hi': 'पुराना विवरण',
            'ta': 'பழைய விளக்கம்',
          },
        );

        final updatedMaps = await LiveApiService.buildUpdatedLocalizedMaps(
          oldItem: original,
          newTitleEn: 'Painted Terracotta Vase',
          newTitleHi: 'रंगीन टेराकोटा फूलदान',
          newDescEn: 'Hand-painted vase with natural pigments',
          newDescHi: 'प्राकृतिक रंगों से हाथ से चित्रित फूलदान',
          targetLanguages: const ['ta', 'mr'],
          titleOverrides: const {'mr': 'हाताने रंगवलेली कुंडी'},
          descriptionOverrides: const {},
          bhashiniService: bhashiniService,
        );

        expect(updatedMaps.titles['en'], equals('Painted Terracotta Vase'));
        expect(updatedMaps.titles['hi'], equals('रंगीन टेराकोटा फूलदान'));
        expect(updatedMaps.titles['mr'], equals('हाताने रंगवलेली कुंडी'));
        // Stale Tamil value must not persist after English/Hindi changed without Bhashini API key in test env
        expect(updatedMaps.titles.containsKey('ta'), isFalse);

        expect(
          updatedMaps.descriptions['en'],
          equals('Hand-painted vase with natural pigments'),
        );
        expect(
          updatedMaps.descriptions['hi'],
          equals('प्राकृतिक रंगों से हाथ से चित्रित फूलदान'),
        );
        expect(updatedMaps.descriptions.containsKey('ta'), isFalse);
      },
    );

    test(
      'applyVoiceUpdate updates currentItem titleFor & localizedTitles immediately (Issue #40)',
      () async {
        await controller.createFallbackDraft(imagePath: '/tmp/craft.jpg');
        await controller.applyVoiceUpdate(
          'Change title to Updated Brass Craft',
          languageCode: 'en',
        );

        expect(controller.currentItem?.titleEn, equals('Updated Brass Craft'));
        expect(
          controller.currentItem?.titleFor('en'),
          equals('Updated Brass Craft'),
        );
        expect(
          controller.currentItem?.titleFor('hi'),
          equals('अपडेटेड पीतल शिल्प'),
        );
        expect(controller.currentItem?.pricing?.fairPrice, equals(650));
      },
    );

    test(
      '3-image batch upload stores all 3 raw images cleanly and separates Kaggle processed outputs',
      () async {
        // Case 1: Kaggle offline during creation -> all 3 raw images stay in raw bucket only
        apiService.kaggleHealthy = false;
        await controller.processCatalog(
          imagePath: '/tmp/p1.jpg',
          audioPath: '/tmp/v.wav',
          galleryImagePaths: const ['/tmp/p2.jpg', '/tmp/p3.jpg'],
        );

        final offlineItem = controller.currentItem!;
        expect(offlineItem.rawImagePath, contains('/raw-craft-images/'));
        expect(offlineItem.rawGalleryImages.length, equals(2));
        expect(
          offlineItem.rawGalleryImages.every((u) => u.contains('/raw-craft-images/')),
          isTrue,
        );
        expect(offlineItem.studioImagePath, isNull);
        expect(offlineItem.galleryImages, isEmpty);

        // Case 2: Kaggle comes online -> background sync sends 3 separate requests to processed bucket
        apiService.kaggleHealthy = true;
        final syncedCount = await controller.syncPendingWithBackendAndKaggle();
        expect(syncedCount, equals(1));
        expect(
          controller.currentItem?.studioImagePath,
          contains('/processed-craft-images/'),
        );
        expect(controller.currentItem?.galleryImages.length, equals(2));
        expect(
          controller.currentItem!.galleryImages.every(
            (u) => u.contains('/processed-craft-images/'),
          ),
          isTrue,
        );
      },
    );

    test(
      'System 2 enrichment hydrates seals, techniques, MCQs and clears review flags on submit',
      () async {
        apiService.kaggleHealthy = true;
        apiService.enableSystem2 = true;

        await controller.processCatalog(
          imagePath: '/tmp/shawl.jpg',
          audioPath: '/tmp/audio.wav',
        );

        final item = controller.currentItem!;
        expect(item.titleEn, equals('Handwoven Chanderi Silk Shawl'));
        expect(item.exportDomainCode, equals('ONDC:RET12'));
        expect(
          item.certificationSeals,
          containsAll(['Silk Mark', 'Handloom Mark']),
        );
        expect(item.craftTechniques, contains('zari_brocade'));
        expect(item.needsSellerReview, equals(['materials[0].material_name']));
        expect(item.verificationQuestions.length, equals(1));

        final ok = await controller.submitSystem2VerificationAnswers({
          'verify_primary_material': 'Chanderi Silk',
          'decor_dimensions': 'Medium Tabletop (6 - 12 in)',
        });

        expect(ok, isTrue);
        expect(controller.currentItem!.needsSellerReview, isEmpty);
        expect(
          controller.currentItem!.craftAttributes?.materials,
          contains('Chanderi Silk'),
        );
        expect(
          controller.currentItem!.craftAttributes?.dimensions,
          equals('Medium Tabletop (6 - 12 in)'),
        );
        // Preserves existing voice narrative instead of overwriting with System 2 short caption.
        expect(
          controller.currentItem!.descriptionEn,
          contains('Pure Chanderi silk with zari work'),
        );

        // Selecting "No Certification Seal" clears previously predicted seals.
        await controller.submitSystem2VerificationAnswers({
          'verify_certification_seals': ['No Certification Seal'],
        });
        expect(controller.currentItem!.certificationSeals, isEmpty);
      },
    );

    test(
      'SAM 2 refineCutoutInteractive returns preview and saveRefinedCutout persists studio photo',
      () async {
        apiService.kaggleHealthy = true;
        await controller.processCatalog(
          imagePath: '/tmp/brass_lamp.jpg',
          audioPath: '/tmp/brass_voice.wav',
        );

        final res = await controller.refineCutoutInteractive(
          points: const [Sam2TapPin(normX: 0.4, normY: 0.5, isForeground: true)],
        );
        expect(res, isNotNull);
        expect(res!.studioImageUrl, contains('_refined_'));

        final saved = await controller.saveRefinedCutout(
          previewUrl: res.studioImageUrl,
        );
        expect(saved, isTrue);
        expect(
          controller.currentItem!.studioImagePath,
          contains('studio_saved.webp'),
        );
      },
    );
  });
}
