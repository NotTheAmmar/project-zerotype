import 'package:flutter_test/flutter_test.dart';
import 'package:project_zerotype/controllers/capture_controller.dart';
import 'package:project_zerotype/models/system2_models.dart';
import 'package:project_zerotype/services/api_service.dart';
import 'package:project_zerotype/services/image_service.dart';

class _EarlyAnalysisApi extends MockApiService {
  @override
  Future<bool> isKaggleHealthy() async => true;

  @override
  Future<System2StatusResult?> getSystem2Status(String productId) async {
    return System2StatusResult(
      productId: productId,
      status: 'completed',
      exportDomainCode: 'ONDC:RET12',
      voicePrompts: const [
        VoiceInterviewStep(
          stepKey: 'story',
          titleEn: 'Weave Heritage',
          questionEn: 'Tell buyers about this silk weave.',
          hintEn: 'e.g. Chanderi border',
          inputMode: 'story',
        ),
        VoiceInterviewStep(
          stepKey: 'specs',
          titleEn: 'Saree Length & Care',
          questionEn: 'Confirm length and wash care.',
          hintEn: 'e.g. 6.2m with blouse piece',
          inputMode: 'saree_length',
        ),
      ],
      result: const {
        'product_identity': {
          'apparent_product': 'Chanderi Silk Saree',
        },
        'ondc_taxonomy': {
          'category': 'Sarees',
        },
      },
    );
  }
}

class FakeImageService extends ImageService {
  String? nextPhotoPath = '/tmp/fake_photo.jpg';
  bool isBlurry = false;
  bool isLowLight = false;

  @override
  Future<String?> capturePhoto() async {
    return nextPhotoPath;
  }

  @override
  Future<List<String>> pickMultipleFromGallery() async {
    return ['/tmp/gallery_photo.jpg'];
  }

  @override
  Future<ImageQualityResult> checkQuality(String path) async {
    return ImageQualityResult(isBlurry: isBlurry, isLowLight: isLowLight);
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CaptureController Tests', () {
    late FakeImageService fakeImageService;
    late CaptureController controller;

    setUp(() {
      fakeImageService = FakeImageService();
      controller = CaptureController(imageService: fakeImageService);
    });

    tearDown(() {
      controller.dispose();
    });

    test('Initial state has default settings and no photos', () {
      expect(controller.state, equals(CaptureState.idle));
      expect(controller.capturedImagePath, isNull);
      expect(controller.capturedAngles, isEmpty);
      expect(controller.activeAngleIndex, equals(0));
      expect(controller.photosTakenCount, equals(0));
      expect(controller.canProceed, isFalse);
      expect(controller.flashOn, isFalse);
      expect(controller.showGrid, isTrue);
      expect(controller.isBusy, isFalse);
      expect(controller.isQualityWarningBlur, isFalse);
      expect(controller.isQualityWarningLight, isFalse);
      expect(controller.detectedCategory, equals('fallback'));
      expect(controller.detectedObject, isEmpty);
      expect(controller.hasDetectedObject, isFalse);
    });

    test('Toggles flash and grid state correctly', () {
      expect(controller.flashOn, isFalse);
      controller.toggleFlash();
      expect(controller.flashOn, isTrue);
      controller.toggleFlash();
      expect(controller.flashOn, isFalse);

      expect(controller.showGrid, isTrue);
      controller.toggleGrid();
      expect(controller.showGrid, isFalse);
      controller.toggleGrid();
      expect(controller.showGrid, isTrue);
    });

    test(
      'Open-ended photo capturing allows unlimited photos and removal',
      () async {
        fakeImageService.nextPhotoPath = '/tmp/photo_1.jpg';
        await controller.capturePhoto();
        fakeImageService.nextPhotoPath = '/tmp/photo_2.jpg';
        await controller.capturePhoto();
        fakeImageService.nextPhotoPath = '/tmp/photo_3.jpg';
        await controller.capturePhoto();
        fakeImageService.nextPhotoPath = '/tmp/photo_4.jpg';
        await controller.capturePhoto();
        fakeImageService.nextPhotoPath = '/tmp/photo_5.jpg';
        await controller.capturePhoto();

        expect(controller.photosCount, equals(5));
        expect(controller.photosTakenCount, equals(5));
        expect(controller.capturedPhotos.length, equals(5));
        expect(controller.primaryPhoto, equals('/tmp/photo_1.jpg'));
        expect(controller.capturedImagePath, equals('/tmp/photo_1.jpg'));

        // Remove photo at index 1
        controller.removePhotoAt(1);
        expect(controller.photosCount, equals(4));
        expect(
          controller.capturedPhotos,
          equals([
            '/tmp/photo_1.jpg',
            '/tmp/photo_3.jpg',
            '/tmp/photo_4.jpg',
            '/tmp/photo_5.jpg',
          ]),
        );

        // Clear all
        controller.clearPhotos();
        expect(controller.photosCount, equals(0));
        expect(controller.canProceed, isFalse);
      },
    );

    test('setDetectedCategory updates category and labels', () {
      controller.setDetectedCategory(
        'apparel',
        objectName: 'Silk Dupatta',
        statusLabel: 'Dupatta detected • Good light',
      );
      expect(controller.detectedCategory, equals('apparel'));
      expect(controller.detectedObject, equals('Silk Dupatta'));
      expect(
        controller.detectedStatusLabel,
        equals('Dupatta detected • Good light'),
      );
    });

    test(
      'Capturing photos updates angle slots and advances active slot',
      () async {
        fakeImageService.nextPhotoPath = '/tmp/angle_0.jpg';
        await controller.capturePhoto();

        expect(controller.photosTakenCount, equals(1));
        expect(controller.capturedAngles[0], equals('/tmp/angle_0.jpg'));
        expect(controller.canProceed, isTrue);
        // Auto-advanced to slot 1
        expect(controller.activeAngleIndex, equals(1));

        // Capture slot 1
        fakeImageService.nextPhotoPath = '/tmp/angle_1.jpg';
        await controller.capturePhoto();
        expect(controller.photosTakenCount, equals(2));
        expect(controller.capturedAngles[1], equals('/tmp/angle_1.jpg'));
        expect(controller.activeAngleIndex, equals(2));
      },
    );

    test(
      'Quality warnings are set when image is blurry or low light',
      () async {
        fakeImageService.isBlurry = true;
        fakeImageService.isLowLight = true;

        await controller.capturePhoto();
        expect(controller.isQualityWarningBlur, isTrue);
        expect(controller.isQualityWarningLight, isTrue);

        // Retake clears warnings
        controller.retake();
        expect(controller.isQualityWarningBlur, isFalse);
        expect(controller.isQualityWarningLight, isFalse);
        expect(controller.detectedCategory, equals('fallback'));
        expect(controller.detectedObject, isEmpty);
        expect(controller.hasDetectedObject, isFalse);
      },
    );

    test(
      'retakeAngle removes specific angle slot and resets active index',
      () async {
        await controller.capturePhoto(); // slot 0
        expect(controller.capturedAngles.containsKey(0), isTrue);

        controller.retakeAngle(0);
        expect(controller.capturedAngles.containsKey(0), isFalse);
        expect(controller.activeAngleIndex, equals(0));
        expect(controller.canProceed, isFalse);
      },
    );

    test('confirmImage changes state to confirmed', () async {
      await controller.capturePhoto();
      expect(controller.state, equals(CaptureState.idle));

      controller.confirmImage();
      expect(controller.state, equals(CaptureState.confirmed));
    });

    test(
      'startEarlyAnalysis caches studio URL & System 2 prompts and resets on retake',
      () async {
        await controller.capturePhoto();
        final s2 = await controller.startEarlyAnalysis(
          _EarlyAnalysisApi(),
          pollInterval: Duration.zero,
          maxPolls: 2,
        );

        expect(s2, isNotNull);
        expect(controller.earlyCatalogId, isNotEmpty);
        expect(controller.earlyRawImageUrl, isNotEmpty);
        expect(controller.earlyStudioImageUrl, contains('photo-artisan-mock-studio'));
        expect(controller.detectedObject, equals('Chanderi Silk Saree'));
        expect(controller.earlySystem2Result?.voicePrompts.length, equals(2));

        controller.retake();
        expect(controller.earlyCatalogId, isNull);
        expect(controller.earlyRawImageUrl, isNull);
        expect(controller.earlyStudioImageUrl, isNull);
        expect(controller.earlySystem2Result, isNull);
      },
    );
  });
}
