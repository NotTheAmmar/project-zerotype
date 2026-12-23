import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/seller_profile.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';

/// Manages the artisan's seller profile locally and syncs it to the BPP
/// backend (`sellers` table) when the endpoint is reachable.
class SellerProfileController extends ChangeNotifier {
  final StorageService _storageService;
  final ApiService _apiService;

  SellerProfile _profile = const SellerProfile();
  bool _isLoaded = false;
  bool _isSaving = false;
  bool _isSyncedToBackend = false;
  String? _errorMessage;

  SellerProfileController({
    required this._storageService,
    required this._apiService,
    bool autoLoad = true,
  }) {
    if (autoLoad) {
      loadProfile();
    }
  }

  /// Current seller profile (empty defaults before onboarding).
  SellerProfile get profile => _profile;

  /// Whether the initial SharedPreferences read has completed.
  bool get isLoaded => _isLoaded;

  /// Whether a save/sync operation is currently in progress.
  bool get isSaving => _isSaving;

  /// Whether the most recent save succeeded against the BPP backend API.
  bool get isSyncedToBackend => _isSyncedToBackend;

  /// Optional error message from the last operation.
  String? get errorMessage => _errorMessage;

  /// True when the artisan has filled in required profile fields.
  bool get isProfileComplete => _profile.isComplete;

  /// Loads the persisted seller profile from local storage.
  Future<void> loadProfile() async {
    try {
      final stored = await _storageService.loadSellerProfile();
      if (stored != null) {
        _profile = stored;
      }
    } catch (e) {
      debugPrint('[SellerProfileController] loadProfile failed: $e');
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  /// Persists [updated] locally and attempts a non-blocking backend upsert.
  ///
  /// Assigns a stable `seller_id` on first save when still using the default
  /// placeholder ID. Returns `true` when saved locally; [isSyncedToBackend]
  /// reports whether the remote BPP endpoint accepted the record.
  Future<bool> saveProfile(SellerProfile updated) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final stableSellerId =
          (updated.sellerId.trim().isEmpty ||
              updated.sellerId == SellerProfile.defaultSellerId)
          ? 'seller_${const Uuid().v4().substring(0, 8)}'
          : updated.sellerId.trim();

      final normalized = updated.copyWith(
        sellerId: stableSellerId,
        name: updated.name.trim(),
        phone: updated.phone.trim(),
        clusterName: updated.clusterName.trim(),
        state: updated.state.trim(),
        upiVpa: updated.upiVpa.trim(),
        updatedAt: DateTime.now().toUtc(),
      );

      await _storageService.saveSellerProfile(normalized);
      _profile = normalized;

      try {
        _isSyncedToBackend = await _apiService.upsertSellerProfile(normalized);
      } catch (e) {
        debugPrint('[SellerProfileController] backend sync skipped: $e');
        _isSyncedToBackend = false;
      }

      return true;
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('[SellerProfileController] saveProfile failed: $e');
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Clears the locally saved seller profile back to defaults.
  Future<void> clearProfile() async {
    await _storageService.clearSellerProfile();
    _profile = const SellerProfile();
    _isSyncedToBackend = false;
    _errorMessage = null;
    notifyListeners();
  }
}
