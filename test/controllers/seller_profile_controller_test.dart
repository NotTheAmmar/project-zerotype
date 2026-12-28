import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_zerotype/controllers/seller_profile_controller.dart';
import 'package:project_zerotype/models/seller_profile.dart';
import 'package:project_zerotype/services/api_service.dart';
import 'package:project_zerotype/services/storage_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SellerProfile & SellerProfileController Tests', () {
    test('SellerProfile serializes and deserializes matching sellers schema', () {
      const profile = SellerProfile(
        sellerId: 'seller_abc123',
        name: 'Meera Devi',
        phone: '+91 9876543210',
        clusterName: 'Chanderi Handloom Cluster',
        state: 'Madhya Pradesh',
        upiVpa: 'meera@upi',
      );

      final json = profile.toJson();
      expect(json['seller_id'], 'seller_abc123');
      expect(json['cluster_name'], 'Chanderi Handloom Cluster');
      expect(json['upi_vpa'], 'meera@upi');

      final restored = SellerProfile.fromJson(json);
      expect(restored.sellerId, 'seller_abc123');
      expect(restored.name, 'Meera Devi');
      expect(restored.phone, '+91 9876543210');
      expect(restored.clusterName, 'Chanderi Handloom Cluster');
      expect(restored.state, 'Madhya Pradesh');
      expect(restored.upiVpa, 'meera@upi');
      expect(restored.isComplete, isTrue);
    });

    test('SellerProfileController persists locally and assigns stable ID', () async {
      final ctrl = SellerProfileController(
        storageService: StorageService(),
        apiService: MockApiService(),
        autoLoad: false,
      );
      await ctrl.loadProfile();
      expect(ctrl.isLoaded, isTrue);
      expect(ctrl.isProfileComplete, isFalse);

      final saved = await ctrl.saveProfile(
        const SellerProfile(
          name: 'Ramesh Kumhar',
          clusterName: 'Kumbharwada Pottery',
          state: 'Maharashtra',
        ),
      );

      expect(saved, isTrue);
      expect(ctrl.isProfileComplete, isTrue);
      expect(ctrl.isSyncedToBackend, isTrue);
      expect(ctrl.profile.sellerId, startsWith('seller_'));

      // Verify persisted across a fresh controller instance.
      final reloaded = SellerProfileController(
        storageService: StorageService(),
        apiService: MockApiService(),
        autoLoad: false,
      );
      await reloaded.loadProfile();
      expect(reloaded.profile.name, 'Ramesh Kumhar');
      expect(reloaded.profile.clusterName, 'Kumbharwada Pottery');

      await reloaded.clearProfile();
      expect(reloaded.isProfileComplete, isFalse);
      expect(reloaded.profile.sellerId, SellerProfile.defaultSellerId);
    });
  });
}
