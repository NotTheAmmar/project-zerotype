import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cross_file/cross_file.dart';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

import '../config/constants.dart';
import '../models/craft_attributes.dart';
import '../models/pricing_corridor.dart';
import '../models/catalog_item.dart';
import '../models/seller_profile.dart';
import '../models/system2_models.dart';
import 'bhashini_service.dart';

/// Response from the catalog processing pipeline.
class ImageUploadResult {
  final String? url;
  final String? rawImageUrl;
  final String? studioImageUrl;
  final String? thumbnailUrl;
  final String? catalogId;
  final String? assetId;

  const ImageUploadResult({
    this.url,
    this.rawImageUrl,
    this.studioImageUrl,
    this.thumbnailUrl,
    this.catalogId,
    this.assetId,
  });
}

class CatalogProcessResult {
  final String? titleEn;
  final String? titleHi;
  final String? descriptionEn;
  final String? descriptionHi;
  final Map<String, String> localizedTitles;
  final Map<String, String> localizedDescriptions;
  final CraftAttributes? craftAttributes;
  final PricingCorridor? pricing;
  final String? studioImagePath;
  final String? rawImagePath;
  final List<String> rawGalleryImages;
  final List<String> galleryImages;
  final String? audioReadbackPath;
  final int? spokenPrice;
  final int? spokenQuantity;
  final String? catalogId;
  final System2StatusResult? system2Result;
  final String? voiceTranscript;

  const CatalogProcessResult({
    this.titleEn,
    this.titleHi,
    this.descriptionEn,
    this.descriptionHi,
    this.localizedTitles = const {},
    this.localizedDescriptions = const {},
    this.craftAttributes,
    this.pricing,
    this.studioImagePath,
    this.rawImagePath,
    this.rawGalleryImages = const [],
    this.galleryImages = const [],
    this.audioReadbackPath,
    this.spokenPrice,
    this.spokenQuantity,
    this.catalogId,
    this.system2Result,
    this.voiceTranscript,
  });

  CatalogProcessResult copyWith({
    String? titleEn,
    String? titleHi,
    String? descriptionEn,
    String? descriptionHi,
    Map<String, String>? localizedTitles,
    Map<String, String>? localizedDescriptions,
    List<String>? rawGalleryImages,
    List<String>? galleryImages,
    String? catalogId,
    System2StatusResult? system2Result,
    String? voiceTranscript,
  }) {
    return CatalogProcessResult(
      titleEn: titleEn ?? this.titleEn,
      titleHi: titleHi ?? this.titleHi,
      descriptionEn: descriptionEn ?? this.descriptionEn,
      descriptionHi: descriptionHi ?? this.descriptionHi,
      localizedTitles: localizedTitles ?? this.localizedTitles,
      localizedDescriptions:
          localizedDescriptions ?? this.localizedDescriptions,
      craftAttributes: craftAttributes,
      pricing: pricing,
      studioImagePath: studioImagePath,
      rawImagePath: rawImagePath,
      rawGalleryImages: rawGalleryImages ?? this.rawGalleryImages,
      galleryImages: galleryImages ?? this.galleryImages,
      audioReadbackPath: audioReadbackPath,
      spokenPrice: spokenPrice,
      spokenQuantity: spokenQuantity,
      catalogId: catalogId ?? this.catalogId,
      system2Result: system2Result ?? this.system2Result,
      voiceTranscript: voiceTranscript ?? this.voiceTranscript,
    );
  }
}

/// Callback to report processing stage progress.
/// stage: 0 = image processing, 1 = voice/NLP, 2 = pricing
typedef StageCallback = void Function(int stage);

/// Abstract service contract.
abstract class ApiService {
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
  });

  Future<String> transcribeAudio(
    String audioPath, {
    String sourceLanguage = 'hi',
  });

  Future<CatalogItem> updateCatalogWithInstruction({
    required CatalogItem currentItem,
    required String instruction,
    List<String> targetLanguages = const [],
  });

  Future<Map<String, dynamic>> publishToOndc({
    required CatalogItem item,
    required PricingCorridor pricing,
    required int availableQuantity,
  });

  Future<Map<String, dynamic>> saveDraftToBackend(CatalogItem item);

  Future<Map<String, dynamic>> updateListingOnBackend(CatalogItem item);

  Future<bool> unlistFromOndc(String catalogId);

  Future<bool> deleteFromOndc(String catalogId);

  Future<List<CatalogItem>> fetchPublishedListings();

  Future<String?> uploadImage(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
  });

  Future<ImageUploadResult?> uploadImageWithDetails(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
    String? baseUrl,
  });

  /// Checks whether the temporary Kaggle BiRefNet GPU server is configured and healthy.
  Future<bool> isKaggleHealthy();

  /// Sends [sourcePathOrUrl] (local path or raw Supabase URL) to the live Kaggle
  /// BiRefNet server and ensures the resulting studio image is stored permanently
  /// in the BPP's Supabase processed bucket. Returns null if Kaggle is offline.
  Future<String?> processImageWithKaggle(
    String sourcePathOrUrl, {
    String? catalogId,
    String imageType = 'studio',
  });

  /// Queues System 2 Visual Catalog Intelligence analysis on Kaggle GPU 1.
  Future<bool> triggerSystem2Analysis({
    required String productId,
    bool force = false,
    bool translateHomeDecorForGateway = false,
  });

  /// Fetches current System 2 job status, MCQs, seals, and duplicate matches.
  Future<System2StatusResult?> getSystem2Status(String productId);

  /// Submits seller MCQ confirmations/answers for [productId] and returns updated status.
  Future<System2StatusResult?> submitSystem2McqAnswers({
    required String productId,
    required Map<String, dynamic> answers,
  });

  /// Synthesizes a rich product description & localized title/description maps
  /// combining both the seller's voice story and verified System 2 visual attributes.
  Future<CatalogItem> synthesizeRichDescription({
    required CatalogItem item,
    System2StatusResult? system2,
    List<String> targetLanguages = const [],
  });

  /// Sends interactive SAM 2 keep/remove pins (or resetToAuto) to Kaggle GPU for live cutout refinement.
  Future<CutoutRefinementResult?> refineCutout({
    required String productId,
    String? sourceRawImagePathOrUrl,
    List<Sam2TapPin> points = const [],
    bool resetToAuto = false,
    String? assetId,
  });

  /// Persists a temporary Kaggle preview studio URL into permanent Render/Supabase storage.
  Future<String?> persistStudioPreviewUrl(
    String previewUrl, {
    required String catalogId,
    String imageType = 'studio',
  });

  /// Upserts an artisan [SellerProfile] to the BPP backend `sellers` table.
  /// Returns `false` gracefully when offline or endpoint is unavailable.
  Future<bool> upsertSellerProfile(SellerProfile profile);

  factory ApiService() => LiveApiService();
}

// ─────────────────────────────────────────────────────────────────────────────
// MOCK IMPLEMENTATION
// ─────────────────────────────────────────────────────────────────────────────

class MockApiService implements ApiService {
  @override
  Future<Map<String, dynamic>> publishToOndc({
    required CatalogItem item,
    required PricingCorridor pricing,
    required int availableQuantity,
  }) async {
    await Future.delayed(const Duration(seconds: 1, milliseconds: 500));
    return {
      'status': 'PUBLISHED',
      'catalog_id': item.id,
      'raw_image_url': item.rawImagePath,
      'studio_image_url': item.studioImagePath,
      'message': 'Mock successful publish',
    };
  }

  @override
  Future<Map<String, dynamic>> saveDraftToBackend(CatalogItem item) async {
    return {
      'status': 'DRAFT',
      'catalog_id': item.id,
      'raw_image_url': item.rawImagePath,
      'studio_image_url': item.studioImagePath,
    };
  }

  @override
  Future<Map<String, dynamic>> updateListingOnBackend(CatalogItem item) async {
    return {
      'status': item.status == CatalogStatus.published ? 'PUBLISHED' : 'DRAFT',
      'catalog_id': item.id,
      'raw_image_url': item.rawImagePath,
      'studio_image_url': item.studioImagePath,
    };
  }

  @override
  Future<bool> unlistFromOndc(String catalogId) async {
    await Future.delayed(const Duration(milliseconds: 300));
    return true;
  }

  @override
  Future<bool> deleteFromOndc(String catalogId) async {
    await Future.delayed(const Duration(milliseconds: 300));
    return true;
  }

  @override
  Future<List<CatalogItem>> fetchPublishedListings() async {
    return [];
  }

  @override
  Future<String?> uploadImage(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
  }) async {
    return 'https://images.unsplash.com/photo-artisan-mock-$imageType';
  }

  @override
  Future<ImageUploadResult?> uploadImageWithDetails(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
    String? baseUrl,
  }) async {
    return ImageUploadResult(
      url: 'https://images.unsplash.com/photo-artisan-mock-$imageType',
      rawImageUrl: 'https://images.unsplash.com/photo-artisan-mock-raw',
      studioImageUrl: 'https://images.unsplash.com/photo-artisan-mock-studio',
      thumbnailUrl: 'https://images.unsplash.com/photo-artisan-mock-thumb',
      catalogId: catalogId,
    );
  }

  @override
  Future<bool> isKaggleHealthy() async => false;

  @override
  Future<String?> processImageWithKaggle(
    String sourcePathOrUrl, {
    String? catalogId,
    String imageType = 'studio',
  }) async => 'https://images.unsplash.com/photo-artisan-mock-$imageType';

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
    await Future.delayed(AppConstants.mockStage1Delay);
    onStageComplete?.call(0);

    await Future.delayed(AppConstants.mockStage2Delay);
    onStageComplete?.call(1);

    await Future.delayed(AppConstants.mockStage3Delay);
    onStageComplete?.call(2);

    return CatalogProcessResult(
      titleEn: 'Handmade Terracotta Craft',
      titleHi: 'हाथ से बना मिट्टी का दीया',
      descriptionEn: 'Beautiful handmade craft crafted using traditional techniques passed down through generations. Perfect for home decor and festive celebrations.',
      descriptionHi: 'कारीगर द्वारा हाथ से तैयार किया गया सुंदर पारंपरिक दीया। प्राकृतिक मिट्टी से बना और धूप में सुखाया गया।',
      craftAttributes: CraftAttributes(
        category: 'Terracotta Pottery',
        materials: const ['Natural Terracotta Clay', 'Earthen Pigments'],
        laborDays: 2,
        clusterLocation: 'Pune Craft Cluster, Maharashtra',
        artisanName: 'Savita Patil',
        dimensions: manualDimensions ?? '5 x 5 inches',
        weight: '180g',
        genericName: 'Earthen Diya',
        netQuantity: '1 unit',
        countryOfOrigin: 'IND',
      ),
      pricing: const PricingCorridor(
        rawMaterialCost: 80,
        laborDays: 2,
        dailyWageRate: 400,
        overheadPercent: 0.10,
        floorPrice: 240,
        fairPrice: 300,
        premiumPrice: 400,
      ),
      studioImagePath: imagePath.isNotEmpty ? imagePath : null,
      rawImagePath: imagePath.isNotEmpty ? imagePath : null,
      rawGalleryImages: galleryImagePaths ?? const [],
      audioReadbackPath: null,
      spokenQuantity: 1,
      catalogId: catalogId ?? 'mock_cat_001',
      system2Result: _mockCompletedSystem2(catalogId ?? 'mock_cat_001'),
    );
  }

  static System2StatusResult _mockCompletedSystem2(
    String productId, {
    List<String> needsReview = const ['materials[0].material_name'],
    Map<String, dynamic> catalogSpecs = const {},
  }) {
    return System2StatusResult(
      productId: productId,
      status: 'completed',
      exportDomainCode: 'ONDC:RET16',
      needsSellerReview: needsReview,
      verificationQuestions: const [
        System2Mcq(
          questionId: 'verify_primary_material',
          targetField: 'materials[0].material_name',
          purpose: 'verify_prediction',
          questionText:
              'Confirm the primary material / purity of this Terracotta Diya:',
          options: [
            System2McqOption(
              optionId: 'opt_0',
              label: 'Terracotta Clay',
              value: 'Terracotta Clay',
              isModelPrediction: true,
            ),
            System2McqOption(
              optionId: 'opt_1',
              label: 'Glazed Ceramic',
              value: 'Glazed Ceramic',
            ),
            System2McqOption(
              optionId: 'opt_2',
              label: 'Stoneware Clay',
              value: 'Stoneware Clay',
            ),
          ],
          defaultOptionId: 'opt_0',
        ),
        System2Mcq(
          questionId: 'decor_dimensions',
          targetField: 'catalog_specs.dimensions',
          purpose: 'complete_catalog',
          questionText:
              'Approximate height / overall size of this Terracotta Diya:',
          options: [
            System2McqOption(
              optionId: 'opt_0',
              label: 'Compact (< 6 in)',
              value: 'Compact (< 6 in)',
            ),
            System2McqOption(
              optionId: 'opt_1',
              label: 'Medium Tabletop (6 - 12 in)',
              value: 'Medium Tabletop (6 - 12 in)',
            ),
            System2McqOption(
              optionId: 'opt_2',
              label: 'Large (12 - 20 in)',
              value: 'Large (12 - 20 in)',
            ),
          ],
          defaultOptionId: 'opt_0',
        ),
      ],
      catalogSpecs: catalogSpecs,
      result: const {
        'product_id': 'mock_cat_001',
        'product_identity': {
          'apparent_product': 'Earthen Diya',
          'catalog_title_en': 'Handcrafted Terracotta Earthen Diya Set',
          'description_en':
              'Sun-dried natural terracotta clay diyas shaped by traditional potter wheel craft.',
        },
        'ondc_taxonomy': {
          'domain_code': 'ONDC:RET16',
          'category': 'Pottery & Claycraft',
          'subcategory': 'Terracotta Diya',
          'generic_name': 'Earthen Diya',
        },
        'pattern_and_craft': {
          'craft_techniques': ['wheel_thrown', 'hand_painted'],
        },
        'text_and_seals': {
          'certification_seals': ['GI Tag'],
        },
      },
    );
  }

  @override
  Future<bool> triggerSystem2Analysis({
    required String productId,
    bool force = false,
    bool translateHomeDecorForGateway = false,
  }) async => true;

  @override
  Future<System2StatusResult?> getSystem2Status(String productId) async {
    await Future.delayed(const Duration(milliseconds: 100));
    return _mockCompletedSystem2(productId);
  }

  @override
  Future<CutoutRefinementResult?> refineCutout({
    required String productId,
    String? sourceRawImagePathOrUrl,
    List<Sam2TapPin> points = const [],
    bool resetToAuto = false,
    String? assetId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 250));
    final v = DateTime.now().millisecondsSinceEpoch;
    return CutoutRefinementResult(
      catalogId: productId,
      assetId: assetId ?? 'mock_asset_1',
      studioImageUrl: 'https://images.unsplash.com/photo-artisan-mock-studio?v=$v',
      rawImageUrl: sourceRawImagePathOrUrl ?? '',
      methodUsed: resetToAuto ? 'RESET_TO_BIREFNET_AUTO' : 'SAM2_FP16',
      latencyMs: 180.0,
      sellerMessage: resetToAuto
          ? 'Restored automatic studio cutout.'
          : 'Refined cutout cleanly.',
    );
  }

  @override
  Future<String?> persistStudioPreviewUrl(
    String previewUrl, {
    required String catalogId,
    String imageType = 'studio',
  }) async => previewUrl;

  @override
  Future<bool> upsertSellerProfile(SellerProfile profile) async => true;

  @override
  Future<CatalogItem> synthesizeRichDescription({
    required CatalogItem item,
    System2StatusResult? system2,
    List<String> targetLanguages = const [],
  }) async => item;

  @override
  Future<System2StatusResult?> submitSystem2McqAnswers({
    required String productId,
    required Map<String, dynamic> answers,
  }) async {
    await Future.delayed(const Duration(milliseconds: 120));
    return _mockCompletedSystem2(
      productId,
      needsReview: const [],
      catalogSpecs: Map<String, dynamic>.from(answers),
    );
  }

  @override
  Future<String> transcribeAudio(
    String audioPath, {
    String sourceLanguage = 'hi',
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));
    return 'कीमत 450 रुपये कर दो और सामग्री में पीतल लिखो';
  }

  @override
  Future<CatalogItem> updateCatalogWithInstruction({
    required CatalogItem currentItem,
    required String instruction,
    List<String> targetLanguages = const [],
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));
    final numMatch = RegExp(r'\d+').firstMatch(instruction);
    if (numMatch != null) {
      final val = int.tryParse(numMatch.group(0)!);
      if (val != null && val > 0) {
        return currentItem.copyWith(
          pricing: PricingCorridor.compute(
            rawMaterialCost: currentItem.pricing?.rawMaterialCost ?? 100,
            laborDays: currentItem.pricing?.laborDays ?? 1,
            sellerProposedPrice: val,
          ),
        );
      }
    }
    return currentItem;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LIVE IMPLEMENTATION
// ─────────────────────────────────────────────────────────────────────────────

class LiveApiService implements ApiService {
  Future<Map<String, dynamic>> _prepareAndBuildPayload({
    required CatalogItem item,
    required PricingCorridor pricing,
    required int availableQuantity,
  }) async {
    // 1. Upload primary & additional raw images strictly to `raw-craft-images`
    bool isLocalPath(String? p) =>
        p != null &&
        p.isNotEmpty &&
        !p.startsWith('http://') &&
        !p.startsWith('https://');

    bool looksLikeRaw(String p) =>
        p.contains('/raw-craft-images/') ||
        p.contains('_raw.') ||
        p.contains('_raw_') ||
        isLocalPath(p);

    String? finalRawImageUrl = item.rawImagePath?.startsWith('http') == true
        ? item.rawImagePath
        : null;
    String? finalStudioImageUrl =
        (item.studioImagePath?.startsWith('http') == true &&
            !looksLikeRaw(item.studioImagePath!))
        ? item.studioImagePath
        : null;

    if (isLocalPath(item.rawImagePath)) {
      try {
        final rawUpload = await uploadImageWithDetails(
          item.rawImagePath!,
          imageType: 'raw',
          catalogId: item.id,
          baseUrl: AppConstants.bppBackendUrl,
        );
        final uploadedRaw = rawUpload?.rawImageUrl ?? rawUpload?.url;
        if (uploadedRaw != null && uploadedRaw.isNotEmpty) {
          finalRawImageUrl = uploadedRaw;
        }
      } catch (e) {
        debugPrint('[LiveApiService] Raw image upload skipped: $e');
      }
    }

    // Collect all additional raw angle photos (including legacy local gallery entries)
    final rawGallerySources = <String>[
      for (final r in item.rawGalleryImages)
        if (r.isNotEmpty && r != item.rawImagePath && r != finalRawImageUrl) r,
      for (final g in item.galleryImages)
        if (g.isNotEmpty &&
            g != item.rawImagePath &&
            g != finalRawImageUrl &&
            looksLikeRaw(g) &&
            !item.rawGalleryImages.contains(g))
          g,
    ];

    final uploadedRawGalleryUrls = <String>[];
    for (int i = 0; i < rawGallerySources.length; i++) {
      final src = rawGallerySources[i];
      if (src.startsWith('http://') || src.startsWith('https://')) {
        if (!uploadedRawGalleryUrls.contains(src)) {
          uploadedRawGalleryUrls.add(src);
        }
      } else if (isLocalPath(src)) {
        try {
          final rawUpload = await uploadImageWithDetails(
            src,
            imageType: 'raw_gallery_$i',
            catalogId: item.id,
            baseUrl: AppConstants.bppBackendUrl,
          );
          final rawUrl = rawUpload?.rawImageUrl ?? rawUpload?.url;
          if (rawUrl != null &&
              rawUrl.isNotEmpty &&
              !uploadedRawGalleryUrls.contains(rawUrl)) {
            uploadedRawGalleryUrls.add(rawUrl);
          }
        } catch (e) {
          debugPrint('[LiveApiService] Raw gallery $i upload skipped: $e');
        }
      }
    }

    if (isLocalPath(item.studioImagePath) &&
        item.studioImagePath != item.rawImagePath &&
        !looksLikeRaw(item.studioImagePath!)) {
      try {
        final uploadedStudio = await uploadImage(
          item.studioImagePath!,
          imageType: 'studio',
          catalogId: item.id,
        );
        if (uploadedStudio != null && !looksLikeRaw(uploadedStudio)) {
          finalStudioImageUrl = uploadedStudio;
        }
      } catch (e) {
        debugPrint('[LiveApiService] Studio image upload skipped: $e');
      }
    }

    // 2. Processed gallery photos (Kaggle BiRefNet -> `processed-craft-images` ONLY)
    final kaggleOnline = await isKaggleHealthy();
    final uploadedGalleryUrls = <String>[
      for (final g in item.galleryImages)
        if (g.startsWith('http') &&
            !g.contains('photo-1610030469983-98e550d6193c') &&
            !looksLikeRaw(g) &&
            g != finalRawImageUrl &&
            !uploadedRawGalleryUrls.contains(g))
          g,
    ];
    if (kaggleOnline) {
      for (int i = uploadedGalleryUrls.length; i < rawGallerySources.length; i++) {
        final gPath = rawGallerySources[i];
        try {
          final processedGalleryUrl = await processImageWithKaggle(
            gPath,
            imageType: 'gallery_$i',
            catalogId: item.id,
          );
          if (processedGalleryUrl != null &&
              processedGalleryUrl.isNotEmpty &&
              !looksLikeRaw(processedGalleryUrl) &&
              processedGalleryUrl != finalRawImageUrl &&
              !uploadedGalleryUrls.contains(processedGalleryUrl)) {
            uploadedGalleryUrls.add(processedGalleryUrl);
          }
        } catch (e) {
          debugPrint('[LiveApiService] Gallery image $i Kaggle processing skipped: $e');
        }
      }
    }

    // Discard any dummy saree fallback or accidental raw duplicate
    if (finalStudioImageUrl != null &&
        (finalStudioImageUrl.contains('photo-1610030469983-98e550d6193c') ||
            finalStudioImageUrl == finalRawImageUrl ||
            looksLikeRaw(finalStudioImageUrl))) {
      finalStudioImageUrl = null;
    }

    return {
      'catalog_id': item.id,
      'artisan_name': item.craftAttributes?.artisanName ?? 'BazaarSetu Artisan',
      'cluster_name':
          item.craftAttributes?.clusterLocation ?? 'Chanderi Handloom Cluster',
      'title_en': item.titleEn ?? '',
      'title_hi': item.titleHi ?? '',
      'description_en': item.descriptionEn ?? '',
      'description_hi': item.descriptionHi ?? '',
      'craft_category': item.craftAttributes?.category ?? 'Handloom Silk',
      'category_id': item.craftAttributes?.categoryId ?? 'ONDC:RET12',
      'materials': item.craftAttributes?.materials ?? [],
      'dimensions': item.craftAttributes?.dimensions ?? '1 unit',
      'weight': item.craftAttributes?.weight,
      'craft_technique': item.craftTechnique,
      'net_quantity': item.craftAttributes?.netQuantity ?? '1 unit',
      'floor_price': pricing.floorPrice.toDouble(),
      'fair_price': pricing.fairPrice.toDouble(),
      'premium_price': pricing.premiumPrice.toDouble(),
      'raw_material_cost': pricing.rawMaterialCost.toDouble(),
      'labor_days': item.craftAttributes?.laborDays ?? pricing.laborDays,
      'raw_image_url': finalRawImageUrl,
      'studio_image_url': finalStudioImageUrl ?? '',
      'raw_gallery_images': uploadedRawGalleryUrls,
      'gallery_images': uploadedGalleryUrls,
      'available_qty': availableQuantity,
      'localized_titles': item.localizedTitles,
      'localized_descriptions': item.localizedDescriptions,
      'needs_seller_review': item.needsSellerReview,
      'certification_seals': item.certificationSeals,
      'craft_techniques': item.craftTechniques,
    };
  }

  @override
  Future<Map<String, dynamic>> publishToOndc({
    required CatalogItem item,
    required PricingCorridor pricing,
    required int availableQuantity,
  }) async {
    final uri = Uri.parse('${AppConstants.bppBackendUrl}/api/v1/bpp/publish');
    final body = await _prepareAndBuildPayload(
      item: item,
      pricing: pricing,
      availableQuantity: availableQuantity,
    );

    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'bypass-tunnel-reminder': 'true',
          },
          body: jsonEncode(body),
        )
        .timeout(AppConstants.apiTimeout);

    if (response.statusCode == 200 || response.statusCode == 201) {
      final res = jsonDecode(response.body) as Map<String, dynamic>;
      res['raw_image_url'] ??= body['raw_image_url'];
      res['studio_image_url'] ??= body['studio_image_url'];
      res['raw_gallery_images'] ??= body['raw_gallery_images'];
      res['gallery_images'] ??= body['gallery_images'];
      return res;
    } else {
      throw Exception(
        'Publish failed (${response.statusCode}): ${response.body}',
      );
    }
  }

  @override
  Future<Map<String, dynamic>> saveDraftToBackend(CatalogItem item) async {
    final pricing =
        item.pricing ??
        PricingCorridor.compute(rawMaterialCost: 100, laborDays: 1);
    final uri = Uri.parse('${AppConstants.bppBackendUrl}/api/v1/bpp/draft');
    final body = await _prepareAndBuildPayload(
      item: item,
      pricing: pricing,
      availableQuantity: item.availableQuantity,
    );
    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'bypass-tunnel-reminder': 'true',
          },
          body: jsonEncode(body),
        )
        .timeout(AppConstants.apiTimeout);

    if (response.statusCode == 200 || response.statusCode == 201) {
      final res = jsonDecode(response.body) as Map<String, dynamic>;
      res['raw_image_url'] ??= body['raw_image_url'];
      res['studio_image_url'] ??= body['studio_image_url'];
      res['raw_gallery_images'] ??= body['raw_gallery_images'];
      res['gallery_images'] ??= body['gallery_images'];
      return res;
    }
    throw Exception('Draft sync failed (${response.statusCode})');
  }

  @override
  Future<Map<String, dynamic>> updateListingOnBackend(CatalogItem item) async {
    final pricing =
        item.pricing ??
        PricingCorridor.compute(rawMaterialCost: 100, laborDays: 1);
    final statusStr = item.status == CatalogStatus.published
        ? 'PUBLISHED'
        : 'DRAFT';
    final uri = Uri.parse(
      '${AppConstants.bppBackendUrl}/api/v1/bpp/listings/${item.id}?listing_status=$statusStr',
    );
    final body = await _prepareAndBuildPayload(
      item: item,
      pricing: pricing,
      availableQuantity: item.availableQuantity,
    );
    final response = await http
        .put(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'bypass-tunnel-reminder': 'true',
          },
          body: jsonEncode(body),
        )
        .timeout(AppConstants.apiTimeout);

    if (response.statusCode == 200 || response.statusCode == 201) {
      final res = jsonDecode(response.body) as Map<String, dynamic>;
      res['raw_image_url'] ??= body['raw_image_url'];
      res['studio_image_url'] ??= body['studio_image_url'];
      res['raw_gallery_images'] ??= body['raw_gallery_images'];
      res['gallery_images'] ??= body['gallery_images'];
      return res;
    }
    throw Exception('Listing update failed (${response.statusCode})');
  }

  @override
  Future<bool> isKaggleHealthy() async {
    final kUrl = AppConstants.kaggleUrl;
    if (kUrl.isEmpty) return false;
    try {
      final res = await http
          .get(
            Uri.parse('$kUrl/health'),
            headers: const {'bypass-tunnel-reminder': 'true'},
          )
          .timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> processImageWithKaggle(
    String sourcePathOrUrl, {
    String? catalogId,
    String imageType = 'studio',
  }) async {
    final kUrl = AppConstants.kaggleUrl;
    if (kUrl.isEmpty || sourcePathOrUrl.isEmpty) return null;

    final kaggleRes = await uploadImageWithDetails(
      sourcePathOrUrl,
      imageType: imageType,
      catalogId: catalogId,
      baseUrl: kUrl,
    );
    final studioUrl = kaggleRes?.studioImageUrl ?? kaggleRes?.url;
    if (studioUrl == null ||
        studioUrl.isEmpty ||
        studioUrl.contains('/raw-craft-images/')) {
      return null;
    }

    // If Kaggle already uploaded to Supabase processed CDN, return it directly.
    if (studioUrl.contains('supabase.co') &&
        studioUrl.contains('/processed-craft-images/')) {
      return studioUrl;
    }

    // Otherwise Kaggle returned a temporary tunnel URL — copy it into the persistent
    // Render BPP Supabase `processed-craft-images` bucket so it never expires.
    return persistStudioPreviewUrl(
      studioUrl,
      catalogId: catalogId ?? 'craft_${DateTime.now().millisecondsSinceEpoch}',
      imageType: imageType,
    );
  }

  @override
  Future<String?> persistStudioPreviewUrl(
    String previewUrl, {
    required String catalogId,
    String imageType = 'studio',
  }) async {
    if (previewUrl.isEmpty) return null;
    if (previewUrl.contains('supabase.co') &&
        previewUrl.contains('/processed-craft-images/')) {
      return previewUrl;
    }
    try {
      final persisted = await uploadImageWithDetails(
        previewUrl,
        imageType: imageType,
        catalogId: catalogId,
        baseUrl: AppConstants.bppBackendUrl,
      );
      final persistedUrl = persisted?.studioImageUrl ?? persisted?.url;
      if (persistedUrl != null &&
          persistedUrl.isNotEmpty &&
          !persistedUrl.contains('/raw-craft-images/')) {
        return persistedUrl;
      }
    } catch (e) {
      debugPrint('[LiveApiService] persistStudioPreviewUrl failed: $e');
    }
    return previewUrl;
  }

  @override
  Future<bool> upsertSellerProfile(SellerProfile profile) async {
    final baseUrl = AppConstants.bppBackendUrl;
    if (baseUrl.isEmpty) return false;
    try {
      final uri = Uri.parse('$baseUrl/api/v1/bpp/sellers');
      final response = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(profile.toJson()),
          )
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint('[LiveApiService] upsertSellerProfile skipped: $e');
      return false;
    }
  }

  @override
  Future<CutoutRefinementResult?> refineCutout({
    required String productId,
    String? sourceRawImagePathOrUrl,
    List<Sam2TapPin> points = const [],
    bool resetToAuto = false,
    String? assetId,
  }) async {
    final baseUrl = _system2BaseUrl;
    if (baseUrl.isEmpty || productId.isEmpty) return null;

    Future<http.Response> sendRefine(String? resolvedAssetId) {
      final uri = Uri.parse('$baseUrl/api/v1/bpp/products/$productId/refine');
      return http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'bypass-tunnel-reminder': 'true',
            },
            body: jsonEncode({
              'points': points.map((p) => p.toJson()).toList(),
              'reset_to_auto': resetToAuto,
              if (resolvedAssetId != null && resolvedAssetId.isNotEmpty)
                'asset_id': resolvedAssetId,
            }),
          )
          .timeout(AppConstants.apiTimeout);
    }

    try {
      var effectiveAssetId = assetId;
      var response = await sendRefine(effectiveAssetId);

      // If Kaggle container restarted or product was drafted offline, seed raw image first.
      if (response.statusCode == 404 &&
          sourceRawImagePathOrUrl != null &&
          sourceRawImagePathOrUrl.isNotEmpty) {
        final seeded = await uploadImageWithDetails(
          sourceRawImagePathOrUrl,
          imageType: 'raw',
          catalogId: productId,
          baseUrl: baseUrl,
        );
        effectiveAssetId ??= seeded?.assetId;
        if (seeded != null) {
          response = await sendRefine(effectiveAssetId);
        }
      }

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return CutoutRefinementResult.fromJson(decoded);
      }
      debugPrint(
        '[LiveApiService] refineCutout HTTP ${response.statusCode}: ${response.body}',
      );
    } catch (e) {
      debugPrint('[LiveApiService] refineCutout failed: $e');
    }
    return null;
  }

  @override
  Future<ImageUploadResult?> uploadImageWithDetails(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
    String? baseUrl,
  }) async {
    try {
      if (filePath.isEmpty) return null;

      Uint8List bytes;
      String filename = 'upload_${DateTime.now().millisecondsSinceEpoch}.jpg';

      if (filePath.startsWith('http://') || filePath.startsWith('https://')) {
        final imgResp = await http
            .get(
              Uri.parse(filePath),
              headers: const {'bypass-tunnel-reminder': 'true'},
            )
            .timeout(const Duration(seconds: 30));
        if (imgResp.statusCode != 200 || imgResp.bodyBytes.isEmpty) {
          return null;
        }
        bytes = imgResp.bodyBytes;
        final segs = Uri.tryParse(filePath)?.pathSegments;
        if (segs != null && segs.isNotEmpty && segs.last.contains('.')) {
          filename = segs.last;
        }
      } else if (kIsWeb || filePath.startsWith('blob:')) {
        final xFile = XFile(filePath);
        bytes = await xFile.readAsBytes();
        if (xFile.name.isNotEmpty) filename = xFile.name;
      } else {
        final file = File(filePath);
        if (!file.existsSync()) return null;
        bytes = await file.readAsBytes();
        if (file.uri.pathSegments.isNotEmpty) {
          filename = file.uri.pathSegments.last;
        }
      }

      final targetRoot = (baseUrl != null && baseUrl.isNotEmpty)
          ? baseUrl
          : AppConstants.bppBackendUrl;
      final uri = Uri.parse('$targetRoot/api/v1/bpp/upload-image');
      final request = http.MultipartRequest('POST', uri);
      request.headers['bypass-tunnel-reminder'] = 'true';
      if (catalogId != null) {
        request.fields['catalog_id'] = catalogId;
      }
      request.fields['image_type'] = imageType;
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );

      final streamedResponse = await request.send().timeout(
        AppConstants.apiTimeout,
      );
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawUrl = data['raw_image_url'] as String?;
        final studioUrl =
            data['studio_image_url'] as String? ?? data['url'] as String?;
        final thumbUrl = data['thumbnail_url'] as String?;
        final catId = data['catalog_id'] as String?;
        final assetId = data['asset_id'] as String?;
        return ImageUploadResult(
          url: studioUrl ?? data['url'] as String?,
          rawImageUrl: rawUrl,
          studioImageUrl: studioUrl,
          thumbnailUrl: thumbUrl,
          catalogId: catId,
          assetId: assetId,
        );
      } else {
        debugPrint(
          '[LiveApiService] uploadImageWithDetails HTTP ${response.statusCode}: ${response.body}',
        );
      }
    } catch (e) {
      debugPrint('[LiveApiService] uploadImageWithDetails failed: $e');
    }
    return null;
  }

  @override
  Future<String?> uploadImage(
    String filePath, {
    String imageType = 'studio',
    String? catalogId,
  }) async {
    final result = await uploadImageWithDetails(
      filePath,
      imageType: imageType,
      catalogId: catalogId,
    );
    return result?.url;
  }

  @override
  Future<bool> unlistFromOndc(String catalogId) async {
    try {
      final uri = Uri.parse(
        '${AppConstants.bppBackendUrl}/api/v1/bpp/listings/$catalogId/unlist',
      );
      final response = await http
          .post(uri, headers: {'bypass-tunnel-reminder': 'true'})
          .timeout(AppConstants.apiTimeout);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('[LiveApiService] unlistFromOndc failed: $e');
      return false;
    }
  }

  @override
  Future<bool> deleteFromOndc(String catalogId) async {
    try {
      final uri = Uri.parse(
        '${AppConstants.bppBackendUrl}/api/v1/bpp/listings/$catalogId',
      );
      final response = await http
          .delete(uri, headers: {'bypass-tunnel-reminder': 'true'})
          .timeout(AppConstants.apiTimeout);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('[LiveApiService] deleteFromOndc failed: $e');
      return false;
    }
  }

  @override
  Future<List<CatalogItem>> fetchPublishedListings() async {
    try {
      final uri = Uri.parse(
        '${AppConstants.bppBackendUrl}/api/v1/bpp/listings?include_drafts=true',
      );
      debugPrint('[LiveApiService] Fetching published listings from: $uri');
      final response = await http
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'bypass-tunnel-reminder': 'true',
            },
          )
          .timeout(AppConstants.apiTimeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawListings = data['listings'] as List<dynamic>? ?? [];
        debugPrint(
          '[LiveApiService] Loaded ${rawListings.length} listing(s) from BPP backend',
        );
        return rawListings
            .map(
              (item) =>
                  CatalogItem.fromBppListing(item as Map<String, dynamic>),
            )
            .toList();
      } else {
        debugPrint(
          '[LiveApiService] fetchPublishedListings failed (${response.statusCode}): ${response.body}',
        );
      }
    } catch (e) {
      debugPrint('[LiveApiService] fetchPublishedListings error: $e');
    }
    return [];
  }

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
    return _processViaBhashini(
      imagePath: imagePath,
      audioPath: audioPath,
      audioPaths: audioPaths,
      galleryImagePaths: galleryImagePaths,
      manualDimensions: manualDimensions,
      catalogId: catalogId,
      voiceLanguage: voiceLanguage,
      primaryLanguage: primaryLanguage,
      secondaryLanguage: secondaryLanguage,
      precomputedRawUrl: precomputedRawUrl,
      precomputedStudioUrl: precomputedStudioUrl,
      precomputedSystem2: precomputedSystem2,
      onStageComplete: onStageComplete,
    );
  }

  @override
  Future<String> transcribeAudio(
    String audioPath, {
    String sourceLanguage = 'hi',
  }) async {
    if (audioPath.isEmpty) return '';
    if (!kIsWeb && !audioPath.startsWith('http') && !audioPath.startsWith('blob:')) {
      final f = File(audioPath);
      if (!f.existsSync()) return '';
    }
    if (AppConstants.qwenApiKey.isEmpty) {
      debugPrint(
        '[transcribeAudio] QWEN_API_KEY missing; cannot run Whisper STT.',
      );
      return '';
    }
    try {
      return await _transcribeWithGroqWhisper(audioPath);
    } catch (e) {
      debugPrint('[transcribeAudio] Whisper failed: $e');
      return '';
    }
  }

  Future<String> _transcribeWithGroqWhisper(String audioPath) async {
    final apiKey = AppConstants.qwenApiKey;
    if (apiKey.isEmpty) return '';

    final uri = Uri.parse(
      'https://api.groq.com/openai/v1/audio/transcriptions',
    );
    final request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $apiKey';
    request.headers['User-Agent'] = 'BazaarSetu/1.0';
    request.fields['model'] = 'whisper-large-v3-turbo';
    request.fields['response_format'] = 'json';

    Uint8List bytes;
    final now = DateTime.now().millisecondsSinceEpoch;
    String filename = kIsWeb ? 'audio_$now.webm' : 'audio_$now.wav';

    if (kIsWeb || audioPath.startsWith('blob:') || audioPath.startsWith('http')) {
      final xFile = XFile(audioPath);
      bytes = await xFile.readAsBytes();
      if (xFile.name.isNotEmpty && xFile.name.contains('.')) {
        filename = xFile.name;
      }
    } else {
      final file = File(audioPath);
      if (!file.existsSync()) return '';
      bytes = await file.readAsBytes();
      if (file.uri.pathSegments.isNotEmpty) {
        filename = file.uri.pathSegments.last;
      }
    }

    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );

    final streamedResponse = await request.send().timeout(
      AppConstants.apiTimeout,
    );
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final text = data['text'] as String? ?? '';
      return text.trim();
    } else {
      debugPrint(
        '[GroqWhisper] HTTP ${response.statusCode}: ${response.body}',
      );
      return '';
    }
  }

  /// Rebuilds `localizedTitles` & `localizedDescriptions` whenever English/Hindi
  /// or regional fields change (e.g. Manual Edit or AI Voice Edit) so UI text
  /// rendered by `BilingualText` updates immediately across all languages.
  static Future<
    ({Map<String, String> titles, Map<String, String> descriptions})
  >
  buildUpdatedLocalizedMaps({
    required CatalogItem oldItem,
    required String newTitleEn,
    required String newTitleHi,
    required String newDescEn,
    required String newDescHi,
    List<String> targetLanguages = const [],
    Map<String, String> titleOverrides = const {},
    Map<String, String> descriptionOverrides = const {},
    BhashiniService? bhashiniService,
  }) async {
    final locTitles = Map<String, String>.from(oldItem.localizedTitles);
    final locDescs = Map<String, String>.from(oldItem.localizedDescriptions);

    if (newTitleEn.isNotEmpty) {
      locTitles['en'] = newTitleEn;
    } else {
      locTitles.remove('en');
    }
    if (newTitleHi.isNotEmpty) {
      locTitles['hi'] = newTitleHi;
    } else {
      locTitles.remove('hi');
    }
    if (newDescEn.isNotEmpty) {
      locDescs['en'] = newDescEn;
    } else {
      locDescs.remove('en');
    }
    if (newDescHi.isNotEmpty) {
      locDescs['hi'] = newDescHi;
    } else {
      locDescs.remove('hi');
    }

    final titleChanged =
        newTitleEn != (oldItem.titleEn ?? '').trim() ||
        newTitleHi != (oldItem.titleHi ?? '').trim();
    final descChanged =
        newDescEn != (oldItem.descriptionEn ?? '').trim() ||
        newDescHi != (oldItem.descriptionHi ?? '').trim();

    final regionalLangs = <String>{
      ...locTitles.keys,
      ...locDescs.keys,
      ...targetLanguages,
      ...titleOverrides.keys,
      ...descriptionOverrides.keys,
    }..removeWhere((c) => c.isEmpty || c == 'en' || c == 'hi');

    for (final lang in regionalLangs) {
      if (titleOverrides.containsKey(lang)) {
        final v = titleOverrides[lang]!.trim();
        if (v.isNotEmpty) {
          locTitles[lang] = v;
        } else {
          locTitles.remove(lang);
        }
      } else if (titleChanged || !locTitles.containsKey(lang)) {
        if (bhashiniService != null &&
            AppConstants.bhashiniApiKey.isNotEmpty &&
            newTitleEn.isNotEmpty) {
          try {
            locTitles[lang] = await bhashiniService.translate(
              newTitleEn,
              sourceLanguage: 'en',
              targetLanguage: lang,
            );
          } catch (_) {
            if (titleChanged) locTitles.remove(lang);
          }
        } else if (titleChanged) {
          locTitles.remove(lang);
        }
      }

      if (descriptionOverrides.containsKey(lang)) {
        final v = descriptionOverrides[lang]!.trim();
        if (v.isNotEmpty) {
          locDescs[lang] = v;
        } else {
          locDescs.remove(lang);
        }
      } else if (descChanged || !locDescs.containsKey(lang)) {
        if (bhashiniService != null &&
            AppConstants.bhashiniApiKey.isNotEmpty &&
            newDescEn.isNotEmpty) {
          try {
            locDescs[lang] = await bhashiniService.translate(
              newDescEn,
              sourceLanguage: 'en',
              targetLanguage: lang,
            );
          } catch (_) {
            if (descChanged) locDescs.remove(lang);
          }
        } else if (descChanged) {
          locDescs.remove(lang);
        }
      }
    }

    return (titles: locTitles, descriptions: locDescs);
  }

  @override
  Future<CatalogItem> updateCatalogWithInstruction({
    required CatalogItem currentItem,
    required String instruction,
    List<String> targetLanguages = const [],
  }) async {
    if (AppConstants.qwenApiKey.isNotEmpty) {
      try {
        return await _updateWithQwen(
          currentItem,
          instruction,
          targetLanguages: targetLanguages,
        );
      } catch (e) {
        debugPrint('[LiveApiService] Qwen voice update failed: $e');
      }
    }
    return _applyHeuristicUpdate(currentItem, instruction);
  }

  Future<CatalogItem> _updateWithQwen(
    CatalogItem currentItem,
    String instruction, {
    List<String> targetLanguages = const [],
  }) async {
    final apiKey = AppConstants.qwenApiKey;
    final model = AppConstants.qwenModel;
    final uri = Uri.parse(AppConstants.qwenApiUrl);

    final currentDict = {
      'title_en': currentItem.titleEn ?? '',
      'title_hi': currentItem.titleHi ?? '',
      'category': currentItem.craftAttributes?.category ?? '',
      'materials': currentItem.craftAttributes?.materials ?? [],
      'labor_days': currentItem.craftAttributes?.laborDays ?? 1,
      'raw_material_cost': currentItem.pricing?.rawMaterialCost ?? 100,
      'selling_price': currentItem.pricing?.fairPrice ?? 350,
      'dimensions': currentItem.craftAttributes?.dimensions ?? '',
      'weight': currentItem.craftAttributes?.weight ?? '',
      'net_quantity': currentItem.craftAttributes?.netQuantity ?? '1 unit',
      'description_en': currentItem.descriptionEn ?? '',
      'description_hi': currentItem.descriptionHi ?? '',
    };

    final headers = {
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
    };

    final payload = {
      'model': model,
      'messages': [
        {
          'role': 'system',
          'content': '''You are an expert assistant for Indian artisans updating their craft catalog on BazaarSetu (ONDC network).
The artisan provides instructions in Hindi, Hinglish, or English to update their product listing.
You are given the current listing data as JSON and the artisan's update command.
Update the structured fields mentioned or implied by the artisan (such as price, labor_days, materials, dimensions, weight, category, title). Whenever the artisan adds or changes craft effort (e.g. crafting days / labor_days), materials, technique, dimensions, or weight, naturally incorporate those updated details into description_en and description_hi so the artisan clearly sees the update reflected in the listing. Keep unrelated fields unchanged.
Always output pure valid JSON with these keys:
{
  "title_en": "string",
  "title_hi": "string",
  "category": "string",
  "materials": ["string"],
  "labor_days": number,
  "raw_material_cost": number,
  "selling_price": number,
  "dimensions": "string",
  "weight": "string",
  "net_quantity": "string",
  "description_en": "string",
  "description_hi": "string"
}''',
        },
        {
          'role': 'user',
          'content':
              '''Current listing:
${jsonEncode(currentDict)}

Artisan update instruction:
"$instruction"''',
        },
      ],
      'temperature': 0.2,
      'response_format': {'type': 'json_object'},
    };

    final response = await http
        .post(uri, headers: headers, body: jsonEncode(payload))
        .timeout(AppConstants.apiTimeout);

    if (response.statusCode != 200) {
      throw Exception(
        'Qwen update failed (${response.statusCode}): ${response.body}',
      );
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = body['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('Qwen returned empty choices.');
    }
    final content = choices.first['message']?['content'] as String?;
    if (content == null || content.isEmpty) {
      throw Exception('Qwen message content was empty.');
    }

    final cleanJson = content
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .trim();

    final j = jsonDecode(cleanJson) as Map<String, dynamic>;

    final updatedMaterials = (j['materials'] is List)
        ? (j['materials'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList()
        : currentItem.craftAttributes?.materials ?? <String>[];

    final updatedLaborDays =
        _parseInt(j['labor_days']) ??
        currentItem.craftAttributes?.laborDays ??
        1;
    final updatedRawCost =
        _parseInt(j['raw_material_cost']) ??
        currentItem.pricing?.rawMaterialCost ??
        100;
    final updatedSellingPrice =
        _parseInt(j['selling_price']) ?? currentItem.pricing?.fairPrice ?? 350;

    final updatedPricing = PricingCorridor.compute(
      rawMaterialCost: updatedRawCost,
      laborDays: updatedLaborDays,
      sellerProposedPrice: updatedSellingPrice,
    );

    final newTitleEn =
        (j['title_en']?.toString().trim().isNotEmpty == true)
            ? j['title_en'].toString().trim()
            : (currentItem.titleEn ?? '').trim();
    final newTitleHi =
        (j['title_hi']?.toString().trim().isNotEmpty == true)
            ? j['title_hi'].toString().trim()
            : (currentItem.titleHi ?? '').trim();
    final newDescEn =
        (j['description_en']?.toString().trim().isNotEmpty == true)
            ? j['description_en'].toString().trim()
            : (currentItem.descriptionEn ?? '').trim();
    final newDescHi =
        (j['description_hi']?.toString().trim().isNotEmpty == true)
            ? j['description_hi'].toString().trim()
            : (currentItem.descriptionHi ?? '').trim();

    final locMaps = await buildUpdatedLocalizedMaps(
      oldItem: currentItem,
      newTitleEn: newTitleEn,
      newTitleHi: newTitleHi,
      newDescEn: newDescEn,
      newDescHi: newDescHi,
      targetLanguages: targetLanguages,
      bhashiniService: _bhashiniService,
    );

    return currentItem.copyWith(
      titleEn: newTitleEn,
      titleHi: newTitleHi,
      descriptionEn: newDescEn,
      descriptionHi: newDescHi,
      localizedTitles: locMaps.titles,
      localizedDescriptions: locMaps.descriptions,
      craftAttributes: (currentItem.craftAttributes ?? const CraftAttributes())
          .copyWith(
            category:
                j['category']?.toString() ??
                currentItem.craftAttributes?.category,
            materials: updatedMaterials.isNotEmpty
                ? updatedMaterials
                : currentItem.craftAttributes?.materials,
            laborDays: updatedLaborDays,
            dimensions:
                j['dimensions']?.toString() ??
                currentItem.craftAttributes?.dimensions,
            weight:
                j['weight']?.toString() ?? currentItem.craftAttributes?.weight,
            netQuantity:
                j['net_quantity']?.toString() ??
                currentItem.craftAttributes?.netQuantity,
          ),
      pricing: updatedPricing,
    );
  }

  CatalogItem _applyHeuristicUpdate(
    CatalogItem currentItem,
    String instruction,
  ) {
    final lower = instruction.toLowerCase();
    int? newPrice;
    final numMatch = RegExp(r'\d+').firstMatch(instruction);
    if (numMatch != null &&
        (lower.contains('price') ||
            lower.contains('कीमत') ||
            lower.contains('रुपये') ||
            lower.contains('₹') ||
            lower.contains('रुपया'))) {
      newPrice = int.tryParse(numMatch.group(0)!);
    }

    if (newPrice == null || newPrice <= 0) {
      throw Exception(
        'Could not apply update automatically. Please check QWEN_API_KEY or use the Edit Form.',
      );
    }

    final newPricing = PricingCorridor.compute(
      rawMaterialCost: currentItem.pricing?.rawMaterialCost ?? 100,
      laborDays: currentItem.pricing?.laborDays ?? 1,
      sellerProposedPrice: newPrice,
    );

    return currentItem.copyWith(pricing: newPricing);
  }

  // ── Bhashini Cloud (direct client-side calls, no backend) ────────

  final BhashiniService _bhashiniService = BhashiniService();

  Future<CatalogProcessResult> _processViaBhashini({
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
    // Stage 0: Reuse early capture-time raw/studio/System 2 results when present,
    // otherwise upload primary raw photo & execute BiRefNet + System 2 now.
    onStageComplete?.call(0);
    String? liveStudioUrl =
        (precomputedStudioUrl != null && precomputedStudioUrl.isNotEmpty)
            ? precomputedStudioUrl
            : null;
    String? liveRawUrl =
        (precomputedRawUrl != null && precomputedRawUrl.isNotEmpty)
            ? precomputedRawUrl
            : null;
    Future<System2StatusResult?>? system2Future;
    if (precomputedSystem2 != null && precomputedSystem2.isCompleted) {
      system2Future = Future.value(precomputedSystem2);
    }

    final liveRawGalleryUrls = <String>[];
    final liveProcessedGalleryUrls = <String>[];
    final extraGallery = (galleryImagePaths ?? const <String>[])
        .where((p) => p.isNotEmpty && p != imagePath)
        .toList();
    final needsKagglePrimary =
        imagePath.isNotEmpty && (liveStudioUrl == null || system2Future == null);
    final kaggleOnline =
        (needsKagglePrimary || extraGallery.isNotEmpty) &&
        await isKaggleHealthy();

    if (imagePath.isNotEmpty) {
      if (liveRawUrl == null) {
        try {
          final rawUpload = await uploadImageWithDetails(
            imagePath,
            imageType: 'raw',
            catalogId: catalogId,
            baseUrl: AppConstants.bppBackendUrl,
          );
          liveRawUrl = rawUpload?.rawImageUrl ?? rawUpload?.url;
          debugPrint('[LiveApiService] Render raw upload URL: $liveRawUrl');
        } catch (e) {
          debugPrint('[LiveApiService] Raw upload error: $e');
        }
      }

      if (kaggleOnline) {
        if (liveStudioUrl == null) {
          try {
            debugPrint(
              '[LiveApiService] Invoking Kaggle BiRefNet for image: $imagePath',
            );
            liveStudioUrl = await processImageWithKaggle(
              imagePath,
              catalogId: catalogId,
              imageType: 'studio',
            );
            if (liveStudioUrl == liveRawUrl ||
                (liveStudioUrl?.contains('/raw-craft-images/') ?? false)) {
              liveStudioUrl = null;
            }
            debugPrint(
              '[LiveApiService] Kaggle BiRefNet studio: $liveStudioUrl',
            );
          } catch (e) {
            debugPrint('[LiveApiService] BiRefNet processing error: $e');
          }
        }
        if (system2Future == null &&
            liveStudioUrl != null &&
            liveStudioUrl.isNotEmpty &&
            catalogId != null &&
            catalogId.isNotEmpty &&
            _system2BaseUrl.isNotEmpty) {
          system2Future = _pollSystem2UntilReady(catalogId);
        }
      } else {
        debugPrint(
          '[LiveApiService] Kaggle GPU offline; skipping studio image for background sync later.',
        );
      }
    }

    // 3. Batch-upload every additional raw photo to `raw-craft-images`, and process via
    // Kaggle into `processed-craft-images` ONLY when Kaggle GPU is online.
    for (int i = 0; i < extraGallery.length; i++) {
      final gPath = extraGallery[i];
      String rawSaved = gPath;
      try {
        final rawUpload = await uploadImageWithDetails(
          gPath,
          imageType: 'raw_gallery_$i',
          catalogId: catalogId,
          baseUrl: AppConstants.bppBackendUrl,
        );
        final rawUrl = rawUpload?.rawImageUrl ?? rawUpload?.url;
        if (rawUrl != null && rawUrl.isNotEmpty) {
          rawSaved = rawUrl;
        }
      } catch (e) {
        debugPrint('[LiveApiService] Raw gallery $i upload error: $e');
      }
      liveRawGalleryUrls.add(rawSaved);

      if (kaggleOnline) {
        try {
          final processedUrl = await processImageWithKaggle(
            gPath,
            catalogId: catalogId,
            imageType: 'gallery_$i',
          );
          if (processedUrl != null &&
              processedUrl.isNotEmpty &&
              processedUrl != rawSaved &&
              !processedUrl.contains('/raw-craft-images/') &&
              !liveProcessedGalleryUrls.contains(processedUrl)) {
            liveProcessedGalleryUrls.add(processedUrl);
          }
        } catch (e) {
          debugPrint('[LiveApiService] Gallery $i BiRefNet error: $e');
        }
      }
    }

    final List<String> segments = [];
    final List<String> nativeSegments = [];

    // Step 1: Transcribe multi-step audios or single audioPath via Groq Whisper STT
    final audiosToTranscribe = (audioPaths != null && audioPaths.isNotEmpty)
        ? audioPaths
        : (audioPath.isNotEmpty ? [audioPath] : <String>[]);

    for (int i = 0; i < audiosToTranscribe.length; i++) {
      final p = audiosToTranscribe[i];
      if (p.isNotEmpty) {
        try {
          final text = await transcribeAudio(
            p,
            sourceLanguage: voiceLanguage,
          );
          if (text.isNotEmpty) {
            nativeSegments.add(text);
            segments.add('Step ${i + 1}: $text');
          }
        } catch (e) {
          debugPrint('[LiveApiService] Step $i transcription error: $e');
        }
      }
    }

    if (manualDimensions != null && manualDimensions.isNotEmpty) {
      segments.add(
        'Dimensions & Quantity: $manualDimensions',
      );
    }

    String transcriptForQwen = segments.join('. ').trim();
    final nativeTranscript = nativeSegments.join('. ').trim();

    if (transcriptForQwen.isEmpty) {
      transcriptForQwen =
          'Handmade artisan craft with natural raw materials, traditional skills, and delicate craftwork.';
    }

    // Stage 1: voice transcription done
    onStageComplete?.call(1);

    // Step 2: Extract structured catalog with Qwen
    final useQwen = AppConstants.aiExtractionProvider.contains('qwen');

    CatalogProcessResult result;
    if (useQwen && AppConstants.qwenApiKey.isNotEmpty) {
      try {
        final extracted = await _extractWithQwen(transcriptForQwen);
        result = resultFromQwenExtraction(
          extracted,
          descHiFallback: nativeTranscript.isNotEmpty
              ? nativeTranscript
              : transcriptForQwen,
          studioImagePath: liveStudioUrl,
          rawImagePath: liveRawUrl ?? (imagePath.isNotEmpty ? imagePath : null),
        );
      } catch (e) {
        debugPrint('[AI] Qwen extraction error: $e');
        result = _buildFallbackProcessResult(
          transcript: nativeTranscript.isNotEmpty
              ? nativeTranscript
              : transcriptForQwen,
          liveStudioUrl: liveStudioUrl,
          rawImagePath: liveRawUrl ?? (imagePath.isNotEmpty ? imagePath : null),
        );
      }
    } else {
      result = _buildFallbackProcessResult(
        transcript: nativeTranscript.isNotEmpty
            ? nativeTranscript
            : transcriptForQwen,
        liveStudioUrl: liveStudioUrl,
        rawImagePath: liveRawUrl ?? (imagePath.isNotEmpty ? imagePath : null),
      );
    }

    final storedTranscript =
        nativeTranscript.isNotEmpty ? nativeTranscript : transcriptForQwen;
    result = result.copyWith(voiceTranscript: storedTranscript);

    if (system2Future != null) {
      final s2Result = await system2Future;
      if (s2Result != null) {
        result = mergeSystem2IntoProcessResult(
          result,
          catalogId: catalogId,
          system2: s2Result,
        );
        if (s2Result.isCompleted) {
          final seedItem = CatalogItem(
            id: result.catalogId ?? catalogId ?? 'craft',
            createdAt: DateTime.now(),
            titleEn: result.titleEn,
            titleHi: result.titleHi,
            descriptionEn: result.descriptionEn,
            descriptionHi: result.descriptionHi,
            craftAttributes: result.craftAttributes,
            pricing: result.pricing,
            certificationSeals: s2Result.certificationSeals,
            craftTechniques: s2Result.craftTechniques,
            catalogSpecs: s2Result.catalogSpecs,
            voiceTranscript: storedTranscript,
          );
          final enriched = await synthesizeRichDescription(
            item: seedItem,
            system2: s2Result,
            targetLanguages: {
              primaryLanguage,
              ?secondaryLanguage,
              'hi',
              'en',
            }.where((c) => c.isNotEmpty).toList(),
          );
          result = result.copyWith(
            titleEn: enriched.titleEn,
            titleHi: enriched.titleHi,
            descriptionEn: enriched.descriptionEn,
            descriptionHi: enriched.descriptionHi,
            localizedTitles: enriched.localizedTitles,
            localizedDescriptions: enriched.localizedDescriptions,
          );
        }
      }
    }

    // Populate localizedTitles & localizedDescriptions for selected languages
    final locTitles = <String, String>{
      ...result.localizedTitles,
      if (result.titleEn != null && result.titleEn!.trim().isNotEmpty)
        'en': result.titleEn!.trim(),
      if (result.titleHi != null && result.titleHi!.trim().isNotEmpty)
        'hi': result.titleHi!.trim(),
    };
    final locDescs = <String, String>{
      ...result.localizedDescriptions,
      if (result.descriptionEn != null && result.descriptionEn!.trim().isNotEmpty)
        'en': result.descriptionEn!.trim(),
      if (result.descriptionHi != null && result.descriptionHi!.trim().isNotEmpty)
        'hi': result.descriptionHi!.trim(),
    };

    if (AppConstants.bhashiniApiKey.isNotEmpty) {
      for (final targetLang in {
        primaryLanguage,
        ?secondaryLanguage,
      }) {
        if (targetLang.isEmpty ||
            targetLang == 'en' ||
            targetLang == 'hi') {
          continue;
        }
        if (!locTitles.containsKey(targetLang) &&
            result.titleEn != null &&
            result.titleEn!.isNotEmpty) {
          try {
            locTitles[targetLang] = await _bhashiniService.translate(
              result.titleEn!,
              sourceLanguage: 'en',
              targetLanguage: targetLang,
            );
          } catch (_) {}
        }
        if (!locDescs.containsKey(targetLang) &&
            result.descriptionEn != null &&
            result.descriptionEn!.isNotEmpty) {
          try {
            locDescs[targetLang] = await _bhashiniService.translate(
              result.descriptionEn!,
              sourceLanguage: 'en',
              targetLanguage: targetLang,
            );
          } catch (_) {}
        }
      }
    }

    onStageComplete?.call(2);
    return result.copyWith(
      localizedTitles: locTitles,
      localizedDescriptions: locDescs,
      rawGalleryImages: liveRawGalleryUrls,
      galleryImages: liveProcessedGalleryUrls,
      catalogId: catalogId,
    );
  }

  /// Resolves active System 2 GPU server root (Kaggle GPU when configured, or
  /// localhost dev server when pointing directly at local ai_backend).
  static String get _system2BaseUrl {
    if (AppConstants.kaggleUrl.isNotEmpty) return AppConstants.kaggleUrl;
    final bpp = AppConstants.bppBackendUrl;
    if (bpp.contains('localhost') || bpp.contains('127.0.0.1')) return bpp;
    return '';
  }

  /// Merges System 2 Visual Catalog Intelligence (title, description, ONDC
  /// taxonomy, materials, seals, craft techniques, MCQs) onto [base] while
  /// retaining spoken pricing and voice-extracted craft metadata.
  static CatalogProcessResult mergeSystem2IntoProcessResult(
    CatalogProcessResult base, {
    String? catalogId,
    System2StatusResult? system2,
  }) {
    if (system2 == null) {
      return base.copyWith(catalogId: catalogId ?? base.catalogId);
    }

    final existingAttrs = base.craftAttributes;
    final s2Materials = system2.materialNames;
    final mergedAttrs =
        existingAttrs?.copyWith(
          category:
              (system2.ondcCategory != null && system2.ondcCategory!.isNotEmpty)
                  ? system2.ondcCategory
                  : existingAttrs.category,
          categoryId:
              (system2.domainCode != null && system2.domainCode!.isNotEmpty)
                  ? system2.domainCode
                  : existingAttrs.categoryId,
          materials: s2Materials.isNotEmpty ? s2Materials : existingAttrs.materials,
          genericName:
              (system2.apparentProduct != null &&
                      system2.apparentProduct!.isNotEmpty)
                  ? system2.apparentProduct
                  : existingAttrs.genericName,
        ) ??
        CraftAttributes(
          category: system2.ondcCategory ?? 'Handmade Craft',
          categoryId: system2.domainCode ?? 'ONDC:RET12',
          materials: s2Materials.isNotEmpty
              ? s2Materials
              : const ['Natural Artisan Materials'],
          genericName: system2.apparentProduct,
        );

    final existingDescEn = base.descriptionEn?.trim();
    final s2DescEn = system2.descriptionEn?.trim();
    final chosenDescEn =
        (existingDescEn != null && existingDescEn.isNotEmpty)
            ? existingDescEn
            : ((s2DescEn != null && s2DescEn.isNotEmpty) ? s2DescEn : null);

    return CatalogProcessResult(
      titleEn: (system2.titleEn != null && system2.titleEn!.trim().isNotEmpty)
          ? system2.titleEn!.trim()
          : base.titleEn,
      titleHi: base.titleHi,
      descriptionEn: chosenDescEn,
      descriptionHi: base.descriptionHi,
      localizedTitles: base.localizedTitles,
      localizedDescriptions: base.localizedDescriptions,
      craftAttributes: mergedAttrs,
      pricing: base.pricing,
      studioImagePath: base.studioImagePath,
      rawImagePath: base.rawImagePath,
      rawGalleryImages: base.rawGalleryImages,
      galleryImages: base.galleryImages,
      audioReadbackPath: base.audioReadbackPath,
      spokenPrice: base.spokenPrice,
      spokenQuantity: base.spokenQuantity,
      catalogId: catalogId ?? system2.productId,
      system2Result: system2,
      voiceTranscript: base.voiceTranscript,
    );
  }

  /// Combines the seller's voice narrative with verified System 2 visual attributes
  /// (materials, techniques, seals, specs) and localizes across [targetLanguages].
  @override
  Future<CatalogItem> synthesizeRichDescription({
    required CatalogItem item,
    System2StatusResult? system2,
    List<String> targetLanguages = const [],
  }) async {
    final baseTitleEn = (system2?.titleEn?.trim().isNotEmpty == true)
        ? system2!.titleEn!.trim()
        : (item.titleEn?.trim() ?? '');
    String newTitleEn = baseTitleEn;
    String newTitleHi = item.titleHi?.trim() ?? '';
    String newDescEn = '';
    String newDescHi = '';

    final voiceStory = (item.voiceTranscript?.trim().isNotEmpty == true)
        ? item.voiceTranscript!.trim()
        : (item.descriptionEn?.trim() ?? '');
    final materials = (system2?.materialNames.isNotEmpty == true)
        ? system2!.materialNames
        : (item.craftAttributes?.materials ?? const <String>[]);
    final techniques = (system2?.craftTechniques.isNotEmpty == true)
        ? system2!.craftTechniques
        : item.craftTechniques;
    final seals = (system2?.hasTextAndSealsBlock == true)
        ? system2!.certificationSeals
        : item.certificationSeals;
    final specsMap = <String, dynamic>{
      ...item.catalogSpecs,
      ...?system2?.catalogSpecs,
    };

    if (AppConstants.qwenApiKey.isNotEmpty) {
      try {
        final contextPayload = {
          'product_name': system2?.apparentProduct ??
              item.craftAttributes?.genericName ??
              baseTitleEn,
          'title_en': baseTitleEn,
          'voice_narrative': voiceStory,
          'category': system2?.ondcCategory ?? item.craftAttributes?.category,
          'materials': materials,
          'craft_techniques': techniques,
          'primary_color': system2?.primaryColor,
          'certification_seals': seals,
          'dimensions': item.craftAttributes?.dimensions,
          'net_quantity': item.craftAttributes?.netQuantity,
          'catalog_specs': specsMap,
        };
        final j = await _postQwenJson(
          _qwenSynthesisInstruction,
          jsonEncode(contextPayload),
        );
        final qTitleEn = _nonEmpty(j['title_en']);
        final qTitleHi = _nonEmpty(j['title_hi']);
        final qDescEn = _nonEmpty(j['description_en']);
        final qDescHi = _nonEmpty(j['description_hi']);
        if (qTitleEn != null) newTitleEn = qTitleEn;
        if (qTitleHi != null) newTitleHi = qTitleHi;
        if (qDescEn != null) newDescEn = qDescEn;
        if (qDescHi != null) newDescHi = qDescHi;
      } catch (e) {
        debugPrint('[LiveApiService] Rich description synthesis fallback: $e');
      }
    }

    if (newDescEn.isEmpty) {
      newDescEn = _composeDeterministicDescriptionEn(
        item: item,
        system2: system2,
        materials: materials,
        techniques: techniques,
        seals: seals,
        specsMap: specsMap,
      );
    }

    if (newTitleHi.isEmpty &&
        newTitleEn.isNotEmpty &&
        AppConstants.bhashiniApiKey.isNotEmpty) {
      try {
        newTitleHi = await _bhashiniService.translate(
          newTitleEn,
          sourceLanguage: 'en',
          targetLanguage: 'hi',
        );
      } catch (_) {}
    }
    if (newDescHi.isEmpty &&
        newDescEn.isNotEmpty &&
        AppConstants.bhashiniApiKey.isNotEmpty) {
      try {
        newDescHi = await _bhashiniService.translate(
          newDescEn,
          sourceLanguage: 'en',
          targetLanguage: 'hi',
        );
      } catch (_) {}
    }
    if (newDescHi.isEmpty) {
      newDescHi = (item.descriptionHi?.trim().isNotEmpty == true)
          ? item.descriptionHi!.trim()
          : 'कुशल भारतीय कारीगर द्वारा पारंपरिक विधि से हस्तनिर्मित उत्कृष्ट शिल्प उत्पाद।';
    }

    final langs = <String>{
      ...item.localizedTitles.keys,
      ...item.localizedDescriptions.keys,
      ...targetLanguages,
    }.where((c) => c.isNotEmpty).toList();

    final locMaps = await buildUpdatedLocalizedMaps(
      oldItem: item,
      newTitleEn: newTitleEn,
      newTitleHi: newTitleHi,
      newDescEn: newDescEn,
      newDescHi: newDescHi,
      targetLanguages: langs,
      bhashiniService: _bhashiniService,
    );

    return item.copyWith(
      titleEn: newTitleEn.isNotEmpty ? newTitleEn : item.titleEn,
      titleHi: newTitleHi.isNotEmpty ? newTitleHi : item.titleHi,
      descriptionEn: newDescEn,
      descriptionHi: newDescHi,
      localizedTitles: locMaps.titles,
      localizedDescriptions: locMaps.descriptions,
    );
  }

  static String _composeDeterministicDescriptionEn({
    required CatalogItem item,
    System2StatusResult? system2,
    required List<String> materials,
    required List<String> techniques,
    required List<String> seals,
    required Map<String, dynamic> specsMap,
  }) {
    final parts = <String>[];
    final voiceDesc = item.descriptionEn?.trim();
    final visualCaption = system2?.descriptionEn?.trim();
    final productLabel =
        system2?.apparentProduct ?? item.titleEn ?? 'Handcrafted Artisan Item';

    if (voiceDesc != null &&
        voiceDesc.isNotEmpty &&
        voiceDesc != visualCaption &&
        !voiceDesc.startsWith('Handcrafted ') &&
        !voiceDesc.startsWith('Authentic handcrafted product made with')) {
      parts.add(voiceDesc.endsWith('.') ? voiceDesc : '$voiceDesc.');
    } else if (item.voiceTranscript != null &&
        item.voiceTranscript!.trim().isNotEmpty &&
        !item.voiceTranscript!.contains('Handmade artisan craft with natural')) {
      final v = item.voiceTranscript!.trim();
      parts.add(v.endsWith('.') ? v : '$v.');
    } else {
      parts.add(
        'Thoughtfully handcrafted $productLabel reflecting authentic Indian artisan skill and heritage craftsmanship.',
      );
    }

    final attrBits = <String>[
      if (materials.isNotEmpty) 'Crafted from ${materials.join(", ")}',
      if (techniques.isNotEmpty)
        'featuring ${techniques.map((t) => t.replaceAll("_", " ")).join(", ")} detailing',
      if (system2?.primaryColor != null && system2!.primaryColor!.isNotEmpty)
        'in ${system2.primaryColor} tones',
    ];
    if (attrBits.isNotEmpty) {
      parts.add('${attrBits.join(' ')}.');
    }

    final specParts = <String>[
      if (item.craftAttributes?.dimensions?.trim().isNotEmpty == true)
        'Dimensions: ${item.craftAttributes!.dimensions!.trim()}',
      for (final e in specsMap.entries)
        if (e.value != null &&
            e.value.toString().trim().isNotEmpty &&
            !e.key.startsWith('verify_'))
          '${e.key.replaceAll("_", " ")}: ${e.value}',
      if (seals.isNotEmpty) 'Verified marks: ${seals.join(", ")}',
    ];
    if (specParts.isNotEmpty) {
      parts.add('${specParts.join(' · ')}.');
    } else if (visualCaption != null &&
        visualCaption.isNotEmpty &&
        !parts.join(' ').contains(visualCaption)) {
      parts.add(visualCaption.endsWith('.') ? visualCaption : '$visualCaption.');
    }

    return parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Future<System2StatusResult?> _pollSystem2UntilReady(
    String productId, {
    int maxAttempts = 8,
    Duration pollInterval = const Duration(milliseconds: 1200),
  }) async {
    bool triggered = false;
    for (int i = 0; i < maxAttempts; i++) {
      final res = await getSystem2Status(productId);
      if (res != null) {
        if (res.isTerminal || i == maxAttempts - 1) return res;
      } else if (!triggered) {
        triggered = true;
        await triggerSystem2Analysis(productId: productId);
      }
      await Future.delayed(pollInterval);
    }
    return null;
  }

  @override
  Future<bool> triggerSystem2Analysis({
    required String productId,
    bool force = false,
    bool translateHomeDecorForGateway = false,
  }) async {
    final baseUrl = _system2BaseUrl;
    if (baseUrl.isEmpty || productId.isEmpty) return false;
    try {
      final uri = Uri.parse('$baseUrl/api/v1/system2/analyze');
      final response = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'bypass-tunnel-reminder': 'true',
            },
            body: jsonEncode({
              'product_id': productId,
              'force': force,
              'run_duplicate_check': true,
              'run_escalation': true,
              'translate_home_decor_for_gateway': translateHomeDecorForGateway,
            }),
          )
          .timeout(AppConstants.apiTimeout);
      return response.statusCode == 200 || response.statusCode == 202;
    } catch (e) {
      debugPrint('[LiveApiService] triggerSystem2Analysis failed: $e');
      return false;
    }
  }

  @override
  Future<System2StatusResult?> getSystem2Status(String productId) async {
    final baseUrl = _system2BaseUrl;
    if (baseUrl.isEmpty || productId.isEmpty) return null;
    try {
      final uri = Uri.parse('$baseUrl/api/v1/system2/status/$productId');
      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'bypass-tunnel-reminder': 'true',
            },
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return System2StatusResult.fromJson(decoded);
      }
    } catch (e) {
      debugPrint('[LiveApiService] getSystem2Status failed: $e');
    }
    return null;
  }

  @override
  Future<System2StatusResult?> submitSystem2McqAnswers({
    required String productId,
    required Map<String, dynamic> answers,
  }) async {
    final baseUrl = _system2BaseUrl;
    if (baseUrl.isEmpty || productId.isEmpty) return null;
    try {
      final uri = Uri.parse('$baseUrl/api/v1/system2/verify/$productId');
      final response = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'bypass-tunnel-reminder': 'true',
            },
            body: jsonEncode({'answers': answers}),
          )
          .timeout(AppConstants.apiTimeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return System2StatusResult.fromJson(decoded);
      }
      debugPrint(
        '[LiveApiService] submitSystem2McqAnswers HTTP ${response.statusCode}: ${response.body}',
      );
    } catch (e) {
      debugPrint('[LiveApiService] submitSystem2McqAnswers failed: $e');
    }
    return null;
  }

  CatalogProcessResult _buildFallbackProcessResult({
    required String transcript,
    String? liveStudioUrl,
    String? rawImagePath,
  }) {
    return CatalogProcessResult(
      titleEn: 'Handcrafted Artisan Item',
      titleHi: 'हस्तनिर्मित शिल्प उत्पाद',
      descriptionEn:
          'Authentic handcrafted product made with traditional techniques and generational artisan skill.',
      descriptionHi: transcript.isNotEmpty
          ? transcript
          : 'कुशल कारीगर द्वारा पारंपरिक विधि से हस्तनिर्मित उत्कृष्ट उत्पाद।',
      craftAttributes: const CraftAttributes(
        category: 'Handmade Craft',
        materials: ['Natural Artisan Materials'],
        laborDays: 1,
        clusterLocation: 'India Craft Cluster',
        artisanName: 'BazaarSetu Artisan',
        countryOfOrigin: 'IND',
      ),
      pricing: PricingCorridor.compute(
        rawMaterialCost: 100,
        laborDays: 1,
        sellerProposedPrice: 350,
      ),
      studioImagePath: liveStudioUrl,
      rawImagePath: rawImagePath,
      spokenQuantity: 1,
    );
  }

  Future<Map<String, dynamic>> _postQwenJson(
    String systemInstruction,
    String userContent,
  ) async {
    final apiKey = AppConstants.qwenApiKey;
    final model = AppConstants.qwenModel;
    final uri = Uri.parse(AppConstants.qwenApiUrl);

    final headers = {
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
    };

    final payload = {
      'model': model,
      'messages': [
        {'role': 'system', 'content': systemInstruction},
        {'role': 'user', 'content': userContent},
      ],
      'temperature': 0.2,
      'response_format': {'type': 'json_object'},
    };

    final response = await http
        .post(uri, headers: headers, body: jsonEncode(payload))
        .timeout(AppConstants.apiTimeout);

    if (response.statusCode != 200) {
      throw Exception(
        'Qwen request failed (${response.statusCode}): ${response.body}',
      );
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = body['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('Qwen returned empty choices.');
    }
    final content = choices.first['message']?['content'] as String?;
    if (content == null || content.isEmpty) {
      throw Exception('Qwen message content was empty.');
    }

    final cleanJson = content
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .trim();

    return jsonDecode(cleanJson) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _extractWithQwen(String transcript) async {
    final userPrompt = transcript.isNotEmpty
        ? transcript
        : 'Handmade artisan craft with natural raw materials and traditional technique.';
    return _postQwenJson(_qwenSystemInstruction, userPrompt);
  }

  static String? _nonEmpty(dynamic v) {
    final s = v?.toString().trim();
    return (s != null && s.isNotEmpty && s.toLowerCase() != 'null') ? s : null;
  }

  static CatalogProcessResult resultFromQwenExtraction(
    Map<String, dynamic> j, {
    required String descHiFallback,
    String? studioImagePath,
    String? rawImagePath,
  }) {
    final commodity = _nonEmpty(j['commodity_name']);
    final craftType = _nonEmpty(j['craft_type']);
    final material = _nonEmpty(j['material']);
    final workType = _nonEmpty(j['work_type']);
    final netQty = _nonEmpty(j['net_quantity']) ?? '1 unit';
    final location =
        _nonEmpty(j['cluster_location']) ?? 'Pune Rural Cluster, Maharashtra';

    final pricingInputs = j['pricing_inputs'] is Map
        ? (j['pricing_inputs'] as Map)
        : {};
    final laborDays = _parseInt(pricingInputs['labor_days']) ?? 1;
    final rawCost = _parseInt(pricingInputs['raw_material_cost']) ?? 100;

    final spokenPrice = _parseInt(j['spoken_price']);
    final spokenQty = _parseInt(j['spoken_quantity']);
    final dimensions = _nonEmpty(j['dimensions']);
    final weight = _nonEmpty(j['weight']);

    final pricing = PricingCorridor.compute(
      rawMaterialCost: rawCost,
      laborDays: laborDays,
      itemsProduced: (spokenQty != null && spokenQty > 0) ? spokenQty : 1,
      sellerProposedPrice: spokenPrice ?? 0,
    );

    final titleEn =
        _nonEmpty(j['title_en']) ??
        (craftType != null && commodity != null
            ? '$craftType $commodity'
            : (commodity != null ? 'Handmade $commodity' : 'Handcrafted Artisan Item'));
    final titleHi = _nonEmpty(j['title_hi']) ?? 'हस्तनिर्मित उत्पाद';
    final descEn =
        _nonEmpty(j['description_en']) ??
        'Authentic handcrafted ${commodity ?? 'product'} made with traditional techniques.${workType != null ? " Technique: $workType." : ""} ${material != null ? "Crafted from $material" : "Crafted with natural materials"} by generational artisans.';
    final descHi =
        _nonEmpty(j['description_hi']) ??
        (descHiFallback.trim().isNotEmpty
            ? descHiFallback.trim()
            : 'पारंपरिक कारीगरी द्वारा निर्मित सुंदर हस्तशिल्प उत्पाद।');

    final materialsList = <String>[];
    if (material != null && material.isNotEmpty) {
      materialsList.addAll(
        material.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty),
      );
    }
    if (materialsList.isEmpty) {
      materialsList.add('Natural Clay & Earth');
    }

    return CatalogProcessResult(
      titleEn: titleEn,
      titleHi: titleHi,
      descriptionEn: descEn,
      descriptionHi: descHi,
      craftAttributes: CraftAttributes(
        category: craftType ?? 'Terracotta Pottery',
        materials: materialsList,
        laborDays: laborDays,
        clusterLocation: location,
        artisanName: 'Savita Patil',
        countryOfOrigin: 'IND',
        dimensions: dimensions,
        weight: weight,
        netQuantity: netQty,
        genericName: commodity ?? 'Diya',
        timeToShip: 'PT24H',
        returnWindow: 'P7D',
        returnable: true,
        cancellable: true,
        availableOnCod: true,
      ),
      pricing: pricing,
      spokenPrice: spokenPrice,
      spokenQuantity: spokenQty,
      studioImagePath: studioImagePath,
      rawImagePath: rawImagePath,
    );
  }

  // ── Helpers ─────────────────────────────────────────────────────────────

  static int? parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is double) return v.round();
    return int.tryParse(v.toString());
  }

  static int? _parseInt(dynamic v) => parseInt(v);
}

// ─────────────────────────────────────────────────────────────────────────────
// QWEN SYSTEM INSTRUCTION (Strict Modality Partitioning)
// ─────────────────────────────────────────────────────────────────────────────

const String _qwenSystemInstruction = '''
You are an expert Indian artisan commerce assistant for BazaarSetu.
Given an English-translated voice transcript spoken by a rural artisan, craftsman, or local seller describing their product, extract the structured attributes and return ONLY a valid JSON object matching the exact schema below. Do not output markdown fences or explanatory text.

Schema:
{
  "commodity_name": "string (e.g. Diya, Saree, Kurta, Basket, Idol, Pickle, Spice)",
  "craft_type": "string (e.g. Terracotta Pottery, Handloom Silk, Dokra Metalcraft, Woodcarving)",
  "material": "string (comma-separated, e.g. Terracotta Clay, Pure Silk, Brass, Teakwood)",
  "work_type": "string or null (e.g. Hand-carved, Handwoven, Lost-wax cast, Embroidered)",
  "net_quantity": "string (e.g. 1 unit, 500g, 6.2 meters, or 1 unit by default)",
  "cluster_location": "string or null (e.g. Pune, Chanderi, Bastar, Jaipur if mentioned)",
  "dimensions": "string or null (e.g. 5x5 inches, 10x6 inches, 2.5 meters, or null if unknown)",
  "weight": "string or null (e.g. 250g, 1.2kg, 500 grams, or null if unknown)",
  "title_en": "SEO-friendly attractive product title in English (max 70 chars)",
  "title_hi": "Simple, natural, conversational Hindi product title in Devanagari script (use everyday words, NOT heavy or overly formal Sanskritized Hindi)",
  "description_en": "Engaging artisan storytelling description in English (80-120 words)",
  "description_hi": "Warm, natural artisan storytelling description in simple conversational Hindi (Devanagari). Use everyday spoken words, NOT formal or archaic Sanskritized terms.",
  "pricing_inputs": {
    "raw_material_cost": "integer or null (cost of raw materials mentioned by seller)",
    "labor_days": "integer or null (days or time taken to craft this item)"
  },
  "spoken_price": "integer or null (if seller explicitly states selling price, e.g. 350)",
  "spoken_quantity": "integer or null (if seller explicitly states count in stock, e.g. 5)"
}

Rules:
1. Extract numerical values as integers (e.g. 350, not "₹350").
2. If the seller does not state a price or quantity, return null for spoken_price and spoken_quantity.
3. Return ONLY the JSON object.
''';

const String _qwenSynthesisInstruction = '''
You are an expert Indian craft catalog copywriter for BazaarSetu ONDC.
Given JSON combining the artisan's voice story and verified visual product attributes (materials, craft techniques, color, certification seals, and confirmed specs), write a unified, rich product listing in English and simple conversational Hindi.

Return ONLY valid JSON:
{
  "title_en": "Concise SEO title (max 70 chars)",
  "title_hi": "Simple natural Hindi title in Devanagari",
  "description_en": "Rich 65-110 word description weaving together the artisan's craft story with exact materials, craft techniques, dimensions/specs, and verified marks.",
  "description_hi": "Warm natural Hindi description in Devanagari covering both the story and verified specs using everyday words."
}
Rules:
1. Never invent seals or facts that are not in the input JSON.
2. Output ONLY the JSON object.
''';
