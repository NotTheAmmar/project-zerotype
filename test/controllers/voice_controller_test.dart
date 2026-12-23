import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_zerotype/controllers/voice_controller.dart';
import 'package:project_zerotype/models/system2_models.dart';
import 'package:project_zerotype/services/audio_service.dart';

class FakeAudioService extends AudioService {
  final StreamController<double> _controller =
      StreamController<double>.broadcast();
  bool startCalled = false;
  bool stopCalled = false;

  @override
  Future<Stream<double>> startRecording() async {
    startCalled = true;
    return _controller.stream;
  }

  @override
  Future<String?> stopRecording() async {
    stopCalled = true;
    return '/tmp/recorded_voice.wav';
  }

  void emitAmplitude(double amp) {
    _controller.add(amp);
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VoiceController Tests', () {
    late FakeAudioService fakeAudioService;
    late VoiceController controller;

    setUp(() {
      fakeAudioService = FakeAudioService();
      controller = VoiceController(audioService: fakeAudioService);
    });

    tearDown(() {
      controller.dispose();
    });

    test('Initial state is idle with 0 seconds and no audio path', () {
      expect(controller.state, equals(VoiceState.idle));
      expect(controller.recordingSeconds, equals(0));
      expect(controller.audioPath, isNull);
      expect(controller.hasRecording, isFalse);
      expect(controller.amplitudeHistory.length, equals(30));
      expect(controller.isSilent, isFalse);
    });

    test(
      'Category anchors return appropriate prompts for Hindi and English',
      () {
        // Apparel
        expect(
          VoiceController.getAnchorPrompt('apparel', lang: 'hi'),
          contains('कपड़ा'),
        );
        expect(
          VoiceController.getAnchorPrompt('apparel', lang: 'en'),
          contains('fabric'),
        );

        // Pottery
        expect(
          VoiceController.getAnchorPrompt('pottery', lang: 'hi'),
          contains('मिट्टी'),
        );
        expect(
          VoiceController.getAnchorPrompt('pottery', lang: 'en'),
          contains('clay or ceramic'),
        );

        // Wood & Metal
        expect(
          VoiceController.getAnchorPrompt('wood_metal', lang: 'hi'),
          contains('लकड़ी या धातु'),
        );
        expect(
          VoiceController.getAnchorPrompt('wood_metal', lang: 'en'),
          contains('wood or metal'),
        );

        // Food
        expect(
          VoiceController.getAnchorPrompt('food', lang: 'hi'),
          contains('पैकेट'),
        );
        expect(
          VoiceController.getAnchorPrompt('food', lang: 'en'),
          contains('packet'),
        );

        // Unknown category falls back gracefully
        expect(
          VoiceController.getAnchorPrompt('unknown_xyz', lang: 'hi'),
          contains('माइक दबाकर 2 बातें बताएं'),
        );
        expect(
          VoiceController.getAnchorPrompt('unknown_xyz', lang: 'en'),
          contains('Speak into mic 2 things'),
        );
      },
    );

    test('toggleRecording starts and stops recording accurately', () async {
      expect(controller.state, equals(VoiceState.idle));

      // 1. Start recording
      await controller.toggleRecording();
      expect(controller.state, equals(VoiceState.recording));
      expect(fakeAudioService.startCalled, isTrue);

      // Emit amplitude
      fakeAudioService.emitAmplitude(-20.0);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.amplitudeHistory.last, greaterThan(0.0));

      // 2. Stop recording
      await controller.toggleRecording();
      expect(controller.state, equals(VoiceState.stopped));
      expect(fakeAudioService.stopCalled, isTrue);
      expect(controller.hasRecording, isTrue);
      expect(controller.audioPath, equals('/tmp/recorded_voice.wav'));
    });

    test('reset clears recorded state back to idle', () async {
      await controller.toggleRecording();
      await controller.toggleRecording();
      expect(controller.hasRecording, isTrue);

      controller.reset();
      expect(controller.state, equals(VoiceState.idle));
      expect(controller.audioPath, isNull);
      expect(controller.recordingSeconds, equals(0));
      expect(controller.hasRecording, isFalse);
    });

    test('Guided 4-step voice interview state and navigation', () {
      expect(controller.totalSteps, equals(4));
      expect(controller.currentStep, equals(0));
      expect(controller.isFirstStep, isTrue);
      expect(controller.isLastStep, isFalse);
      expect(controller.currentStepData.key, equals('name'));

      controller.nextStep();
      expect(controller.currentStep, equals(1));
      expect(controller.currentStepData.key, equals('material'));

      controller.nextStep();
      expect(controller.currentStep, equals(2));
      expect(controller.currentStepData.key, equals('pricing'));

      controller.nextStep();
      expect(controller.currentStep, equals(3));
      expect(controller.isLastStep, isTrue);
      expect(controller.currentStepData.key, equals('dimensions'));

      controller.previousStep();
      expect(controller.currentStep, equals(2));
    });

    test('Manual dimensions configuration updates correctly', () {
      controller.setManualDimensions(
        length: '25',
        width: '15',
        height: '10',
        unit: 'inch',
        quantity: '2 units',
      );

      expect(controller.manualLength, equals('25'));
      expect(controller.manualWidth, equals('15'));
      expect(controller.manualHeight, equals('10'));
      expect(controller.manualUnit, equals('inch'));
      expect(controller.manualQuantity, equals('2 units'));
    });

    test('toggleRecording allows re-recording from stopped state and reset clears weight', () async {
      await controller.toggleRecording();
      await controller.toggleRecording();
      expect(controller.state, equals(VoiceState.stopped));

      // Tapping mic again from stopped starts a fresh recording
      await controller.toggleRecording();
      expect(controller.state, equals(VoiceState.recording));
      await controller.toggleRecording();

      controller.setManualDimensions(weight: '250', weightUnit: 'kg', unit: 'cm');
      controller.reset();
      expect(controller.manualWeight, isEmpty);
      expect(controller.manualWeightUnit, equals('g'));
      expect(controller.manualUnit, equals('inch'));
      expect(controller.state, equals(VoiceState.idle));
      expect(controller.isAdaptive, isFalse);
    });

    test(
      'applySystem2Adaptation updates prompts while keeping recordings and Step 4 chips satisfy completion',
      () async {
        await controller.jumpToStep(2);
        await controller.toggleRecording();
        await controller.toggleRecording();
        await controller.jumpToStep(0);
        await controller.toggleRecording();
        await controller.toggleRecording();

        // Ordered paths sort step 0 before step 2 regardless of recording order.
        expect(controller.orderedStepAudioPaths.length, equals(2));
        expect(controller.stepAudioPaths.keys.toList(), containsAll([0, 2]));

        await controller.applySystem2Adaptation(
          const System2StatusResult(
            productId: 'prod_saree_1',
            status: 'completed',
            voicePrompts: [
              VoiceInterviewStep(
                stepKey: 'story',
                titleEn: 'Weave Story',
                questionEn: 'Share the weave story of your Banarasi Saree.',
                hintEn: 'e.g. Katan silk',
                inputMode: 'story',
              ),
              VoiceInterviewStep(
                stepKey: 'craft',
                titleEn: 'Zari & Fabric',
                questionEn: 'Confirm fabric weave.',
                hintEn: 'Silk Mark',
                inputMode: 'craft',
              ),
              VoiceInterviewStep(
                stepKey: 'price_stock',
                titleEn: 'Price & Stock',
                questionEn: 'State price and count.',
                hintEn: 'e.g. 2500',
                inputMode: 'price_stock',
              ),
              VoiceInterviewStep(
                stepKey: 'specs',
                titleEn: 'Saree Length & Care',
                questionEn: 'Select saree length and wash care.',
                hintEn: '6.2m with blouse piece',
                inputMode: 'saree_length',
              ),
            ],
            result: {
              'product_identity': {'apparent_product': 'Banarasi Silk Saree'},
            },
          ),
        );

        expect(controller.isAdaptive, isTrue);
        expect(controller.adaptedProductName, equals('Banarasi Silk Saree'));
        expect(controller.steps[3].inputMode, equals('saree_length'));
        expect(controller.orderedStepAudioPaths.length, equals(2));

        controller.toggleSpecChip('6.2m (With Blouse)');
        controller.setManualSpecsSummary('Matching unstitched blouse');
        expect(controller.isStepSatisfied(3), isTrue);
        expect(
          controller.buildCombinedManualDetails(),
          contains('6.2m (With Blouse)'),
        );

        controller.reset();
        expect(controller.isAdaptive, isFalse);
        expect(controller.selectedSpecChips, isEmpty);
        expect(controller.steps[3].inputMode, equals('dimensions_material'));
      },
    );
  });
}
