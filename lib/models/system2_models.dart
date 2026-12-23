/// Models for BazarSetu System 2 Visual Catalog Intelligence
/// (`/api/v1/system2/analyze`, `/status/{id}`, `/verify/{id}`).
class System2McqOption {
  final String optionId;
  final String label;
  final dynamic value;
  final bool isModelPrediction;

  const System2McqOption({
    required this.optionId,
    required this.label,
    this.value,
    this.isModelPrediction = false,
  });

  factory System2McqOption.fromJson(Map<String, dynamic> json) {
    return System2McqOption(
      optionId: json['option_id']?.toString() ?? json['optionId']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      value: json['value'],
      isModelPrediction:
          (json['is_model_prediction'] ?? json['isModelPrediction']) == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'option_id': optionId,
        'label': label,
        'value': value,
        'is_model_prediction': isModelPrediction,
      };
}

class System2Mcq {
  final String questionId;
  final String targetField;
  final String purpose; // 'verify_prediction' | 'complete_catalog'
  final String questionText;
  final List<System2McqOption> options;
  final bool allowMultiple;
  final bool allowCustomInput;
  final String? defaultOptionId;
  final bool required;

  const System2Mcq({
    required this.questionId,
    required this.targetField,
    required this.purpose,
    required this.questionText,
    this.options = const [],
    this.allowMultiple = false,
    this.allowCustomInput = true,
    this.defaultOptionId,
    this.required = true,
  });

  factory System2Mcq.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'] as List<dynamic>? ?? const [];
    return System2Mcq(
      questionId:
          json['question_id']?.toString() ?? json['questionId']?.toString() ?? '',
      targetField:
          json['target_field']?.toString() ?? json['targetField']?.toString() ?? '',
      purpose: json['purpose']?.toString() ?? 'complete_catalog',
      questionText:
          json['question_text']?.toString() ?? json['questionText']?.toString() ?? '',
      options: rawOpts
          .whereType<Map<String, dynamic>>()
          .map(System2McqOption.fromJson)
          .toList(),
      allowMultiple:
          (json['allow_multiple'] ?? json['allowMultiple']) == true,
      allowCustomInput:
          (json['allow_custom_input'] ?? json['allowCustomInput']) != false,
      defaultOptionId:
          (json['default_option_id'] ?? json['defaultOptionId'])?.toString(),
      required: json['required'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'question_id': questionId,
        'target_field': targetField,
        'purpose': purpose,
        'question_text': questionText,
        'options': options.map((o) => o.toJson()).toList(),
        'allow_multiple': allowMultiple,
        'allow_custom_input': allowCustomInput,
        'default_option_id': defaultOptionId,
        'required': required,
      };
}

class System2DuplicateMatch {
  final String productId;
  final double similarity;
  final String titleEn;
  final String category;
  final String domainCode;
  final String thumbnailUrl;

  const System2DuplicateMatch({
    required this.productId,
    required this.similarity,
    this.titleEn = '',
    this.category = '',
    this.domainCode = '',
    this.thumbnailUrl = '',
  });

  factory System2DuplicateMatch.fromJson(Map<String, dynamic> json) {
    return System2DuplicateMatch(
      productId:
          json['product_id']?.toString() ?? json['productId']?.toString() ?? '',
      similarity: (json['similarity'] as num?)?.toDouble() ?? 0.0,
      titleEn: json['title_en']?.toString() ?? json['titleEn']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      domainCode:
          json['domain_code']?.toString() ?? json['domainCode']?.toString() ?? '',
      thumbnailUrl:
          json['thumbnail_url']?.toString() ?? json['thumbnailUrl']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'similarity': similarity,
        'title_en': titleEn,
        'category': category,
        'domain_code': domainCode,
        'thumbnail_url': thumbnailUrl,
      };
}

class Sam2TapPin {
  final double normX;
  final double normY;
  final bool isForeground;

  const Sam2TapPin({
    required this.normX,
    required this.normY,
    required this.isForeground,
  });

  Map<String, dynamic> toJson() => {
    'norm_x': normX,
    'norm_y': normY,
    'is_foreground': isForeground,
  };
}

class CutoutRefinementResult {
  final String catalogId;
  final String assetId;
  final String studioImageUrl;
  final String rawImageUrl;
  final String thumbnailUrl;
  final String methodUsed;
  final double latencyMs;
  final String sellerMessage;

  const CutoutRefinementResult({
    required this.catalogId,
    required this.assetId,
    required this.studioImageUrl,
    this.rawImageUrl = '',
    this.thumbnailUrl = '',
    this.methodUsed = 'SAM2_FP16',
    this.latencyMs = 0.0,
    this.sellerMessage = '',
  });

  factory CutoutRefinementResult.fromJson(Map<String, dynamic> json) {
    return CutoutRefinementResult(
      catalogId: json['catalog_id']?.toString() ?? '',
      assetId: json['asset_id']?.toString() ?? '',
      studioImageUrl: json['studio_image_url']?.toString() ?? '',
      rawImageUrl: json['raw_image_url']?.toString() ?? '',
      thumbnailUrl: json['thumbnail_url']?.toString() ?? '',
      methodUsed: json['method_used']?.toString() ?? 'SAM2_FP16',
      latencyMs: (json['latency_ms'] as num?)?.toDouble() ?? 0.0,
      sellerMessage: json['seller_message']?.toString() ?? '',
    );
  }
}

class VoiceInterviewStep {
  final String stepKey;
  final String titleEn;
  final String questionEn;
  final String hintEn;
  final String inputMode;

  const VoiceInterviewStep({
    required this.stepKey,
    required this.titleEn,
    required this.questionEn,
    required this.hintEn,
    this.inputMode = 'generic_craft',
  });

  factory VoiceInterviewStep.fromJson(Map<String, dynamic> json) {
    return VoiceInterviewStep(
      stepKey: json['step_key']?.toString() ?? json['stepKey']?.toString() ?? 'story',
      titleEn: json['title_en']?.toString() ?? json['titleEn']?.toString() ?? '',
      questionEn: json['question_en']?.toString() ?? json['questionEn']?.toString() ?? '',
      hintEn: json['hint_en']?.toString() ?? json['hintEn']?.toString() ?? '',
      inputMode:
          json['input_mode']?.toString() ??
          json['inputMode']?.toString() ??
          'generic_craft',
    );
  }

  Map<String, dynamic> toJson() => {
    'step_key': stepKey,
    'title_en': titleEn,
    'question_en': questionEn,
    'hint_en': hintEn,
    'input_mode': inputMode,
  };
}

class System2StatusResult {
  final String productId;
  final String status; // queued | processing | completed | failed
  final bool escalated;
  final String? exportDomainCode;
  final List<String> needsSellerReview;
  final List<System2DuplicateMatch> duplicateMatches;
  final List<System2Mcq> verificationQuestions;
  final List<VoiceInterviewStep> voicePrompts;
  final Map<String, dynamic> catalogSpecs;
  final Map<String, dynamic>? result;
  final String? error;

  const System2StatusResult({
    required this.productId,
    required this.status,
    this.escalated = false,
    this.exportDomainCode,
    this.needsSellerReview = const [],
    this.duplicateMatches = const [],
    this.verificationQuestions = const [],
    this.voicePrompts = const [],
    this.catalogSpecs = const {},
    this.result,
    this.error,
  });

  bool get hasTextAndSealsBlock => result?['text_and_seals'] is Map;

  bool get isCompleted => status == 'completed';
  bool get isTerminal => status == 'completed' || status == 'failed';

  Map<String, dynamic>? get _identity =>
      result?['product_identity'] is Map<String, dynamic>
          ? result!['product_identity'] as Map<String, dynamic>
          : null;

  Map<String, dynamic>? get _taxonomy =>
      result?['ondc_taxonomy'] is Map<String, dynamic>
          ? result!['ondc_taxonomy'] as Map<String, dynamic>
          : null;

  String? get titleEn => _identity?['catalog_title_en']?.toString();
  String? get descriptionEn => _identity?['description_en']?.toString();
  String? get apparentProduct => _identity?['apparent_product']?.toString();
  String? get domainCode =>
      _taxonomy?['domain_code']?.toString() ?? exportDomainCode;
  String? get ondcCategory =>
      _taxonomy?['category']?.toString() ??
      _taxonomy?['ondc_category']?.toString();
  String? get ondcSubcategory => _taxonomy?['subcategory']?.toString();
  String? get genericName =>
      _taxonomy?['generic_name']?.toString() ?? apparentProduct;
  String? get primaryColor {
    final cp = result?['color_profile'];
    if (cp is! Map<String, dynamic>) return null;
    final pc = cp['primary_color'];
    if (pc is Map<String, dynamic>) {
      return (pc['standard_family'] ?? pc['raw_color_name'])?.toString();
    }
    return pc?.toString();
  }

  List<String> get materialNames {
    final mats = result?['materials'];
    if (mats is! List) return const [];
    return mats
        .whereType<Map<String, dynamic>>()
        .map((m) => m['material_name']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  List<String> get craftTechniques {
    final pat = result?['pattern_and_craft'];
    if (pat is! Map<String, dynamic>) return const [];
    final techs = pat['craft_techniques'];
    if (techs is! List) return const [];
    return techs
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty && s != 'none')
        .toList();
  }

  List<String> get certificationSeals {
    final ts = result?['text_and_seals'];
    if (ts is! Map<String, dynamic>) return const [];
    final seals = ts['certification_seals'] ?? ts['seals_detected'];
    if (seals is! List) return const [];
    return seals
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty && s.toLowerCase() != 'none')
        .toList();
  }

  factory System2StatusResult.fromJson(Map<String, dynamic> json) {
    final rawReview = json['needs_seller_review'] as List<dynamic>? ?? const [];
    final rawDupes = json['duplicate_matches'] as List<dynamic>? ?? const [];
    final rawMcqs = json['verification_questions'] as List<dynamic>? ?? const [];
    final rawVoice = json['voice_prompts'] as List<dynamic>? ?? const [];
    final rawSpecs = json['catalog_specs'];

    return System2StatusResult(
      productId: json['product_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'queued',
      escalated: json['escalated'] == true,
      exportDomainCode: json['export_domain_code']?.toString(),
      needsSellerReview: rawReview.map((e) => e.toString()).toList(),
      duplicateMatches: rawDupes
          .whereType<Map<String, dynamic>>()
          .map(System2DuplicateMatch.fromJson)
          .toList(),
      verificationQuestions: rawMcqs
          .whereType<Map<String, dynamic>>()
          .map(System2Mcq.fromJson)
          .toList(),
      voicePrompts: rawVoice
          .whereType<Map<String, dynamic>>()
          .map(VoiceInterviewStep.fromJson)
          .toList(),
      catalogSpecs: rawSpecs is Map<String, dynamic>
          ? Map<String, dynamic>.from(rawSpecs)
          : const {},
      result: json['result'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['result'] as Map<String, dynamic>)
          : null,
      error: json['error']?.toString(),
    );
  }
}
