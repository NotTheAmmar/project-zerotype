import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../models/catalog_item.dart';
import '../models/craft_attributes.dart';
import '../models/pricing_corridor.dart';
import '../models/sam2_refine_models.dart';
import '../models/seller_profile.dart';
import '../models/system2_models.dart';
import '../services/api_service.dart';
import '../services/audio_service.dart';
import '../services/bhashini_service.dart';
import '../services/storage_service.dart';
import 'pricing_controller.dart';

enum ProcessingStage {
  notStarted,
  imageProcessing,
  voiceProcessing,
  pricing,
  done,
  error,
}

class CatalogController extends ChangeNotifier {
  final ApiService _apiService;
  final AudioService _audioService;
  final StorageService _storageService;
  final BhashiniService _bhashiniService;

  CatalogController({
    required this._apiService,
    required this._audioService,
    required this._storageService,
    BhashiniService? bhashiniService,
  }) : _bhashiniService = bhashiniService ?? BhashiniService() {
    loadSavedCatalogs();
  }

  ProcessingStage _stage = ProcessingStage.notStarted;
  CatalogItem? _currentItem;
  List<CatalogItem> _savedCatalogs = [];
  bool _isLoadingCatalogs = false;
  bool _showStudioImage = false;
  bool _isSpeaking = false;
  bool _isPublishing = false;
  bool _publishSuccess = false;
  bool _isBackgroundSyncing = false;
  bool _isVerifyingSystem2 = false;
  bool _disposed = false;
  String? _errorMessage;
  List<String> _preferredLanguageCodes = const ['en', 'hi'];
  final Set<String> _activeSystem2Polls = {};

  /// Records the user's selected UI languages so background System 2 synthesis
  /// translates enriched titles/descriptions into the active language pair.
  void setPreferredLanguages(List<String> languageCodes) {
    final normalized = languageCodes
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();
    if (normalized.isEmpty) return;
    _preferredLanguageCodes = normalized;
  }

  List<String> _targetLanguagesFor(CatalogItem item) {
    return <String>{
      ..._preferredLanguageCodes,
      ...item.localizedDescriptions.keys,
      ...item.localizedTitles.keys,
      'en',
      'hi',
    }.where((c) => c.isNotEmpty).toList();
  }

  ApiService get apiService => _apiService;
  ProcessingStage get stage => _stage;
  CatalogItem? get currentItem => _currentItem;
  CatalogItem? get item => _currentItem;
  List<CatalogItem> get savedCatalogs => _savedCatalogs;
  bool get isLoadingCatalogs => _isLoadingCatalogs;
  bool get showStudioImage => _showStudioImage;
  bool get isSpeaking => _isSpeaking;
  bool get isPublishing => _isPublishing;
  bool get publishSuccess => _publishSuccess;
  bool get isBackgroundSyncing => _isBackgroundSyncing;
  bool get isVerifyingSystem2 => _isVerifyingSystem2;
  String? get errorMessage => _errorMessage;

  Future<void> loadSavedCatalogs() async {
    _isLoadingCatalogs = true;
    notifyListeners();
    try {
      // 1. Fast local load for immediate UI rendering
      final localCatalogs = await _storageService.loadCatalogs();
      _savedCatalogs = List.from(localCatalogs);
      notifyListeners();

      // 2. Remote sync: fetch active listings persisted in the backend database
      final remoteListings = await _apiService.fetchPublishedListings();
      final remoteIds = <String>{};
      if (remoteListings.isNotEmpty) {
        for (final remote in remoteListings) {
          remoteIds.add(remote.id);
          final idx = _savedCatalogs.indexWhere((c) => c.id == remote.id);
          if (idx >= 0) {
            final localItem = _savedCatalogs[idx];
            // Preserve local raw/gallery paths if remote doesn't yet have them
            final merged = remote.copyWith(
              rawImagePath: (remote.rawImagePath?.isNotEmpty == true)
                  ? remote.rawImagePath
                  : localItem.rawImagePath,
              studioImagePath: (remote.studioImagePath?.isNotEmpty == true)
                  ? remote.studioImagePath
                  : localItem.studioImagePath,
              rawGalleryImages: remote.rawGalleryImages.isNotEmpty
                  ? remote.rawGalleryImages
                  : localItem.rawGalleryImages,
              galleryImages: remote.galleryImages.isNotEmpty
                  ? remote.galleryImages
                  : localItem.galleryImages,
              system2Status: remote.system2Status ?? localItem.system2Status,
              exportDomainCode:
                  remote.exportDomainCode ?? localItem.exportDomainCode,
              needsSellerReview: remote.needsSellerReview.isNotEmpty
                  ? remote.needsSellerReview
                  : localItem.needsSellerReview,
              certificationSeals: remote.certificationSeals.isNotEmpty
                  ? remote.certificationSeals
                  : localItem.certificationSeals,
              craftTechniques: remote.craftTechniques.isNotEmpty
                  ? remote.craftTechniques
                  : localItem.craftTechniques,
              verificationQuestions: remote.verificationQuestions.isNotEmpty
                  ? remote.verificationQuestions
                  : localItem.verificationQuestions,
              duplicateMatches: remote.duplicateMatches.isNotEmpty
                  ? remote.duplicateMatches
                  : localItem.duplicateMatches,
              catalogSpecs: remote.catalogSpecs.isNotEmpty
                  ? remote.catalogSpecs
                  : localItem.catalogSpecs,
              voiceTranscript: (remote.voiceTranscript?.isNotEmpty == true)
                  ? remote.voiceTranscript
                  : localItem.voiceTranscript,
            );
            _savedCatalogs[idx] = merged;
            await _storageService.saveCatalog(merged);
          } else {
            _savedCatalogs.insert(0, remote);
            await _storageService.saveCatalog(remote);
          }
        }
      }

      // 3. Fire non-blocking offline -> online sync + deferred Kaggle image processing
      unawaited(syncPendingWithBackendAndKaggle(knownRemoteIds: remoteIds));
    } catch (e) {
      debugPrint('[CatalogController] Error loading catalogs: $e');
    } finally {
      _isLoadingCatalogs = false;
      notifyListeners();
    }
  }

  /// Syncs any offline-saved catalogs to Supabase/Render and, whenever the
  /// Kaggle BiRefNet GPU server is reachable, processes any catalog missing
  /// an AI studio photo (or having unprocessed local gallery photos) in the background.
  Future<int> syncPendingWithBackendAndKaggle({
    Set<String>? knownRemoteIds,
  }) async {
    if (_isBackgroundSyncing) return 0;
    _isBackgroundSyncing = true;
    int updatedCount = 0;

    try {
      final kaggleOnline = await _apiService.isKaggleHealthy();
      final snapshot = List<CatalogItem>.from(_savedCatalogs);

      for (final item in snapshot) {
        bool changed = false;
        CatalogItem working = item;

        final hasLocalRaw =
            (working.rawImagePath != null &&
                working.rawImagePath!.isNotEmpty &&
                !working.rawImagePath!.startsWith('http')) ||
            working.rawGalleryImages.any(
              (p) => p.isNotEmpty && !p.startsWith('http'),
            );
        final notSyncedRemotely =
            knownRemoteIds != null && !knownRemoteIds.contains(working.id);

        // 1. Ensure draft/published item & all raw images are synced to Supabase via Render
        if (hasLocalRaw || notSyncedRemotely) {
          await _syncToBackend(working);
          final refreshed = _savedCatalogs.firstWhere(
            (c) => c.id == working.id,
            orElse: () => working,
          );
          if (refreshed.rawImagePath != working.rawImagePath ||
              refreshed.rawGalleryImages.length !=
                  working.rawGalleryImages.length) {
            working = refreshed;
            changed = true;
          }
        }

        // 2. If Kaggle GPU is online and item lacks a processed studio photo, generate it now
        if (kaggleOnline) {
          final needsStudio =
              (working.studioImagePath == null ||
                  working.studioImagePath!.isEmpty ||
                  working.studioImagePath == working.rawImagePath ||
                  working.studioImagePath!.contains('/raw-craft-images/')) &&
              working.rawImagePath != null &&
              working.rawImagePath!.isNotEmpty;

          String? newStudioUrl;
          if (needsStudio) {
            try {
              newStudioUrl = await _apiService.processImageWithKaggle(
                working.rawImagePath!,
                catalogId: working.id,
                imageType: 'studio',
              );
              if (newStudioUrl != null &&
                  newStudioUrl.contains('/raw-craft-images/')) {
                newStudioUrl = null;
              }
            } catch (e) {
              debugPrint(
                '[CatalogController] Deferred Kaggle studio failed for ${working.id}: $e',
              );
            }
          }

          // Also process any raw gallery photos missing from processed `galleryImages`
          bool galleryChanged = false;
          final rawAngleSources = <String>[
            for (final r in working.rawGalleryImages)
              if (r.isNotEmpty && r != working.rawImagePath) r,
            for (final g in working.galleryImages)
              if (g.isNotEmpty &&
                  !g.startsWith('http') &&
                  g != working.rawImagePath &&
                  !working.rawGalleryImages.contains(g))
                g,
          ];
          final updatedGallery = <String>[
            for (final g in working.galleryImages)
              if (g.startsWith('http') &&
                  !g.contains('/raw-craft-images/') &&
                  g != working.rawImagePath)
                g,
          ];
          for (int i = updatedGallery.length; i < rawAngleSources.length; i++) {
            final src = rawAngleSources[i];
            try {
              final proc = await _apiService.processImageWithKaggle(
                src,
                catalogId: working.id,
                imageType: 'gallery_$i',
              );
              if (proc != null &&
                  proc.isNotEmpty &&
                  !proc.contains('/raw-craft-images/') &&
                  !updatedGallery.contains(proc)) {
                updatedGallery.add(proc);
                galleryChanged = true;
              }
            } catch (_) {}
          }

          if ((newStudioUrl != null && newStudioUrl.isNotEmpty) ||
              galleryChanged) {
            working = working.copyWith(
              studioImagePath:
                  (newStudioUrl != null && newStudioUrl.isNotEmpty)
                  ? newStudioUrl
                  : working.studioImagePath,
              rawGalleryImages: rawAngleSources.isNotEmpty
                  ? rawAngleSources
                  : working.rawGalleryImages,
              galleryImages: galleryChanged
                  ? updatedGallery
                  : working.galleryImages,
            );
            if (_currentItem?.id == working.id) {
              _currentItem = working;
            }
            await _storageService.saveCatalog(working);
            _updateSavedList(working);
            await _syncToBackend(working);
            if (working.studioImagePath?.startsWith('http') == true) {
              _precacheStudioImage(working.studioImagePath!);
            }
            updatedCount++;
            changed = true;
          }
        }

        if (changed) notifyListeners();
      }
    } catch (e) {
      debugPrint('[CatalogController] Background sync error: $e');
    } finally {
      _isBackgroundSyncing = false;
    }
    return updatedCount;
  }

  void setItem(CatalogItem item) {
    _currentItem = item;
    _stage = ProcessingStage.done;
    notifyListeners();
    if (item.system2Status == 'queued' || item.system2Status == 'processing') {
      _startSystem2PollIfNeeded(item.id);
    }
  }

  void _startSystem2PollIfNeeded(String productId) {
    if (productId.isEmpty || _activeSystem2Polls.contains(productId)) return;
    _activeSystem2Polls.add(productId);
    unawaited(
      _pollSystem2InBackground(productId).whenComplete(() {
        _activeSystem2Polls.remove(productId);
      }),
    );
  }

  /// Main pipeline: takes captured image + recorded audio → produces CatalogItem
  Future<void> processCatalog({
    required String imagePath,
    required String audioPath,
    List<String>? audioPaths,
    List<String>? galleryImagePaths,
    String? manualDimensions,
    String? catalogId,
    String voiceLanguage = 'hi',
    String primaryLanguage = 'en',
    String? secondaryLanguage = 'hi',
    String? precomputedCatalogId,
    String? precomputedRawUrl,
    String? precomputedStudioUrl,
    System2StatusResult? precomputedSystem2,
  }) async {
    _stage = ProcessingStage.imageProcessing;
    _errorMessage = null;
    _publishSuccess = false;
    setPreferredLanguages([
      primaryLanguage,
      if (secondaryLanguage != null && secondaryLanguage.isNotEmpty)
        secondaryLanguage,
    ]);
    notifyListeners();

    final catalogId = (precomputedCatalogId != null && precomputedCatalogId.isNotEmpty)
        ? precomputedCatalogId
        : const Uuid().v4();

    try {
      final result = await _apiService.processCatalog(
        imagePath: imagePath,
        audioPath: audioPath,
        audioPaths: audioPaths,
        galleryImagePaths: galleryImagePaths,
        manualDimensions: manualDimensions,
        catalogId: resolvedCatalogId,
        voiceLanguage: voiceLanguage,
        primaryLanguage: primaryLanguage,
        secondaryLanguage: secondaryLanguage,
        precomputedRawUrl: precomputedRawUrl,
        precomputedStudioUrl: precomputedStudioUrl,
        precomputedSystem2: precomputedSystem2,
        onStageComplete: (stage) {
          switch (stage) {
            case 0:
              _stage = ProcessingStage.imageProcessing;
            case 1:
              _stage = ProcessingStage.voiceProcessing;
            case 2:
              _stage = ProcessingStage.pricing;
          }
          notifyListeners();
        },
      );

      final resolvedRawGallery = result.rawGalleryImages.isNotEmpty
          ? result.rawGalleryImages
          : (galleryImagePaths ?? const <String>[]);

      final effectiveCatalogId =
          (result.catalogId != null && result.catalogId!.isNotEmpty)
              ? result.catalogId!
              : resolvedCatalogId;

      var builtItem = CatalogItem(
        id: effectiveCatalogId,
        createdAt: DateTime.now(),
        rawImagePath: result.rawImagePath ?? imagePath,
        studioImagePath: result.studioImagePath,
        audioPath: audioPath,
        rawGalleryImages: resolvedRawGallery,
        galleryImages: result.galleryImages,
        titleEn: result.titleEn,
        titleHi: result.titleHi,
        descriptionEn: result.descriptionEn,
        descriptionHi: result.descriptionHi,
        localizedTitles: result.localizedTitles,
        localizedDescriptions: result.localizedDescriptions,
        craftAttributes: result.craftAttributes,
        pricing: result.pricing,
        availableQuantity: result.spokenQuantity ?? 1,
        status: CatalogStatus.draft,
        voiceTranscript: result.voiceTranscript,
      );

      if (result.system2Result != null) {
        builtItem = _applySystem2Status(builtItem, result.system2Result!);
      }

      _currentItem = builtItem;

      // Warm the image cache now so both raw & studio photos are ready by the time
      // the user reaches the catalog screen (avoids visible load flash).
      if (result.studioImagePath != null &&
          result.studioImagePath!.startsWith('http')) {
        _precacheStudioImage(result.studioImagePath!);
      }
      if (result.rawImagePath != null &&
          result.rawImagePath!.startsWith('http')) {
        _precacheStudioImage(result.rawImagePath!);
      }

      // Persist locally and sync draft to backend DB
      await _storageService.saveCatalog(_currentItem!);
      _updateSavedList(_currentItem!);
      await _syncToBackend(_currentItem!);

      _stage = ProcessingStage.done;
      notifyListeners();

      if (result.catalogId != null &&
          result.catalogId!.isNotEmpty &&
          result.system2Result != null &&
          !result.system2Result!.isTerminal) {
        _startSystem2PollIfNeeded(effectiveCatalogId);
      } else if (result.system2Result == null &&
          result.studioImagePath != null &&
          result.studioImagePath!.isNotEmpty) {
        _startSystem2PollIfNeeded(effectiveCatalogId);
      }
    } catch (e) {
      _stage = ProcessingStage.error;
      _errorMessage = e.toString();
      notifyListeners();
    }
  }

  /// Creates a draft catalog directly when network or AI extraction fails,
  /// preserving artisan captured photos & audio so work is never lost.
  Future<void> createFallbackDraft({
    required String imagePath,
    String? audioPath,
    List<String>? galleryImagePaths,
    String? category,
  }) async {
    final existingStudio = _currentItem?.studioImagePath;
    final finalStudio =
        (existingStudio != null &&
            existingStudio.isNotEmpty &&
            existingStudio != imagePath &&
            !existingStudio.contains('/raw-craft-images/'))
        ? existingStudio
        : null;

    _currentItem = CatalogItem(
      id: const Uuid().v4(),
      createdAt: DateTime.now(),
      rawImagePath: imagePath,
      studioImagePath: finalStudio,
      audioPath: audioPath,
      rawGalleryImages: galleryImagePaths ?? const [],
      galleryImages: const [],
      titleEn: 'Handcrafted Artisan Item',
      titleHi: 'हस्तनिर्मित शिल्प उत्पाद',
      descriptionEn: 'Authentic handmade craft directly from generational artisan creators.',
      descriptionHi:
          'कुशल कारीगर द्वारा पारंपरिक विधि से हस्तनिर्मित उत्कृष्ट उत्पाद।',
      craftAttributes: CraftAttributes(
        category: (category != null && category != 'fallback')
            ? category
            : 'Handmade Craft',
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
      availableQuantity: 1,
      status: CatalogStatus.draft,
    );

    await _storageService.saveCatalog(_currentItem!);
    _updateSavedList(_currentItem!);
    await _syncToBackend(_currentItem!);

    _stage = ProcessingStage.done;
    _errorMessage = null;
    notifyListeners();
  }

  /// Updates current item manually (via edit form or manual adjustments).
  Future<void> updateCurrentItem(CatalogItem updated) async {
    _currentItem = updated;
    await _storageService.saveCatalog(_currentItem!);
    _updateSavedList(_currentItem!);
    notifyListeners();
    await _syncToBackend(_currentItem!);
  }

  Future<void> _syncToBackend(CatalogItem item) async {
    try {
      final Map<String, dynamic> res;
      if (item.status == CatalogStatus.published) {
        res = await _apiService.updateListingOnBackend(item);
      } else {
        res = await _apiService.saveDraftToBackend(item);
      }
      final returnedRaw = res['raw_image_url'] as String?;
      final returnedStudio = res['studio_image_url'] as String?;
      final returnedRawGallery = (res['raw_gallery_images'] as List?)
          ?.map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList();
      final returnedGallery = (res['gallery_images'] as List?)
          ?.map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList();
      if ((returnedRaw != null &&
              returnedRaw.isNotEmpty &&
              returnedRaw != item.rawImagePath) ||
          (returnedStudio != null &&
              returnedStudio.isNotEmpty &&
              returnedStudio != item.studioImagePath) ||
          (returnedRawGallery != null && returnedRawGallery.isNotEmpty) ||
          (returnedGallery != null && returnedGallery.isNotEmpty)) {
        final synced = item.copyWith(
          rawImagePath: (returnedRaw != null && returnedRaw.isNotEmpty)
              ? returnedRaw
              : item.rawImagePath,
          studioImagePath: (returnedStudio != null && returnedStudio.isNotEmpty)
              ? returnedStudio
              : item.studioImagePath,
          rawGalleryImages:
              (returnedRawGallery != null && returnedRawGallery.isNotEmpty)
              ? returnedRawGallery
              : item.rawGalleryImages,
          galleryImages: (returnedGallery != null && returnedGallery.isNotEmpty)
              ? returnedGallery
              : item.galleryImages,
        );
        if (_currentItem?.id == item.id) {
          _currentItem = synced;
        }
        await _storageService.saveCatalog(synced);
        _updateSavedList(synced);
      }
    } catch (e) {
      debugPrint('[CatalogController] Backend sync skipped (offline/local): $e');
    }
  }

  /// Speaks short status confirmations via Device Neural TTS (translated via Bhashini NMT).
  Future<void> _speakConfirmation({
    required String textEn,
    required String textHi,
    required String languageCode,
    String ttsLocale = 'hi-IN',
  }) async {
    try {
      String text;
      if (languageCode == 'en') {
        text = textEn;
      } else if (languageCode == 'hi') {
        text = textHi;
      } else {
        try {
          text = await _bhashiniService.translate(
            textEn,
            sourceLanguage: 'en',
            targetLanguage: languageCode,
          );
        } catch (_) {
          text = textEn;
        }
      }
      if (text.trim().isEmpty) return;

      await _audioService.speakText(
        text,
        locale: languageCode == 'en' ? 'en-IN' : ttsLocale,
      );
    } catch (e) {
      debugPrint('[CatalogController] Confirmation TTS skipped ($languageCode): $e');
    }
  }

  /// Modifies current item using AI voice command (Whisper STT + Qwen).
  Future<void> applyVoiceUpdate(
    String instruction, {
    String languageCode = 'hi',
    String? secondaryLanguageCode,
    String ttsLocale = 'hi-IN',
  }) async {
    if (_currentItem == null) return;
    try {
      final updated = await _apiService.updateCatalogWithInstruction(
        currentItem: _currentItem!,
        instruction: instruction,
        targetLanguages: [languageCode, ?secondaryLanguageCode],
      );
      await updateCurrentItem(updated);
      unawaited(
        _speakConfirmation(
          textEn: 'Your catalog listing has been updated.',
          textHi: 'कैटलॉग अपडेट कर दिया गया है।',
          languageCode: languageCode,
          ttsLocale: ttsLocale,
        ),
      );
    } catch (e) {
      debugPrint('[CatalogController] applyVoiceUpdate error: $e');
      rethrow;
    }
  }

  void togglePhotoView() {
    _showStudioImage = !_showStudioImage;
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  Future<void> speakReadback({
    String languageCode = 'hi',
    String ttsLocale = 'hi-IN',
  }) async {
    if (_currentItem == null || _isSpeaking) return;
    _isSpeaking = true;
    notifyListeners();

    try {
      final locDesc = _currentItem!.descriptionFor(languageCode)?.trim() ?? '';
      final descHi = _currentItem!.descriptionHi?.trim() ?? '';
      final descEn = _currentItem!.descriptionEn?.trim() ?? '';
      final textToSpeak = locDesc.isNotEmpty
          ? locDesc
          : (descHi.isNotEmpty
                ? descHi
                : (descEn.isNotEmpty
                      ? descEn
                      : (_currentItem!.titleFor(languageCode) ??
                            _currentItem!.titleHi ??
                            _currentItem!.titleEn ??
                            '')));

      if (textToSpeak.isNotEmpty) {
        final resolvedLocale = locDesc.isNotEmpty
            ? ttsLocale
            : (descHi.isNotEmpty ? 'hi-IN' : 'en-IN');
        await _audioService.speakText(textToSpeak, locale: resolvedLocale);
      }
    } catch (e) {
      debugPrint('[DeviceTTS] failed: $e');
      _errorMessage = 'Voice readback failed: $e';
    } finally {
      _isSpeaking = false;
      notifyListeners();
    }
  }

  Future<void> stopReadback() async {
    await _audioService.stopAllAudio();
    _isSpeaking = false;
    notifyListeners();
  }

  /// Publish to ONDC via the BPP backend.
  Future<void> publishToOndc([
    PricingController? pricingCtrl,
    int availableQuantity = 1,
    bool silent = false,
    String languageCode = 'hi',
    String ttsLocale = 'hi-IN',
  ]) async {
    if (_currentItem == null || _isPublishing) return;
    _isPublishing = true;
    _publishSuccess = false;
    _errorMessage = null;
    notifyListeners();

    final pricing = pricingCtrl?.corridor ?? _currentItem?.pricing;
    final qty = pricingCtrl?.availableQuantity ?? availableQuantity;

    if (pricing == null || pricing.floorPrice <= 0 || pricing.fairPrice <= 0) {
      _errorMessage =
          languageCode == 'en'
              ? 'Price must be greater than ₹0 before publishing'
              : 'मूल्य 0 से अधिक होना चाहिए / Price must be greater than ₹0 before publishing';
      _isPublishing = false;
      notifyListeners();
      return;
    }

    try {
      final response = await _apiService.publishToOndc(
        item: _currentItem!,
        pricing: pricing,
        availableQuantity: qty,
      );

      if (response['status'] == 'PUBLISHED') {
        final returnedRaw = response['raw_image_url'] as String?;
        final returnedStudio = response['studio_image_url'] as String?;
        final returnedRawGallery = (response['raw_gallery_images'] as List?)
            ?.map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList();
        final returnedGallery = (response['gallery_images'] as List?)
            ?.map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList();
        _currentItem = _currentItem!.copyWith(
          status: CatalogStatus.published,
          rawImagePath: (returnedRaw != null && returnedRaw.isNotEmpty)
              ? returnedRaw
              : _currentItem!.rawImagePath,
          studioImagePath: (returnedStudio != null && returnedStudio.isNotEmpty)
              ? returnedStudio
              : _currentItem!.studioImagePath,
          rawGalleryImages:
              (returnedRawGallery != null && returnedRawGallery.isNotEmpty)
              ? returnedRawGallery
              : _currentItem!.rawGalleryImages,
          galleryImages: (returnedGallery != null && returnedGallery.isNotEmpty)
              ? returnedGallery
              : _currentItem!.galleryImages,
        );
        await _storageService.saveCatalog(_currentItem!);
        _updateSavedList(_currentItem!);
        _publishSuccess = true;
        HapticFeedback.heavyImpact();

        _isPublishing = false;
        notifyListeners();

        if (!silent) {
          // Non-blocking confirmation TTS in the user's selected language so the
          // confirmation dialog appears immediately rather than after speech ends.
          unawaited(
            _speakConfirmation(
              textEn: 'Your craft listing is now published on ONDC.',
              textHi: 'आपका उत्पाद ओएनडीसी पर प्रकाशित हो गया है।',
              languageCode: languageCode,
              ttsLocale: ttsLocale,
            ),
          );
        }
        return;
      } else {
        _errorMessage = response['message'] ?? 'Publish failed';
      }
    } catch (e) {
      _errorMessage = 'Publish failed: ${e.toString()}';
    }

    _isPublishing = false;
    notifyListeners();
  }

  /// Warms the Flutter image cache for [url] in the background.
  /// Uses [NetworkImage] directly — no BuildContext needed.
  void _precacheStudioImage(String url) {
    final headers = url.contains('supabase.co')
        ? null
        : const {'ngrok-skip-browser-warning': 'true'};
    final provider = NetworkImage(url, headers: headers);
    provider
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener(
            (info, _) {}, // success — image is now in cache
            onError: (e, _) {}, // ignore cache-warm errors silently
          ),
        );
  }

  void reset() {
    _stage = ProcessingStage.notStarted;
    _currentItem = null;
    _showStudioImage = false;
    _isSpeaking = false;
    _isPublishing = false;
    _publishSuccess = false;
    _errorMessage = null;
    notifyListeners();
  }

  void _updateSavedList(CatalogItem item) {
    final index = _savedCatalogs.indexWhere((c) => c.id == item.id);
    if (index >= 0) {
      _savedCatalogs[index] = item;
    } else {
      _savedCatalogs.insert(0, item);
    }
    notifyListeners();
  }

  Future<void> unpublishCatalog(CatalogItem item) async {
    final draftItem = item.copyWith(status: CatalogStatus.draft);
    _currentItem = draftItem;
    await _storageService.saveCatalog(draftItem);
    _updateSavedList(draftItem);
    _publishSuccess = false;
    notifyListeners();

    try {
      await _apiService.unlistFromOndc(item.id);
    } catch (e) {
      debugPrint('[CatalogController] unlist failed: $e');
    }
  }

  Future<void> deleteCatalog(String id) async {
    await _storageService.deleteCatalog(id);
    _savedCatalogs.removeWhere((item) => item.id == id);
    if (_currentItem?.id == id) {
      _currentItem = null;
    }
    notifyListeners();

    try {
      await _apiService.deleteFromOndc(id);
    } catch (e) {
      debugPrint('[CatalogController] deleteFromOndc failed: $e');
    }
  }

  Future<void> _pollSystem2InBackground(String productId) async {
    for (int i = 0; i < 12; i++) {
      await Future.delayed(const Duration(seconds: 2));
      if (_disposed || _currentItem?.id != productId) return;
      final updated = await refreshSystem2Status(
        productId: productId,
        syncToBackend: true,
      );
      if (updated &&
          (_currentItem?.system2Status == 'completed' ||
              _currentItem?.system2Status == 'failed')) {
        return;
      }
    }
  }

  /// Polls `/api/v1/system2/status/{productId}` and merges enrichment onto `_currentItem`.
  Future<bool> refreshSystem2Status({
    String? productId,
    bool syncToBackend = true,
  }) async {
    final target = _currentItem;
    final id = productId ?? target?.id;
    if (id == null || id.isEmpty) return false;
    try {
      final statusResult = await _apiService.getSystem2Status(id);
      if (statusResult == null || _disposed) return false;
      if (_currentItem != null && _currentItem!.id == id) {
        var nextItem = _applySystem2Status(_currentItem!, statusResult);
        if (statusResult.isCompleted && statusResult.result != null) {
          nextItem = await _apiService.synthesizeRichDescription(
            item: nextItem,
            system2: statusResult,
            targetLanguages: _targetLanguagesFor(nextItem),
          );
        }
        if (_disposed || _currentItem?.id != id) return true;
        _currentItem = nextItem;
        await _storageService.saveCatalog(_currentItem!);
        _updateSavedList(_currentItem!);
        notifyListeners();
        if (syncToBackend && statusResult.isCompleted) {
          await _syncToBackend(_currentItem!);
        }
      }
      return true;
    } catch (e) {
      debugPrint('[CatalogController] refreshSystem2Status error: $e');
      return false;
    }
  }

  /// Submits seller answers to System 2 product-specific verification MCQs
  /// (`/api/v1/system2/verify/{productId}`) and updates listing fields, descriptions & review badges.
  Future<bool> submitSystem2VerificationAnswers(
    Map<String, dynamic> answers,
  ) async {
    final target = _currentItem;
    if (target == null || answers.isEmpty) return false;
    _isVerifyingSystem2 = true;
    notifyListeners();

    try {
      final updated = await _apiService.submitSystem2McqAnswers(
        productId: target.id,
        answers: answers,
      );
      if (_disposed) return false;

      var nextItem = target;
      if (updated != null) {
        nextItem = _applySystem2Status(
          target,
          updated,
          sealsExplicitlyAnswered: answers.containsKey('verify_certification_seals'),
          answeredSealsValue: answers['verify_certification_seals'],
        );
      } else {
        final resolvedPaths = target.verificationQuestions
            .where((q) => answers.containsKey(q.questionId))
            .map((q) => q.targetField)
            .toSet();
        final remainingReview = target.needsSellerReview
            .where((path) => !resolvedPaths.contains(path))
            .toList();
        final nextSeals = answers.containsKey('verify_certification_seals')
            ? _parseSealAnswer(answers['verify_certification_seals'])
            : target.certificationSeals;
        nextItem = target.copyWith(
          needsSellerReview: remainingReview,
          certificationSeals: nextSeals,
          catalogSpecs: {...target.catalogSpecs, ...answers},
        );
      }

      if (updated?.isCompleted != false) {
        nextItem = await _apiService.synthesizeRichDescription(
          item: nextItem,
          system2: updated,
          targetLanguages: _targetLanguagesFor(nextItem),
        );
      }
      if (_disposed) return false;

      _currentItem = nextItem;
      await _storageService.saveCatalog(_currentItem!);
      _updateSavedList(_currentItem!);
      await _syncToBackend(_currentItem!);
      return true;
    } catch (e) {
      debugPrint('[CatalogController] submitSystem2VerificationAnswers error: $e');
      return false;
    } finally {
      _isVerifyingSystem2 = false;
      if (!_disposed) notifyListeners();
    }
  }

  static List<String> _parseSealAnswer(dynamic raw) {
    final items = raw is List ? raw : [raw];
    return items
        .where((e) => e != null)
        .map((e) => e.toString().trim())
        .where(
          (s) =>
              s.isNotEmpty &&
              !s.toLowerCase().contains('no certification') &&
              s.toLowerCase() != 'none',
        )
        .toList();
  }

  /// Calls Kaggle SAM 2 / GrabCut refinement on [_currentItem] and returns the fast preview result.
  Future<CutoutRefinementResult?> refineCutoutInteractive({
    required List<Sam2TapPin> points,
    bool resetToAuto = false,
    String? sourceRawImagePathOrUrl,
    String? assetId,
  }) async {
    final target = _currentItem;
    if (target == null) return null;
    final rawSrc = sourceRawImagePathOrUrl ?? target.rawImagePath;
    return _apiService.refineCutout(
      productId: target.id,
      sourceRawImagePathOrUrl: rawSrc,
      points: points,
      resetToAuto: resetToAuto,
      assetId: assetId,
    );
  }

  /// Persists the seller-approved SAM 2 cutout preview URL to Render/Supabase,
  /// evicts any stale cached images, updates [_currentItem], and syncs the backend DB.
  Future<bool> saveRefinedCutout({
    required String previewUrl,
    int galleryIndex = -1,
  }) async {
    final target = _currentItem;
    if (target == null || previewUrl.isEmpty) return false;

    final imageType = galleryIndex >= 0 ? 'gallery_$galleryIndex' : 'studio';
    final finalUrl =
        await _apiService.persistStudioPreviewUrl(
          previewUrl,
          catalogId: target.id,
          imageType: imageType,
        ) ??
        previewUrl;

    // Clear stale image cache entries so UI immediately reflects the refined cutout.
    for (final stale in <String?>[
      target.studioImagePath,
      previewUrl,
      finalUrl,
    ]) {
      if (stale != null && stale.startsWith('http')) {
        try {
          await NetworkImage(stale).evict();
        } catch (_) {}
      }
    }

    CatalogItem updated;
    if (galleryIndex >= 0) {
      final nextGallery = List<String>.from(target.galleryImages);
      if (galleryIndex < nextGallery.length) {
        nextGallery[galleryIndex] = finalUrl;
      } else {
        nextGallery.add(finalUrl);
      }
      updated = target.copyWith(galleryImages: nextGallery);
    } else {
      updated = target.copyWith(studioImagePath: finalUrl);
    }

    _currentItem = updated;
    await _storageService.saveCatalog(updated);
    _updateSavedList(updated);
    notifyListeners();
    await _syncToBackend(updated);
    return true;
  }

  CatalogItem _applySystem2Status(
    CatalogItem item,
    System2StatusResult s2, {
    bool sealsExplicitlyAnswered = false,
    dynamic answeredSealsValue,
  }) {
    final existingAttrs = item.craftAttributes ?? const CraftAttributes();
    final s2Materials = s2.materialNames;
    final mergedSpecs = {...item.catalogSpecs, ...s2.catalogSpecs};
    final specDims = mergedSpecs['decor_dimensions']?.toString() ??
        mergedSpecs['dimensions']?.toString() ??
        mergedSpecs['size']?.toString();
    final specQty = mergedSpecs['pack_count']?.toString() ??
        mergedSpecs['net_quantity']?.toString();

    final updatedAttrs = existingAttrs.copyWith(
      category: (s2.ondcCategory != null && s2.ondcCategory!.isNotEmpty)
          ? s2.ondcCategory
          : existingAttrs.category,
      categoryId: (s2.domainCode != null && s2.domainCode!.isNotEmpty)
          ? s2.domainCode
          : existingAttrs.categoryId,
      materials: s2Materials.isNotEmpty ? s2Materials : existingAttrs.materials,
      genericName: (s2.apparentProduct != null && s2.apparentProduct!.isNotEmpty)
          ? s2.apparentProduct
          : existingAttrs.genericName,
      dimensions: (specDims != null && specDims.isNotEmpty)
          ? specDims
          : existingAttrs.dimensions,
      netQuantity: (specQty != null && specQty.isNotEmpty)
          ? specQty
          : existingAttrs.netQuantity,
    );

    final techniques = s2.craftTechniques;
    final seals = s2.certificationSeals;
    final List<String> resolvedSeals;
    if (sealsExplicitlyAnswered && !s2.hasTextAndSealsBlock) {
      resolvedSeals = _parseSealAnswer(answeredSealsValue);
    } else if (s2.hasTextAndSealsBlock) {
      resolvedSeals = seals;
    } else {
      resolvedSeals = seals.isNotEmpty ? seals : item.certificationSeals;
    }

    final existingDescEn = item.descriptionEn?.trim();
    final resolvedDescEn =
        (existingDescEn != null && existingDescEn.isNotEmpty)
            ? existingDescEn
            : ((s2.descriptionEn != null && s2.descriptionEn!.trim().isNotEmpty)
                ? s2.descriptionEn!.trim()
                : item.descriptionEn);

    return item.copyWith(
      titleEn: (s2.titleEn != null && s2.titleEn!.trim().isNotEmpty)
          ? s2.titleEn!.trim()
          : item.titleEn,
      descriptionEn: resolvedDescEn,
      craftAttributes: updatedAttrs,
      craftTechnique: techniques.isNotEmpty
          ? techniques.map(_formatTagLabel).join(', ')
          : item.craftTechnique,
      system2Status: s2.status,
      exportDomainCode: s2.domainCode ?? item.exportDomainCode,
      needsSellerReview: s2.needsSellerReview,
      certificationSeals: resolvedSeals,
      craftTechniques:
          techniques.isNotEmpty ? techniques : item.craftTechniques,
      verificationQuestions: s2.verificationQuestions.isNotEmpty
          ? s2.verificationQuestions
          : item.verificationQuestions,
      duplicateMatches: s2.duplicateMatches.isNotEmpty
          ? s2.duplicateMatches
          : item.duplicateMatches,
      catalogSpecs: mergedSpecs,
    );
  }

  static String _formatTagLabel(String raw) {
    return raw
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  /// Sends a single normalized SAM 2 tap refinement point for the current
  /// catalog item's [CatalogItem.kaggleJobId] and persists the updated studio
  /// image URL when returned.
  Future<Sam2RefineResult?> refineStudioCutout({
    required double normX,
    required double normY,
    bool isForeground = true,
  }) async {
    final item = _currentItem;
    final jobId = item?.kaggleJobId;
    if (item == null || jobId == null || jobId.isEmpty) return null;

    final result = await _apiService.refineCutoutWithSam2(
      jobId: jobId,
      normX: normX,
      normY: normY,
      isForeground: isForeground,
    );
    if (result != null) {
      final updatedUrl = result.marketplaceUrl;
      if (updatedUrl != null && updatedUrl.isNotEmpty) {
        final updatedItem = item.copyWith(studioImagePath: updatedUrl);
        await updateCurrentItem(updatedItem);
      }
    }
    return result;
  }

  /// Applies the seller's onboarding [profile] metadata onto the current item.
  Future<void> applySellerProfile(SellerProfile profile) async {
    final item = _currentItem;
    if (item == null || !profile.isComplete) return;
    final attrs = (item.craftAttributes ?? const CraftAttributes()).copyWith(
      artisanName: profile.effectiveName,
      clusterLocation: profile.effectiveClusterName,
    );
    await updateCurrentItem(
      item.copyWith(
        craftAttributes: attrs,
        guildName: profile.effectiveClusterName,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _audioService.stopTts();
    _bhashiniService.dispose();
    super.dispose();
  }
}
