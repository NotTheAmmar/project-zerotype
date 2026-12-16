import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_strings.dart';
import '../../config/constants.dart';
import '../../config/routes.dart';
import '../../config/theme.dart';
import '../../controllers/capture_controller.dart';
import '../../controllers/language_controller.dart';
import '../../controllers/voice_controller.dart';
import '../../services/audio_service.dart';
import '../../services/bhashini_service.dart';
import '../widgets/bilingual_text.dart';
import '../widgets/mic_button.dart';
import '../widgets/waveform_visualizer.dart';

class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  final BhashiniService _bhashiniService = BhashiniService();
  final AudioService _questionAudio = AudioService();
  int _lastSpokenStep = -1;
  String? _adaptedForProductId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncAdaptivePromptsIfReady();
        _speakCurrentStepQuestion();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncAdaptivePromptsIfReady();
    });
  }

  void _syncAdaptivePromptsIfReady() {
    final captureCtrl = context.read<CaptureController>();
    final s2 = captureCtrl.earlySystem2Result;
    if (s2 == null || !s2.isCompleted) return;
    if (_adaptedForProductId == s2.productId) return;
    _adaptedForProductId = s2.productId;

    final voiceCtrl = context.read<VoiceController>();
    final langCtrl = context.read<LanguageController>();
    final targets = <String>{
      langCtrl.primaryLanguageCode,
      if (langCtrl.secondaryLanguageCode != null &&
          langCtrl.secondaryLanguageCode!.isNotEmpty)
        langCtrl.secondaryLanguageCode!,
    }.toList();

    unawaited(
      voiceCtrl.applySystem2Adaptation(
        s2,
        bhashiniService: _bhashiniService,
        targetLanguageCodes: targets,
      ),
    );
  }

  Future<void> _speakCurrentStepQuestion() async {
    final voiceCtrl = context.read<VoiceController>();
    if (_lastSpokenStep == voiceCtrl.currentStep) return;
    _lastSpokenStep = voiceCtrl.currentStep;
    await _speakQuestionForStep(voiceCtrl.currentStepData);
  }

  Future<void> _speakQuestionForStep(GuidedVoiceStep step) async {
    final langCtrl = context.read<LanguageController>();
    final langCode = langCtrl.primaryLanguageCode;
    String question;
    final localizedQ = step.localizedQuestions[langCode]?.trim();
    if (localizedQ != null && localizedQ.isNotEmpty) {
      question = localizedQ;
    } else if (langCode == 'en') {
      question = step.questionEn;
    } else if (langCode == 'hi') {
      question = step.questionHi;
    } else {
      final cached = langCtrl.getCachedTranslation(
        step.questionEn,
        targetLang: langCode,
      );
      if (cached != null && cached.isNotEmpty) {
        question = cached;
      } else if (AppConstants.bhashiniApiKey.isNotEmpty) {
        try {
          question = await _bhashiniService.translate(
            step.questionEn,
            sourceLanguage: 'en',
            targetLanguage: langCode,
          );
        } catch (_) {
          question = step.questionEn;
        }
      } else {
        question = step.questionEn;
      }
    }

    try {
      await _questionAudio.stopAllAudio();
      if (!mounted) return;
      await _questionAudio.speakText(
        question,
        locale: langCtrl.primaryLanguage.ttsLocale,
      );
    } catch (e) {
      debugPrint('[VoiceScreen] Question TTS error: $e');
    }
  }

  Future<void> _replayTts() async {
    final voiceCtrl = context.read<VoiceController>();
    await _speakQuestionForStep(voiceCtrl.currentStepData);
  }

  @override
  void dispose() {
    _questionAudio.stopAllAudio();
    _questionAudio.dispose();
    _bhashiniService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<CaptureController, VoiceController>(
      builder: (context, captureCtrl, voiceCtrl, _) {
        final step = voiceCtrl.currentStepData;
        final isRecorded = voiceCtrl.isCurrentStepRecorded;

        return Scaffold(
          backgroundColor: AppColors.warmCream,
          body: SafeArea(
            child: Column(
              children: [
                // ── Top Navigation Bar ─────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.textPrimary,
                        ),
                        onPressed: () async {
                          await _questionAudio.stopPlayback();
                          if (!voiceCtrl.isFirstStep) {
                            await voiceCtrl.previousStep();
                            if (context.mounted) {
                              _speakCurrentStepQuestion();
                            }
                          } else {
                            if (voiceCtrl.state == VoiceState.recording) {
                              await voiceCtrl.stopRecordingIfActive();
                            }
                            if (context.mounted) {
                              Navigator.of(context).maybePop();
                            }
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: BilingualText(
                          english:
                              'Step ${voiceCtrl.currentStep + 1} / ${voiceCtrl.totalSteps}: ${step.titleEn}',
                          local:
                              'सवाल ${voiceCtrl.currentStep + 1} / ${voiceCtrl.totalSteps}: ${step.titleHi}',
                          translations: {
                            for (final entry in step.localizedTitles.entries)
                              entry.key:
                                  'Step ${voiceCtrl.currentStep + 1} / ${voiceCtrl.totalSteps}: ${entry.value}',
                            if (step.localizedTitles.containsKey('hi'))
                              'hi':
                                  'सवाल ${voiceCtrl.currentStep + 1} / ${voiceCtrl.totalSteps}: ${step.localizedTitles['hi']}',
                          },
                          englishStyle: AppTextStyles.label.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                          localStyle: AppTextStyles.caption.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.volume_up_outlined,
                          color: AppColors.primaryTeal,
                        ),
                        onPressed: _replayTts,
                        tooltip: AppStrings.pair(
                          context,
                          en: 'Listen to question',
                          hi: 'सवाल सुनें',
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Stepper Progress Indicator ─────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: List.generate(voiceCtrl.totalSteps, (idx) {
                      final isActive = voiceCtrl.currentStep == idx;
                      final isDone = voiceCtrl.stepAudioPaths.containsKey(idx);

                      return Expanded(
                        child: GestureDetector(
                          onTap: () async {
                            if (idx == voiceCtrl.currentStep) return;
                            if (idx < voiceCtrl.currentStep) {
                              await _questionAudio.stopPlayback();
                              await voiceCtrl.jumpToStep(idx);
                              if (context.mounted) {
                                _speakCurrentStepQuestion();
                              }
                              return;
                            }
                            if (!voiceCtrl.isCurrentStepSatisfied) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppStrings.pairRead(
                                      context,
                                      en: 'Please answer this question first',
                                      hi: 'कृपया पहले इस सवाल का उत्तर दें',
                                    ),
                                  ),
                                  duration: const Duration(seconds: 2),
                                  backgroundColor:
                                      AppColors.secondaryTerracotta,
                                ),
                              );
                              return;
                            }
                            await _questionAudio.stopPlayback();
                            await voiceCtrl.jumpToStep(idx);
                            if (context.mounted) {
                              _speakCurrentStepQuestion();
                            }
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            height: 6,
                            decoration: BoxDecoration(
                              color: isDone
                                  ? AppColors.primaryTeal
                                  : (isActive
                                        ? AppColors.secondaryTerracotta
                                        : Colors.black12),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 10),

                // ── Scrollable Body ─────────────────────────────────────────
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        // Craft Thumbnail & Current Step Badge
                        if (captureCtrl.capturedImagePath != null)
                          Center(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child:
                                  (!kIsWeb &&
                                      File(captureCtrl.capturedImagePath!)
                                          .existsSync())
                                  ? Image.file(
                                      File(captureCtrl.capturedImagePath!),
                                      height: 90,
                                      width: 90,
                                      fit: BoxFit.cover,
                                    )
                                  : (captureCtrl.capturedImagePath!.startsWith(
                                          'http',
                                        ) ||
                                        (kIsWeb &&
                                            captureCtrl.capturedImagePath!
                                                .startsWith('blob:')))
                                  ? Image.network(
                                      captureCtrl.capturedImagePath!,
                                      height: 90,
                                      width: 90,
                                      fit: BoxFit.cover,
                                      headers: const {
                                        'bypass-tunnel-reminder': 'true',
                                      },
                                      errorBuilder: (ctx, err, stack) =>
                                          Container(
                                            height: 90,
                                            width: 90,
                                            color: Colors.black12,
                                            child: const Icon(
                                              Icons.image_outlined,
                                              size: 36,
                                              color: Colors.black45,
                                            ),
                                          ),
                                    )
                                  : Container(
                                      height: 90,
                                      width: 90,
                                      color: Colors.black12,
                                      child: const Icon(
                                        Icons.image_outlined,
                                        size: 36,
                                        color: Colors.black45,
                                      ),
                                    ),
                            ),
                          ),
                        const SizedBox(height: 14),

                        // ── Question Card ──────────────────────────────────
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.secondaryTerracotta.withValues(
                                alpha: 0.25,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.record_voice_over_rounded,
                                    size: 16,
                                    color: AppColors.secondaryTerracotta,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    AppStrings.pair(
                                      context,
                                      en: 'STEP ${voiceCtrl.currentStep + 1} OF ${voiceCtrl.totalSteps}',
                                      hi: 'सवाल ${voiceCtrl.currentStep + 1} / ${voiceCtrl.totalSteps}',
                                    ),
                                    style: AppTextStyles.labelSmall.copyWith(
                                      color: AppColors.secondaryTerracotta,
                                      letterSpacing: 0.8,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                               const SizedBox(height: 10),
                              BilingualText(
                                english: step.questionEn,
                                local: step.questionHi,
                                translations: step.localizedQuestions,
                                englishStyle: AppTextStyles.label.copyWith(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                  height: 1.35,
                                ),
                                localStyle: AppTextStyles.caption.copyWith(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                  height: 1.35,
                                ),
                                crossAxisAlignment: CrossAxisAlignment.center,
                                spacing: 6.0,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // ── Product-Adaptive Status Strip ─────────────────
                        if (captureCtrl.isEarlyAnalyzing || voiceCtrl.isAdaptive)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: voiceCtrl.isAdaptive
                                  ? AppColors.primaryContainer.withValues(alpha: 0.65)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: voiceCtrl.isAdaptive
                                    ? AppColors.primaryTeal.withValues(alpha: 0.35)
                                    : AppColors.cardBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                if (voiceCtrl.isAdaptive)
                                  const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                    color: AppColors.primaryTeal,
                                  )
                                else
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.primaryTeal,
                                    ),
                                  ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    voiceCtrl.isAdaptive
                                        ? AppStrings.pair(
                                            context,
                                            en: 'Tailored for ${voiceCtrl.adaptedProductName ?? "your craft"}',
                                            hi: '${voiceCtrl.adaptedProductName ?? "आपके शिल्प"} के अनुसार सवाल तैयार हैं',
                                          )
                                        : AppStrings.pair(
                                            context,
                                            en: 'Studying your craft photo to tailor next questions...',
                                            hi: 'फोटो के अनुसार अगले सवाल तैयार हो रहे हैं...',
                                          ),
                                    style: AppTextStyles.caption.copyWith(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // ── Product-Adaptive Manual UI (Step 4 only) ──────
                        if (voiceCtrl.currentStep == voiceCtrl.totalSteps - 1) ...[
                          _buildStep4AdaptiveManualUi(voiceCtrl, step),
                          const SizedBox(height: 18),
                        ],

                        // ── Recording Timer & State ────────────────────────
                        _RecordingTimer(
                          seconds: voiceCtrl.recordingSeconds,
                          isRecording: voiceCtrl.state == VoiceState.recording,
                        ),
                        const SizedBox(height: 16),

                        // ── Mic Button ─────────────────────────────────────
                        MicButton(
                          isRecording: voiceCtrl.state == VoiceState.recording,
                          onTap: () async {
                            await _questionAudio.stopPlayback();
                            await voiceCtrl.toggleRecording();
                          },
                        ),
                        const SizedBox(height: 14),

                        // ── Waveform Visualizer ────────────────────────────
                        WaveformVisualizer(
                          amplitudes: voiceCtrl.amplitudeHistory,
                          isActive: voiceCtrl.state == VoiceState.recording,
                        ),
                        const SizedBox(height: 12),

                        // Recorded Confirmation Banner
                        if (isRecorded &&
                            voiceCtrl.state != VoiceState.recording)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryTeal.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppColors.primaryTeal.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.primaryTeal,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  AppStrings.pair(
                                    context,
                                    en: 'Answer Saved',
                                    hi: 'रिकॉर्ड हो गया',
                                  ),
                                  style: AppTextStyles.labelSmall.copyWith(
                                    color: AppColors.primaryTeal,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: voiceCtrl.clearCurrentStepAudio,
                                  child: const Icon(
                                    Icons.refresh_rounded,
                                    size: 16,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // ── Bottom Fixed Action Bar ─────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: AppColors.cardBorder, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Back
                      if (!voiceCtrl.isFirstStep) ...[
                        OutlinedButton(
                          onPressed: () async {
                            await _questionAudio.stopPlayback();
                            await voiceCtrl.previousStep();
                            if (context.mounted) {
                              _speakCurrentStepQuestion();
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.cardBorder),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            AppStrings.pair(
                              context,
                              en: 'Back',
                              hi: '← पिछला',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],

                      // Forward / Next or Finish
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            await _questionAudio.stopPlayback();

                            // 1. If currently recording, stop and save it first
                            if (voiceCtrl.state == VoiceState.recording) {
                              await voiceCtrl.stopRecordingIfActive();
                            }

                            // 2. Validate current step is satisfied
                            if (!voiceCtrl.isCurrentStepSatisfied) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppStrings.pairRead(
                                        context,
                                        en: 'Please answer this question before proceeding',
                                        hi: 'कृपया पहले इस सवाल का उत्तर दें',
                                      ),
                                    ),
                                    duration: const Duration(seconds: 2),
                                    backgroundColor:
                                        AppColors.secondaryTerracotta,
                                  ),
                                );
                              }
                              return;
                            }

                            // 3. Advance to next step or finish
                            if (!voiceCtrl.isLastStep) {
                              await voiceCtrl.nextStep();
                              if (context.mounted) {
                                _speakCurrentStepQuestion();
                              }
                            } else {
                              // On last step, verify all steps are satisfied
                              if (!voiceCtrl.areAllStepsSatisfied) {
                                final missing = voiceCtrl.firstIncompleteStep;
                                if (missing != -1) {
                                  await voiceCtrl.jumpToStep(missing);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          AppStrings.pairRead(
                                            context,
                                            en: 'Please complete question ${missing + 1}',
                                            hi: 'कृपया सवाल ${missing + 1} का उत्तर पूरा करें',
                                          ),
                                        ),
                                        duration: const Duration(seconds: 2),
                                        backgroundColor:
                                            AppColors.secondaryTerracotta,
                                      ),
                                    );
                                    _speakCurrentStepQuestion();
                                  }
                                  return;
                                }
                              }
                              if (context.mounted) {
                                Navigator.of(context)
                                    .pushNamed(AppRoutes.processing);
                              }
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: voiceCtrl.isLastStep
                                ? AppColors.primaryTeal
                                : AppColors.secondaryTerracotta,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            elevation: 0,
                          ),
                          icon: Icon(
                            voiceCtrl.state == VoiceState.recording
                                ? Icons.stop_circle_outlined
                                : (voiceCtrl.isLastStep
                                      ? Icons.auto_awesome_rounded
                                      : Icons.arrow_forward_rounded),
                            size: 18,
                          ),
                          label: Text(
                            voiceCtrl.state == VoiceState.recording
                                ? (voiceCtrl.isLastStep
                                      ? AppStrings.pair(
                                          context,
                                          en: 'Finish & Create',
                                          hi: 'रिकॉर्डिंग रोकें और कैटलॉग बनाएं',
                                        )
                                      : AppStrings.pair(
                                          context,
                                          en: 'Finish & Next →',
                                          hi: 'रिकॉर्डिंग रोकें और अगला सवाल',
                                        ))
                                : (voiceCtrl.isLastStep
                                      ? AppStrings.pair(
                                          context,
                                          en: 'Create Catalog',
                                          hi: 'कैटलॉग बनाएं',
                                        )
                                      : AppStrings.pair(
                                          context,
                                          en: 'Next Step →',
                                          hi: 'अगला सवाल',
                                        )),
                            style: AppTextStyles.buttonLabel.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static const Map<String, List<String>> _adaptiveSpecChips = {
    'food_pack': ['100g', '250g', '500g', '1 kg', '3 Months', '6 Months', '12 Months'],
    'saree_length': [
      '5.5m (Saree Only)',
      '6.2m (With Blouse)',
      '8.2m Nauvari',
      'Dry Clean Only',
      'Gentle Hand Wash',
    ],
    'footwear_sizes': ['IND/UK 5', 'IND/UK 6', 'IND/UK 7', 'IND/UK 8', 'IND/UK 9', 'IND/UK 10'],
    'apparel_sizes': ['Free Size', 'S', 'M', 'L', 'XL', 'XXL'],
    'vessel_capacity': [
      '< 350 ml',
      '500 ml - 1.2 L',
      '1.5 L+',
      'Food / Water Safe',
      'Pooja & Decor Only',
    ],
  };

  Widget _buildStep4AdaptiveManualUi(
    VoiceController voiceCtrl,
    GuidedVoiceStep step,
  ) {
    final presetChips = _adaptiveSpecChips[step.inputMode];
    if (presetChips == null || presetChips.isEmpty) {
      return _buildDimensionsManualUi(voiceCtrl);
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.tune_rounded,
                color: AppColors.primaryTeal,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${step.titleEn} (${AppStrings.pair(context, en: 'Tap or Speak', hi: 'चुनें या बोलें')})',
                  style: AppTextStyles.label.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: presetChips.map((chip) {
              final isSel = voiceCtrl.selectedSpecChips.contains(chip);
              return FilterChip(
                label: Text(
                  chip,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSel ? Colors.white : AppColors.textPrimary,
                  ),
                ),
                selected: isSel,
                selectedColor: AppColors.primaryTeal,
                checkmarkColor: Colors.white,
                backgroundColor: AppColors.warmCream,
                onSelected: (_) => voiceCtrl.toggleSpecChip(chip),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: voiceCtrl.manualSpecsSummary,
            decoration: InputDecoration(
              labelText: AppStrings.pair(
                context,
                en: 'Custom spec note (optional)',
                hi: 'अन्य जानकारी (वैकल्पिक)',
              ),
              hintText: step.hintEn.isNotEmpty ? step.hintEn : null,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: voiceCtrl.setManualSpecsSummary,
          ),
        ],
      ),
    );
  }

  // ── Manual UI for Dimensions & Measurements ─────────────────────────────────
  Widget _buildDimensionsManualUi(VoiceController voiceCtrl) {
    const units = ['cm', 'inch', 'meter', 'gram', 'kg'];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.straighten_rounded,
                color: AppColors.primaryTeal,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppStrings.pair(
                    context,
                    en: 'Manual Dimensions (Optional)',
                    hi: 'माप एवं आकार (वैकल्पिक)',
                  ),
                  style: AppTextStyles.label.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: voiceCtrl.manualLength,
                  decoration: InputDecoration(
                    labelText: AppStrings.pair(
                      context,
                      en: 'Length',
                      hi: 'लंबाई',
                      separator: ' / ',
                    ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (val) =>
                      voiceCtrl.setManualDimensions(length: val),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  initialValue: voiceCtrl.manualWidth,
                  decoration: InputDecoration(
                    labelText: AppStrings.pair(
                      context,
                      en: 'Width',
                      hi: 'चौड़ाई',
                      separator: ' / ',
                    ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (val) => voiceCtrl.setManualDimensions(width: val),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Unit Selector Chips
          Row(
            children: [
              Text(
                '${AppStrings.pair(context, en: 'Unit', hi: 'इकाई')}: ',
                style: AppTextStyles.caption.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: units.map((u) {
                    final isSel = voiceCtrl.manualUnit == u;
                    return ChoiceChip(
                      label: Text(
                        u,
                        style: TextStyle(
                          fontSize: 11,
                          color: isSel ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                      selected: isSel,
                      selectedColor: AppColors.primaryTeal,
                      backgroundColor: AppColors.surfaceContainer,
                      onSelected: (_) => voiceCtrl.setManualDimensions(unit: u),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Weight Input Row
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  initialValue: voiceCtrl.manualWeight,
                  decoration: InputDecoration(
                    labelText: AppStrings.pair(
                      context,
                      en: 'Weight (e.g. 250, 1.2)',
                      hi: 'वज़न (उदा. 250, 1.2)',
                      separator: ' / ',
                    ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (val) =>
                      voiceCtrl.setManualDimensions(weight: val),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: Wrap(
                  spacing: 6,
                  children: ['g', 'kg'].map((wUnit) {
                    final isSel = voiceCtrl.manualWeightUnit == wUnit;
                    return ChoiceChip(
                      label: Text(
                        wUnit,
                        style: TextStyle(
                          fontSize: 11,
                          color: isSel ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                      selected: isSel,
                      selectedColor: AppColors.primaryTeal,
                      backgroundColor: AppColors.surfaceContainer,
                      onSelected: (_) =>
                          voiceCtrl.setManualDimensions(weightUnit: wUnit),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecordingTimer extends StatelessWidget {
  final int seconds;
  final bool isRecording;
  const _RecordingTimer({required this.seconds, required this.isRecording});

  String _format(int s) {
    final m = s ~/ 60;
    final sec = s % 60;
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          _format(seconds),
          style: AppTextStyles.headlineLarge.copyWith(
            color: isRecording ? AppColors.alertRed : AppColors.textPrimary,
            fontSize: 40,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          isRecording
              ? AppStrings.pair(
                  context,
                  en: 'Recording...',
                  hi: 'बोल रहे हैं...',
                )
              : (seconds > 0
                    ? AppStrings.pair(
                        context,
                        en: 'Recorded',
                        hi: 'रिकॉर्ड हुआ',
                      )
                    : AppStrings.pair(
                        context,
                        en: 'Tap mic to speak',
                        hi: 'माइक दबाकर बोलें',
                      )),
          style: AppTextStyles.caption.copyWith(fontSize: 11),
        ),
      ],
    );
  }
}
