import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/catalog_item.dart';
import '../models/seller_profile.dart';

class StorageService {
  static const String _catalogsKey = 'bazaarsetu_catalogs';
  static const String _sellerProfileKey = 'bazaarsetu_seller_profile';

  Future<List<CatalogItem>> loadCatalogs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_catalogsKey) ?? [];
    return raw
        .map((s) => CatalogItem.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveCatalog(CatalogItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_catalogsKey) ?? [];

    // Replace existing or add new
    final index = raw.indexWhere((s) {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return m['id'] == item.id;
    });

    final encoded = jsonEncode(item.toJson());
    if (index >= 0) {
      raw[index] = encoded;
    } else {
      raw.add(encoded);
    }

    await prefs.setStringList(_catalogsKey, raw);
  }

  Future<void> deleteCatalog(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_catalogsKey) ?? [];
    raw.removeWhere((s) {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return m['id'] == id;
    });
    await prefs.setStringList(_catalogsKey, raw);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_catalogsKey);
  }

  /// Loads the persisted [SellerProfile] from SharedPreferences, if present.
  Future<SellerProfile?> loadSellerProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sellerProfileKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return SellerProfile.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  /// Persists [profile] locally under [_sellerProfileKey].
  Future<void> saveSellerProfile(SellerProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sellerProfileKey, jsonEncode(profile.toJson()));
  }

  /// Removes the persisted seller profile from SharedPreferences.
  Future<void> clearSellerProfile() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sellerProfileKey);
  }
}
