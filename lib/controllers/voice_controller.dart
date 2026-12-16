import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/constants.dart';
import '../models/system2_models.dart';
import '../services/audio_service.dart';
import '../services/bhashini_service.dart';

enum VoiceState { idle, recording, stopped }

class GuidedVoiceStep {
  final String key;
  final String titleHi;
  final String titleEn;
  final String questionHi;
  final String questionEn;
  final String hintHi;
  final String hintEn;
  final String inputMode;
  final Map<String, String> localizedTitles;
  final Map<String, String> localizedQuestions;

  const GuidedVoiceStep({
    required this.key,
    required this.titleHi,
    required this.titleEn,
    required this.questionHi,
    required this.questionEn,
    required this.hintHi,
    this.hintEn = '',
    this.inputMode = 'generic_craft',
    this.localizedTitles = const {},
    this.localizedQuestions = const {},
  });
}

class VoiceController extends ChangeNotifier {
  final AudioService _audioService;

  VoiceController({required this._audioService});

  VoiceState _state = VoiceState.idle;
  String? _audioPath;
  int _recordingSeconds = 0;
  bool _isSilent = false;
  List<double> _amplitudeHistory = List.filled(30, 0.0);

  Timer? _timer;
  StreamSubscription<double>? _amplitudeSub;

  // ── Multi-Step Guided Interview State ───────────────────────────────────────
  int _currentStep = 0;
  final Map<int, String> _stepAudioPaths = {};
  final Map<int, String> _stepTranscripts = {};

  // ── Manual UI dimensions / ONDC measures ────────────────────────────────────
  String _manualLength = '';
  String _manualWidth = '';
  String _manualHeight = '';
  String _manualUnit = 'inch'; // 'inch', 'cm', 'meter'
  String _manualWeight = '';
  String _manualWeightUnit = 'g'; // 'g', 'kg'
  String _manualQuantity = '1 unit';
  String _manualSpecsSummary = '';
  final Set<String> _selectedSpecChips = {};

  bool _isAdaptive = false;
  String? _adaptedProductId;
  String? _adaptedProductName;
  late List<GuidedVoiceStep> _steps = List<GuidedVoiceStep>.of(guidedSteps);

  static const List<GuidedVoiceStep> guidedSteps = [
    GuidedVoiceStep(
      key: 'name',
      titleHi: 'सामान का नाम',
      titleEn: 'Craft Name',
      questionHi: 'इस सामान का क्या नाम है? (जैसे: चंदेरी सिल्क साड़ी, या पीतल की घंटी)',
      questionEn: 'What is the name and type of this handcrafted product?',
      hintHi: 'माइक दबाकर नाम बताएं',
      hintEn: 'Tap mic and tell us the craft name',
      inputMode: 'story',
    ),
    GuidedVoiceStep(
      key: 'material',
      titleHi: 'सामग्री और कारीगरी',
      titleEn: 'Materials & Craft',
      questionHi: 'यह किस चीज़ से बना है और इसपर क्या खास काम है? (जैसे: रेशम, ज़री का काम, या मिट्टी)',
      questionEn: 'What materials are used and what is the crafting technique?',
      hintHi: 'सामग्री और बनाने का तरीका बताएं',
      hintEn: 'Mention materials and making process',
      inputMode: 'craft',
    ),
    GuidedVoiceStep(
      key: 'pricing',
      titleHi: 'कीमत और मेहनत',
      titleEn: 'Price & Labor',
      questionHi: 'आप इसे कितने में बेचना चाहते हैं, कच्चा माल कितने का पड़ा, और कितने दिन लगे?',
      questionEn: 'What is your selling price, raw material cost, and days of labor to make it?',
      hintHi: 'बेचने की कीमत और लागत बताएं',
      hintEn: 'Share selling price and material cost',
      inputMode: 'price_stock',
    ),
    GuidedVoiceStep(
      key: 'dimensions',
      titleHi: 'नाप और वज़न',
      titleEn: 'Dimensions & Weight',
      questionHi:
          'इसकी लंबाई-चौड़ाई और वज़न कितना है? (जैसे: 5x5 इंच, और 250 ग्राम)',
      questionEn: 'What are the dimensions and weight? (e.g. 5x5 inches, and 250 grams)',
      hintHi: 'लंबाई, चौड़ाई और वज़न बताएं',
      hintEn: 'Share dimensions, weight or pack size',
      inputMode: 'dimensions_material',
    ),
  ];

  static const Map<String, Map<String, String>> categoryAnchors = {
    'apparel': {
      'hi': 'माइक दबाकर बताएं: यह कौनसा कपड़ा है, इसमें क्या काम या ज़री है, और बनाने में कितने दिन लगे?',
      'en': 'Speak into mic: What fabric is this, what embroidery/zari work is done, and how many days to make?',
    },
    'pottery': {
      'hi': 'माइक दबाकर बताएं: यह किस मिट्टी से बना है, क्या रंग/पॉलिश की गई है, और क्या यह पक्की मिट्टी है?',
      'en': 'Speak into mic: What clay or ceramic is this made of, what finish or glaze, and is it kiln-fired?',
    },
    'wood_metal': {
      'hi': 'माइक दबाकर बताएं: यह कौनसी लकड़ी या धातु (पीतल/तांबा) है, और इस पर क्या नक्काशी की गई है?',
      'en': 'Speak into mic: What type of wood or metal (brass/copper) is this, and what carving is done?',
    },
    'food': {
      'hi': 'माइक दबाकर बताएं: इस पैकेट का वज़न क्या है, क्या सामग्री (इंग्रीडिएंट्स) हैं, और कब तक खराब नहीं होगा?',
      'en': 'Speak into mic: What is the packet weight, what are the ingredients, and what is the shelf life?',
    },
    'fallback': {
      'hi': 'माइक दबाकर 2 बातें बताएं: 1. यह क्या वस्तु है और किस काम आती है? 2. यह किस सामग्री से बनी है?',
      'en': 'Speak into mic 2 things: 1. What is this item and what is its use? 2. What materials is it made of?',
    },
  };

  static String getAnchorPrompt(String category, {String lang = 'hi'}) {
    final catData = categoryAnchors[category] ?? categoryAnchors['fallback']!;
    return catData[lang] ?? catData['hi']!;
  }

  VoiceState get state => _state;
  String? get audioPath {
    if (_audioPath != null) return _audioPath;
    final ordered = orderedStepAudioPaths;
    return ordered.isNotEmpty ? ordered.first : null;
  }

  /// Step audio recordings sorted strictly by step index `[0..N-1]` so
  /// Whisper STT labels ("Step 1", "Step 2", ...) stay aligned with steps.
  List<String> get orderedStepAudioPaths {
    if (_stepAudioPaths.isEmpty) return const [];
    final entries = _stepAudioPaths.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries.map((e) => e.value).toList();
  }

  int get recordingSeconds => _recordingSeconds;
  bool get isSilent => _isSilent;
  List<double> get amplitudeHistory => _amplitudeHistory;
  bool get hasRecording => _audioPath != null || _stepAudioPaths.isNotEmpty;

  int get currentStep => _currentStep;
  int get totalSteps => _steps.length;
  List<GuidedVoiceStep> get steps => List.unmodifiable(_steps);
  GuidedVoiceStep get currentStepData => _steps[_currentStep];
  bool get isFirstStep => _currentStep == 0;
  bool get isLastStep => _currentStep == _steps.length - 1;
  bool get isAdaptive => _isAdaptive;
  String? get adaptedProductName => _adaptedProductName;
  Map<int, String> get stepAudioPaths => _stepAudioPaths;
  Map<int, String> get stepTranscripts => _stepTranscripts;
  bool get isCurrentStepRecorded => _stepAudioPaths.containsKey(_currentStep);

  String get manualLength => _manualLength;
  String get manualWidth => _manualWidth;
  String get manualHeight => _manualHeight;
  String get manualUnit => _manualUnit;
  String get manualWeight => _manualWeight;
  String get manualWeightUnit => _manualWeightUnit;
  String get manualQuantity => _manualQuantity;
  String get manualSpecsSummary => _manualSpecsSummary;
  Set<String> get selectedSpecChips => Set.unmodifiable(_selectedSpecChips);

  void toggleSpecChip(String label) {
    if (_selectedSpecChips.contains(label)) {
      _selectedSpecChips.remove(label);
    } else {
      _selectedSpecChips.add(label);
    }
    notifyListeners();
  }

  void setManualSpecsSummary(String val) {
    _manualSpecsSummary = val;
    notifyListeners();
  }

  /// Builds a combined manual specs summary from structured dimensions, weight,
  /// pack quantity, and any selected product-adaptive spec chips.
  String buildCombinedManualDetails() {
    final parts = <String>[
      if (_manualLength.trim().isNotEmpty || _manualWidth.trim().isNotEmpty)
        'Dimensions: ${_manualLength.trim()}x${_manualWidth.trim()} $_manualUnit',
      if (_manualWeight.trim().isNotEmpty)
        'Weight: ${_manualWeight.trim()}$_manualWeightUnit',
      if (_selectedSpecChips.isNotEmpty)
        'Specs: ${_selectedSpecChips.join(', ')}',
      if (_manualSpecsSummary.trim().isNotEmpty)
        'Notes: ${_manualSpecsSummary.trim()}',
      if (_manualQuantity.trim().isNotEmpty) 'Quantity: $_manualQuantity',
    ];
    return parts.join(', ');
  }

  /// Adapts interview prompts dynamically using System 2's visual product detection
  /// while preserving all already-recorded audio clips and current step position.
  Future<void> applySystem2Adaptation(
    System2StatusResult s2, {
    BhashiniService? bhashiniService,
    List<String> targetLanguageCodes = const ['hi'],
  }) async {
    if (!s2.isCompleted) return;
    if (_adaptedProductId == s2.productId && _isAdaptive) return;

    if ((s2.apparentProduct?.trim().isNotEmpty ?? false)) {
      _adaptedProductName = s2.apparentProduct!.trim();
    }
    if (s2.voicePrompts.isEmpty) {
      notifyListeners();
      return;
    }

    final translateCodes = <String>{
      'hi',
      ...targetLanguageCodes.where((c) => c.isNotEmpty && c != 'en'),
    }.toList();

    final adapted = <GuidedVoiceStep>[];
    for (int i = 0; i < s2.voicePrompts.length; i++) {
      final vp = s2.voicePrompts[i];
      final fallbackStep = i < guidedSteps.length ? guidedSteps[i] : guidedSteps.last;

      final locTitles = <String, String>{'en': vp.titleEn};
      final locQuestions = <String, String>{'en': vp.questionEn};

      if (bhashiniService != null && AppConstants.bhashiniApiKey.isNotEmpty) {
        for (final lang in translateCodes) {
          try {
            locTitles[lang] = await bhashiniService.translate(
              vp.titleEn,
              sourceLanguage: 'en',
              targetLanguage: lang,
            );
          } catch (_) {}
          try {
            locQuestions[lang] = await bhashiniService.translate(
              vp.questionEn,
              sourceLanguage: 'en',
              targetLanguage: lang,
            );
          } catch (_) {}
        }
      }

      adapted.add(
        GuidedVoiceStep(
          key: vp.stepKey,
          titleEn: vp.titleEn,
          titleHi: locTitles['hi'] ?? vp.titleEn,
          questionEn: vp.questionEn,
          questionHi: locQuestions['hi'] ?? vp.questionEn,
          hintHi: fallbackStep.hintHi,
          hintEn: vp.hintEn,
          inputMode: vp.inputMode,
          localizedTitles: locTitles,
          localizedQuestions: locQuestions,
        ),
      );
    }

    _steps = adapted;
    _isAdaptive = true;
    _adaptedProductId = s2.productId;
    if (_currentStep >= _steps.length) {
      _currentStep = _steps.length - 1;
    }
    notifyListeners();
  }

  void setManualDimensions({
    String? length,
    String? width,
    String? height,
    String? unit,
    String? weight,
    String? weightUnit,
    String? quantity,
  }) {
    if (length != null) _manualLength = length;
    if (width != null) _manualWidth = width;
    if (height != null) _manualHeight = height;
    if (unit != null) _manualUnit = unit;
    if (weight != null) _manualWeight = weight;
    if (weightUnit != null) _manualWeightUnit = weightUnit;
    if (quantity != null) _manualQuantity = quantity;
    notifyListeners();
  }

  bool isStepSatisfied(int stepIndex) {
    if (_stepAudioPaths.containsKey(stepIndex)) {
      return true;
    }
    if (_currentStep == stepIndex && _state == VoiceState.recording) {
      return true;
    }
    if (stepIndex == _steps.length - 1) {
      final hasDims =
          _manualLength.trim().isNotEmpty && _manualWidth.trim().isNotEmpty;
      final hasWeight = _manualWeight.trim().isNotEmpty;
      final hasAdaptiveSpecs =
          _selectedSpecChips.isNotEmpty || _manualSpecsSummary.trim().isNotEmpty;
      return hasDims || hasWeight || hasAdaptiveSpecs;
    }
    return false;
  }

  bool get isCurrentStepSatisfied => isStepSatisfied(_currentStep);

  bool get areAllStepsSatisfied {
    for (int i = 0; i < _steps.length; i++) {
      if (!isStepSatisfied(i)) return false;
    }
    return true;
  }

  int get firstIncompleteStep {
    for (int i = 0; i < _steps.length; i++) {
      if (!isStepSatisfied(i)) return i;
    }
    return -1;
  }

  /// Safely stops recording if currently active, saving the audio to the current step.
  Future<String?> stopRecordingIfActive() async {
    if (_state == VoiceState.recording) {
      _timer?.cancel();
      _timer = null;
      await _amplitudeSub?.cancel();
      _amplitudeSub = null;

      final recorded = await _audioService.stopRecording();
      _state = VoiceState.stopped;
      if (recorded != null) {
        _audioPath = recorded;
        _stepAudioPaths[_currentStep] = recorded;
      }
      HapticFeedback.lightImpact();
      notifyListeners();
      return recorded;
    }
    return null;
  }

  Future<void> nextStep() async {
    if (_state == VoiceState.recording) {
      await stopRecordingIfActive();
    }
    if (_currentStep < _steps.length - 1) {
      _currentStep++;
      _recordingSeconds = 0;
      _state = VoiceState.idle;
      HapticFeedback.selectionClick();
      notifyListeners();
    }
  }

  Future<void> previousStep() async {
    if (_state == VoiceState.recording) {
      await stopRecordingIfActive();
    }
    if (_currentStep > 0) {
      _currentStep--;
      _recordingSeconds = 0;
      _state = VoiceState.idle;
      HapticFeedback.selectionClick();
      notifyListeners();
    }
  }

  Future<void> jumpToStep(int step) async {
    if (_state == VoiceState.recording) {
      await stopRecordingIfActive();
    }
    if (step >= 0 && step < _steps.length) {
      _currentStep = step;
      _recordingSeconds = 0;
      _state = VoiceState.idle;
      HapticFeedback.selectionClick();
      notifyListeners();
    }
  }

  void setStepTranscript(int step, String transcript) {
    _stepTranscripts[step] = transcript;
    notifyListeners();
  }

  Future<void> toggleRecording() async {
    if (_state == VoiceState.idle || _state == VoiceState.stopped) {
      await _startRecording();
    } else if (_state == VoiceState.recording) {
      await _stopRecording();
    }
  }

  Future<void> _startRecording() async {
    _state = VoiceState.recording;
    _recordingSeconds = 0;
    _isSilent = false;
    _audioPath = null;
    _amplitudeHistory = List.filled(30, 0.0);
    HapticFeedback.mediumImpact();
    notifyListeners();

    try {
      final amplitudeStream = await _audioService.startRecording();

      await _amplitudeSub?.cancel();
      _amplitudeSub = amplitudeStream.listen((dbfs) {
        final normalized = ((dbfs + 60) / 60).clamp(0.0, 1.0);
        _amplitudeHistory = [..._amplitudeHistory.skip(1), normalized];
        _isSilent = dbfs < AppConstants.silenceAmplitudeThreshold;
        notifyListeners();
      });

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        _recordingSeconds++;
        notifyListeners();
      });
    } catch (e) {
      debugPrint('[VoiceController] startRecording failed: $e');
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    _timer = null;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;

    final recorded = await _audioService.stopRecording();
    _state = VoiceState.stopped;
    if (recorded != null) {
      _audioPath = recorded;
      _stepAudioPaths[_currentStep] = recorded;
    }
    HapticFeedback.lightImpact();
    notifyListeners();
  }

  void clearCurrentStepAudio() {
    _stepAudioPaths.remove(_currentStep);
    _audioPath = _stepAudioPaths.isNotEmpty
        ? _stepAudioPaths.values.first
        : null;
    _state = VoiceState.idle;
    _recordingSeconds = 0;
    notifyListeners();
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    _amplitudeSub?.cancel();
    _amplitudeSub = null;
    _state = VoiceState.idle;
    _audioPath = null;
    _recordingSeconds = 0;
    _isSilent = false;
    _currentStep = 0;
    _stepAudioPaths.clear();
    _stepTranscripts.clear();
    _manualLength = '';
    _manualWidth = '';
    _manualHeight = '';
    _manualUnit = 'inch';
    _manualWeight = '';
    _manualWeightUnit = 'g';
    _manualQuantity = '1 unit';
    _manualSpecsSummary = '';
    _selectedSpecChips.clear();
    _isAdaptive = false;
    _adaptedProductId = null;
    _adaptedProductName = null;
    _steps = List<GuidedVoiceStep>.of(guidedSteps);
    _amplitudeHistory = List.filled(30, 0.0);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _amplitudeSub?.cancel();
    _audioService.dispose();
    super.dispose();
  }
}
