import 'craft_attributes.dart';
import 'pricing_corridor.dart';
import 'system2_models.dart';

enum CatalogStatus { draft, storedLocally, published }

class CatalogItem {
  final String id;
  final DateTime createdAt;

  // Media
  final String? rawImagePath;
  final String? studioImagePath; // teammate's model output will go here
  final String? audioPath;
  final List<String> rawGalleryImages;
  final List<String> galleryImages;

  // Bilingual / Multilingual descriptors
  final String? titleEn;
  final String? titleHi;
  final String? descriptionEn;
  final String? descriptionHi;
  final Map<String, String> localizedTitles;
  final Map<String, String> localizedDescriptions;

  // Craft attributes
  final CraftAttributes? craftAttributes;

  // Pricing
  final PricingCorridor? pricing;

  // Inventory
  final int availableQuantity;

  // TTS readback URL/path (from Bhashini or flutter_tts)
  final String? audioReadbackPath;

  // Status
  final CatalogStatus status;

  // UI / Figma Display Enrichments
  final double rating;
  final int reviewCount;
  final int? mrp;
  final String? guildName;
  final String? craftTechnique;
  final String audioLanguage;
  final int audioDurationSeconds;

  // System 2 Visual Catalog Intelligence
  final String? system2Status; // queued | processing | completed | failed
  final String? exportDomainCode;
  final List<String> needsSellerReview;
  final List<String> certificationSeals;
  final List<String> craftTechniques;
  final List<System2Mcq> verificationQuestions;
  final List<System2DuplicateMatch> duplicateMatches;
  final Map<String, dynamic> catalogSpecs;
  final String? voiceTranscript;

  const CatalogItem({
    required this.id,
    required this.createdAt,
    this.rawImagePath,
    this.studioImagePath,
    this.audioPath,
    this.rawGalleryImages = const [],
    this.galleryImages = const [],
    this.titleEn,
    this.titleHi,
    this.descriptionEn,
    this.descriptionHi,
    this.localizedTitles = const {},
    this.localizedDescriptions = const {},
    this.craftAttributes,
    this.pricing,
    this.availableQuantity = 1,
    this.audioReadbackPath,
    this.status = CatalogStatus.draft,
    this.rating = 4.8,
    this.reviewCount = 128,
    this.mrp,
    this.guildName,
    this.craftTechnique,
    this.audioLanguage = 'Hindi',
    this.audioDurationSeconds = 24,
    this.system2Status,
    this.exportDomainCode,
    this.needsSellerReview = const [],
    this.certificationSeals = const [],
    this.craftTechniques = const [],
    this.verificationQuestions = const [],
    this.duplicateMatches = const [],
    this.catalogSpecs = const {},
    this.voiceTranscript,
  });

  CatalogItem copyWith({
    String? id,
    DateTime? createdAt,
    String? rawImagePath,
    String? studioImagePath,
    String? audioPath,
    List<String>? rawGalleryImages,
    List<String>? galleryImages,
    String? titleEn,
    String? titleHi,
    String? descriptionEn,
    String? descriptionHi,
    Map<String, String>? localizedTitles,
    Map<String, String>? localizedDescriptions,
    CraftAttributes? craftAttributes,
    PricingCorridor? pricing,
    int? availableQuantity,
    String? audioReadbackPath,
    CatalogStatus? status,
    double? rating,
    int? reviewCount,
    int? mrp,
    String? guildName,
    String? craftTechnique,
    String? audioLanguage,
    int? audioDurationSeconds,
    String? system2Status,
    String? exportDomainCode,
    List<String>? needsSellerReview,
    List<String>? certificationSeals,
    List<String>? craftTechniques,
    List<System2Mcq>? verificationQuestions,
    List<System2DuplicateMatch>? duplicateMatches,
    Map<String, dynamic>? catalogSpecs,
    String? voiceTranscript,
  }) {
    return CatalogItem(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      rawImagePath: rawImagePath ?? this.rawImagePath,
      studioImagePath: studioImagePath ?? this.studioImagePath,
      audioPath: audioPath ?? this.audioPath,
      rawGalleryImages: rawGalleryImages ?? this.rawGalleryImages,
      galleryImages: galleryImages ?? this.galleryImages,
      titleEn: titleEn ?? this.titleEn,
      titleHi: titleHi ?? this.titleHi,
      descriptionEn: descriptionEn ?? this.descriptionEn,
      descriptionHi: descriptionHi ?? this.descriptionHi,
      localizedTitles: localizedTitles ?? this.localizedTitles,
      localizedDescriptions:
          localizedDescriptions ?? this.localizedDescriptions,
      craftAttributes: craftAttributes ?? this.craftAttributes,
      pricing: pricing ?? this.pricing,
      availableQuantity: availableQuantity ?? this.availableQuantity,
      audioReadbackPath: audioReadbackPath ?? this.audioReadbackPath,
      status: status ?? this.status,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      mrp: mrp ?? this.mrp,
      guildName: guildName ?? this.guildName,
      craftTechnique: craftTechnique ?? this.craftTechnique,
      audioLanguage: audioLanguage ?? this.audioLanguage,
      audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
      system2Status: system2Status ?? this.system2Status,
      exportDomainCode: exportDomainCode ?? this.exportDomainCode,
      needsSellerReview: needsSellerReview ?? this.needsSellerReview,
      certificationSeals: certificationSeals ?? this.certificationSeals,
      craftTechniques: craftTechniques ?? this.craftTechniques,
      verificationQuestions:
          verificationQuestions ?? this.verificationQuestions,
      duplicateMatches: duplicateMatches ?? this.duplicateMatches,
      catalogSpecs: catalogSpecs ?? this.catalogSpecs,
      voiceTranscript: voiceTranscript ?? this.voiceTranscript,
    );
  }

  static String? _nonEmpty(dynamic v) {
    final s = v?.toString().trim();
    return (s != null && s.isNotEmpty) ? s : null;
  }

  String? titleFor(String code) {
    final t = localizedTitles[code]?.trim();
    if (t != null && t.isNotEmpty) return t;
    if (code == 'en') return _nonEmpty(titleEn);
    if (code == 'hi') return _nonEmpty(titleHi);
    return null;
  }

  String? descriptionFor(String code) {
    final d = localizedDescriptions[code]?.trim();
    if (d != null && d.isNotEmpty) return d;
    if (code == 'en') return _nonEmpty(descriptionEn);
    if (code == 'hi') return _nonEmpty(descriptionHi);
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'rawImagePath': rawImagePath,
    'studioImagePath': studioImagePath,
    'audioPath': audioPath,
    'rawGalleryImages': rawGalleryImages,
    'galleryImages': galleryImages,
    'titleEn': titleEn,
    'titleHi': titleHi,
    'descriptionEn': descriptionEn,
    'descriptionHi': descriptionHi,
    'localizedTitles': localizedTitles,
    'localizedDescriptions': localizedDescriptions,
    'craftAttributes': craftAttributes?.toJson(),
    'pricing': pricing?.toJson(),
    'availableQuantity': availableQuantity,
    'audioReadbackPath': audioReadbackPath,
    'status': status.name,
    'rating': rating,
    'reviewCount': reviewCount,
    'mrp': mrp,
    'guildName': guildName,
    'craftTechnique': craftTechnique,
    'audioLanguage': audioLanguage,
    'audioDurationSeconds': audioDurationSeconds,
    'system2Status': system2Status,
    'exportDomainCode': exportDomainCode,
    'needsSellerReview': needsSellerReview,
    'certificationSeals': certificationSeals,
    'craftTechniques': craftTechniques,
    'verificationQuestions':
        verificationQuestions.map((q) => q.toJson()).toList(),
    'duplicateMatches': duplicateMatches.map((d) => d.toJson()).toList(),
    'catalogSpecs': catalogSpecs,
    'voiceTranscript': voiceTranscript,
  };

  factory CatalogItem.fromJson(Map<String, dynamic> json) => CatalogItem(
    id: json['id'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    rawImagePath: json['rawImagePath'] as String?,
    studioImagePath: json['studioImagePath'] as String?,
    audioPath: json['audioPath'] as String?,
    rawGalleryImages:
        (json['rawGalleryImages'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    galleryImages:
        (json['galleryImages'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    titleEn: json['titleEn'] as String?,
    titleHi: json['titleHi'] as String?,
    descriptionEn: json['descriptionEn'] as String?,
    descriptionHi: json['descriptionHi'] as String?,
    localizedTitles:
        (json['localizedTitles'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(k, v.toString()),
        ) ??
        const {},
    localizedDescriptions:
        (json['localizedDescriptions'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(k, v.toString()),
        ) ??
        const {},
    craftAttributes: json['craftAttributes'] != null
        ? CraftAttributes.fromJson(
            json['craftAttributes'] as Map<String, dynamic>,
          )
        : null,
    pricing: json['pricing'] != null
        ? PricingCorridor.fromJson(json['pricing'] as Map<String, dynamic>)
        : null,
    availableQuantity: json['availableQuantity'] as int? ?? 1,
    audioReadbackPath: json['audioReadbackPath'] as String?,
    status: CatalogStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => CatalogStatus.draft,
    ),
    rating: (json['rating'] as num?)?.toDouble() ?? 4.8,
    reviewCount: json['reviewCount'] as int? ?? 128,
    mrp: json['mrp'] as int?,
    guildName: json['guildName'] as String?,
    craftTechnique: json['craftTechnique'] as String?,
    audioLanguage: json['audioLanguage'] as String? ?? 'Hindi',
    audioDurationSeconds: json['audioDurationSeconds'] as int? ?? 24,
    system2Status: json['system2Status'] as String?,
    exportDomainCode: json['exportDomainCode'] as String?,
    needsSellerReview:
        (json['needsSellerReview'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    certificationSeals:
        (json['certificationSeals'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    craftTechniques:
        (json['craftTechniques'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    verificationQuestions:
        (json['verificationQuestions'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(System2Mcq.fromJson)
            .toList() ??
        const [],
    duplicateMatches:
        (json['duplicateMatches'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(System2DuplicateMatch.fromJson)
            .toList() ??
        const [],
    catalogSpecs:
        json['catalogSpecs'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(
                json['catalogSpecs'] as Map<String, dynamic>,
              )
            : const {},
    voiceTranscript: _nonEmpty(json['voiceTranscript']),
  );

  factory CatalogItem.fromBppListing(Map<String, dynamic> raw) {
    final payloadMap = raw['payload'] is Map<String, dynamic>
        ? raw['payload'] as Map<String, dynamic>
        : null;
    final json = payloadMap != null ? {...raw, ...payloadMap} : raw;

    final catalogId =
        json['catalog_id'] as String? ??
        json['id'] as String? ??
        'craft_${DateTime.now().millisecondsSinceEpoch}';

    final floor = (json['floor_price'] as num?)?.toDouble() ?? 0.0;
    final fair = (json['fair_price'] as num?)?.toDouble() ?? 0.0;
    final premium = (json['premium_price'] as num?)?.toDouble() ?? 0.0;

    final materialsList = <String>[];
    if (json['materials'] is List) {
      for (final m in json['materials'] as List) {
        if (m != null) materialsList.add(m.toString());
      }
    }

    final rawImg =
        json['raw_image_url'] as String? ?? json['rawImagePath'] as String?;
    String? studioImg =
        json['studio_image_url'] as String? ??
        json['studioImagePath'] as String?;
    // Discard any legacy dummy saree fallback image, raw bucket URL, or raw duplicate
    if (studioImg != null &&
        (studioImg.isEmpty ||
            studioImg.contains('photo-1610030469983-98e550d6193c') ||
            studioImg.contains('/raw-craft-images/') ||
            studioImg == rawImg)) {
      studioImg = null;
    }

    final rawGalleryList = <String>[];
    final rawGallerySrc =
        json['raw_gallery_images'] ?? json['rawGalleryImages'];
    if (rawGallerySrc is List) {
      for (final g in rawGallerySrc) {
        if (g != null && g.toString().isNotEmpty) {
          final s = g.toString();
          if (!s.contains('photo-1610030469983-98e550d6193c') &&
              s != rawImg &&
              !rawGalleryList.contains(s)) {
            rawGalleryList.add(s);
          }
        }
      }
    }

    final galleryList = <String>[];
    final rawGallery = json['gallery_images'] ?? json['galleryImages'];
    if (rawGallery is List) {
      for (final g in rawGallery) {
        if (g != null && g.toString().isNotEmpty) {
          final s = g.toString();
          if (s.contains('photo-1610030469983-98e550d6193c') || s == rawImg) {
            continue;
          }
          final looksLikeRaw =
              s.contains('/raw-craft-images/') ||
              s.contains('_raw.') ||
              s.contains('_raw_') ||
              !s.startsWith('http');
          if (looksLikeRaw) {
            if (!rawGalleryList.contains(s)) rawGalleryList.add(s);
          } else if (!galleryList.contains(s)) {
            galleryList.add(s);
          }
        }
      }
    }

    final statusStr = (json['status'] as String?)?.toUpperCase();
    final restoredStatus = (statusStr == 'DRAFT' || statusStr == 'UNLISTED')
        ? CatalogStatus.draft
        : CatalogStatus.published;

    final rawLocTitles =
        json['localized_titles'] as Map<String, dynamic>? ??
        json['localizedTitles'] as Map<String, dynamic>?;
    final locTitles = <String, String>{
      if (rawLocTitles != null)
        for (final entry in rawLocTitles.entries)
          if (entry.value != null && entry.value.toString().trim().isNotEmpty)
            entry.key: entry.value.toString().trim(),
    };
    final rawLocDescs =
        json['localized_descriptions'] as Map<String, dynamic>? ??
        json['localizedDescriptions'] as Map<String, dynamic>?;
    final locDescs = <String, String>{
      if (rawLocDescs != null)
        for (final entry in rawLocDescs.entries)
          if (entry.value != null && entry.value.toString().trim().isNotEmpty)
            entry.key: entry.value.toString().trim(),
    };

    final rawCost = (json['raw_material_cost'] as num?)?.round();
    final laborDays = (json['labor_days'] as num?)?.toInt() ?? 1;

    return CatalogItem(
      id: catalogId,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      titleEn: _nonEmpty(json['title_en']) ?? _nonEmpty(json['titleEn']),
      titleHi: _nonEmpty(json['title_hi']) ?? _nonEmpty(json['titleHi']),
      descriptionEn:
          _nonEmpty(json['description_en']) ?? _nonEmpty(json['descriptionEn']),
      descriptionHi:
          _nonEmpty(json['description_hi']) ?? _nonEmpty(json['descriptionHi']),
      voiceTranscript:
          _nonEmpty(json['voice_transcript']) ?? _nonEmpty(json['voiceTranscript']),
      localizedTitles: locTitles,
      localizedDescriptions: locDescs,
      rawImagePath: rawImg,
      studioImagePath: studioImg,
      rawGalleryImages: rawGalleryList,
      galleryImages: galleryList,
      availableQuantity:
          (json['available_qty'] as num?)?.toInt() ??
          (json['availableQuantity'] as num?)?.toInt() ??
          1,
      status: restoredStatus,
      craftTechnique:
          json['craft_technique'] as String? ?? json['craftTechnique'] as String?,
      craftAttributes: CraftAttributes(
        category:
            json['craft_category'] as String? ??
            json['category'] as String? ??
            'Handicrafts',
        categoryId: json['category_id'] as String? ?? 'ONDC:RET12',
        artisanName: json['artisan_name'] as String? ?? 'BazaarSetu Artisan',
        clusterLocation:
            json['cluster_name'] as String? ?? 'Chanderi Handloom Cluster',
        materials: materialsList,
        dimensions: json['dimensions'] as String? ?? '',
        weight: json['weight'] as String?,
        netQuantity: json['net_quantity'] as String? ?? '1 unit',
        laborDays: laborDays,
      ),
      needsSellerReview:
          (json['needs_seller_review'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      certificationSeals:
          (json['certification_seals'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      craftTechniques:
          (json['craft_techniques'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      pricing: PricingCorridor(
        floorPrice: floor.round(),
        fairPrice: fair.round(),
        premiumPrice: premium.round(),
        rawMaterialCost: rawCost ?? (floor * 0.4).round(),
        laborDays: laborDays,
        dailyWageRate: 500,
        overheadPercent: 0.10,
        skillMultiplier: 1.0,
      ),
    );
  }
}
