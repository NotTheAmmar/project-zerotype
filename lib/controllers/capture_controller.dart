import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../config/constants.dart';
import '../models/system2_models.dart';
import '../services/api_service.dart';
import '../services/image_service.dart';

enum CaptureState { idle, previewing, confirmed }

class CaptureController extends ChangeNotifier {
  final ImageService _imageService;

  CaptureController({required this._imageService});

  CaptureState _state = CaptureState.idle;
  bool _isQualityWarningBlur = false;
  bool _isQualityWarningLight = false;
  bool _isBusy = false;

  // Open-ended photo list (no artificial limit)
  final List<String> _capturedPhotos = [];

  // Viewfinder controls
  bool _flashOn = false;
  bool _showGrid = true;
  String _detectedObject = '';
  String _detectedCategory =
      'fallback'; // 'pottery' | 'apparel' | 'wood_metal' | 'food' | 'fallback'
  String _detectedStatusLabel = 'अच्छी रोशनी में फोटो लें';
  String? _pendingCatalogId;

  // Early System 1 + System 2 analysis state started right after CaptureScreen -> VoiceScreen
  String? _earlyCatalogId;
  String? _earlyRawImageUrl;
  String? _earlyStudioImageUrl;
  System2StatusResult? _earlySystem2Result;
  bool _isEarlyAnalyzing = false;
  int _earlyAnalysisToken = 0;

  CaptureState get state => _state;
  List<String> get capturedPhotos => List.unmodifiable(_capturedPhotos);
  String? get primaryPhoto =>
      _capturedPhotos.isNotEmpty ? _capturedPhotos.first : null;
  String? get capturedImagePath => primaryPhoto;
  int get photosCount => _capturedPhotos.length;
  int get photosTakenCount => _capturedPhotos.length;
  bool get canProceed => _capturedPhotos.isNotEmpty;

  // Compatibility mapping for existing integrations
  Map<int, String> get capturedAngles => {
    for (int i = 0; i < _capturedPhotos.length; i++) i: _capturedPhotos[i],
  };
  int get activeAngleIndex => _capturedPhotos.length;

  bool get flashOn => _flashOn;
  bool get showGrid => _showGrid;
  bool get isQualityWarningBlur => _isQualityWarningBlur;
  bool get isQualityWarningLight => _isQualityWarningLight;
  bool get isBusy => _isBusy;
  bool get isCameraReady => _imageService.isInitialized;
  CameraController? get cameraController => _imageService.controller;

  String get detectedObject => _detectedObject;
  String get detectedCategory => _detectedCategory;
  String get detectedStatusLabel => _detectedStatusLabel;
  String? get pendingCatalogId => _pendingCatalogId;
  bool get hasDetectedObject =>
      _detectedObject.isNotEmpty && _detectedCategory != 'fallback';

  String? get earlyCatalogId => _earlyCatalogId;
  String? get earlyRawImageUrl => _earlyRawImageUrl;
  String? get earlyStudioImageUrl => _earlyStudioImageUrl;
  System2StatusResult? get earlySystem2Result => _earlySystem2Result;
  bool get isEarlyAnalyzing => _isEarlyAnalyzing;

  /// Kicks off raw upload, Kaggle BiRefNet cutout, and System 2 analysis in the background
  /// right as the artisan proceeds to VoiceScreen so voice questions can adapt mid-flow.
  Future<System2StatusResult?> startEarlyAnalysis(
    ApiService apiService, {
    Duration pollInterval = const Duration(milliseconds: 1500),
    int maxPolls = 20,
  }) async {
    final photoPath = primaryPhoto;
    if (photoPath == null || photoPath.isEmpty) return null;
    if (_earlySystem2Result != null && _earlySystem2Result!.isCompleted) {
      return _earlySystem2Result;
    }
    if (_isEarlyAnalyzing) return _earlySystem2Result;

    final token = _earlyAnalysisToken;
    final catalogId = _earlyCatalogId ?? const Uuid().v4();
    _earlyCatalogId = catalogId;
    _isEarlyAnalyzing = true;
    notifyListeners();

    try {
      // Run persistent raw upload & Kaggle GPU health check in parallel.
      final rawFuture = apiService
          .uploadImageWithDetails(
            photoPath,
            imageType: 'raw',
            catalogId: catalogId,
            baseUrl: AppConstants.bppBackendUrl,
          )
          .catchError((_) => null);
      final kaggleHealthyFuture = apiService
          .isKaggleHealthy()
          .catchError((_) => false);

      final rawRes = await rawFuture;
      final kaggleHealthy = await kaggleHealthyFuture;
      if (token != _earlyAnalysisToken) return null;

      final rawUrl = rawRes?.rawImageUrl ?? rawRes?.url;
      if (rawUrl != null && rawUrl.isNotEmpty) {
        _earlyRawImageUrl = rawUrl;
        notifyListeners();
      }

      if (!kaggleHealthy) {
        return null;
      }

      final studioUrl = await apiService
          .processImageWithKaggle(
            photoPath,
            catalogId: catalogId,
            imageType: 'studio',
          )
          .catchError((_) => null);
      if (token != _earlyAnalysisToken) return null;

      if (studioUrl != null &&
          studioUrl.isNotEmpty &&
          !studioUrl.contains('/raw-craft-images/')) {
        _earlyStudioImageUrl = studioUrl;
        notifyListeners();
      }

      bool explicitlyTriggered = false;
      for (int i = 0; i < maxPolls; i++) {
        if (token != _earlyAnalysisToken) return null;
        final status = await apiService
            .getSystem2Status(catalogId)
            .catchError((_) => null);
        if (token != _earlyAnalysisToken) return null;

        if (status != null) {
          _earlySystem2Result = status;
          if (status.isCompleted) {
            final productName = status.apparentProduct?.trim();
            if (productName != null && productName.isNotEmpty) {
              setDetectedCategory(
                status.ondcCategory ?? 'craft',
                objectName: productName,
                statusLabel: productName,
              );
            }
            return status;
          }
          if (status.isTerminal) {
            return status;
          }
        } else if (!explicitlyTriggered) {
          explicitlyTriggered = true;
          await apiService
              .triggerSystem2Analysis(productId: catalogId)
              .catchError((_) => false);
        }

        if (i < maxPolls - 1) {
          await Future.delayed(pollInterval);
        }
      }
      return _earlySystem2Result;
    } catch (e) {
      debugPrint('[CaptureController] startEarlyAnalysis error: $e');
      return null;
    } finally {
      if (token == _earlyAnalysisToken) {
        _isEarlyAnalyzing = false;
        notifyListeners();
      }
    }
  }

  /// Invalidates any in-flight early analysis (e.g. when retaking the primary photo).
  void resetEarlyAnalysis() {
    _earlyAnalysisToken++;
    _earlyCatalogId = null;
    _earlyRawImageUrl = null;
    _earlyStudioImageUrl = null;
    _earlySystem2Result = null;
    _isEarlyAnalyzing = false;
    _detectedCategory = 'fallback';
    _detectedObject = '';
    _detectedStatusLabel = 'अच्छी रोशनी में फोटो लें';
  }

  Future<void> initCamera() async {
    await _imageService.initCamera();
    notifyListeners();
  }

  Future<void> toggleFlash() async {
    _flashOn = !_flashOn;
    HapticFeedback.selectionClick();
    notifyListeners();
    await _imageService.setFlashMode(_flashOn);
  }

  Future<void> turnOffFlash() async {
    if (_flashOn) {
      _flashOn = false;
      notifyListeners();
    }
    await _imageService.setFlashMode(false);
  }

  void toggleGrid() {
    _showGrid = !_showGrid;
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  void selectAngleSlot(int index) {
    // Open-ended: selecting slot has no rigid boundary
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  void retakeAngle(int index) {
    removePhotoAt(index);
  }

  void removePhotoAt(int index) {
    if (index >= 0 && index < _capturedPhotos.length) {
      _capturedPhotos.removeAt(index);
      _clearWarnings();
      if (index == 0 || _capturedPhotos.isEmpty) {
        resetEarlyAnalysis();
      }
      HapticFeedback.selectionClick();
      notifyListeners();
    }
  }

  void removePhoto(String path) {
    final removedPrimary =
        _capturedPhotos.isNotEmpty && _capturedPhotos.first == path;
    if (_capturedPhotos.remove(path)) {
      _clearWarnings();
      if (removedPrimary || _capturedPhotos.isEmpty) {
        resetEarlyAnalysis();
      }
      HapticFeedback.selectionClick();
      notifyListeners();
    }
  }

  void clearPhotos() {
    _capturedPhotos.clear();
    _pendingCatalogId = null;
    _clearWarnings();
    resetEarlyAnalysis();
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  void setDetectedCategory(
    String category, {
    String? objectName,
    String? statusLabel,
  }) {
    _detectedCategory = category;
    if (objectName != null) _detectedObject = objectName;
    if (statusLabel != null) _detectedStatusLabel = statusLabel;
    notifyListeners();
  }

  Future<void> capturePhoto() async {
    if (_isBusy) return;
    _isBusy = true;
    _clearWarnings();
    notifyListeners();

    HapticFeedback.mediumImpact();

    try {
      final path = await _imageService.capturePhoto();
      if (path != null) {
        await _handleImagePath(path);
      }
    } catch (e) {
      debugPrint('[CaptureController] capturePhoto error: $e');
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> pickFromGallery() async {
    if (_isBusy) return;
    _isBusy = true;
    _clearWarnings();
    notifyListeners();

    try {
      final paths = await _imageService.pickMultipleFromGallery();
      bool anyBlurry = false;
      bool anyLowLight = false;
      for (final path in paths) {
        if (path.isNotEmpty && !_capturedPhotos.contains(path)) {
          await _handleImagePath(path);
          anyBlurry = anyBlurry || _isQualityWarningBlur;
          anyLowLight = anyLowLight || _isQualityWarningLight;
        }
      }
      _isQualityWarningBlur = anyBlurry;
      _isQualityWarningLight = anyLowLight;
    } catch (e) {
      debugPrint('[CaptureController] pickFromGallery error: $e');
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  void confirmImage() {
    if (_capturedPhotos.isNotEmpty) {
      _state = CaptureState.confirmed;
      HapticFeedback.lightImpact();
      notifyListeners();
    }
  }

  void retake() {
    _state = CaptureState.idle;
    _capturedPhotos.clear();
    _clearWarnings();
    resetEarlyAnalysis();
    _flashOn = false;
    _imageService.setFlashMode(false);
    notifyListeners();
  }

  Future<void> _handleImagePath(String path) async {
    final quality = await _imageService.checkQuality(path);
    _isQualityWarningBlur = quality.isBlurry;
    _isQualityWarningLight = quality.isLowLight;

    _capturedPhotos.add(path);
    _state = CaptureState
        .idle; // keep viewfinder active so seller can snap more photos
  }

  void _clearWarnings() {
    _isQualityWarningBlur = false;
    _isQualityWarningLight = false;
  }

  @override
  void dispose() {
    _imageService.dispose();
    super.dispose();
  }
}
