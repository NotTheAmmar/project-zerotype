/// Artisan seller profile matching the `sellers` table schema in
/// `beckn_backend/app/db.py`.
class SellerProfile {
  static const String defaultSellerId = 'default_artisan';
  static const String defaultArtisanName = 'BazaarSetu Artisan';
  static const String defaultClusterName = 'Chanderi Handloom Cluster';

  final String sellerId;
  final String name;
  final String phone;
  final String clusterName;
  final String state;
  final String upiVpa;
  final DateTime? updatedAt;

  const SellerProfile({
    this.sellerId = defaultSellerId,
    this.name = '',
    this.phone = '',
    this.clusterName = '',
    this.state = '',
    this.upiVpa = '',
    this.updatedAt,
  });

  /// Returns true when the minimum required onboarding fields are populated.
  bool get isComplete =>
      name.trim().isNotEmpty && clusterName.trim().isNotEmpty;

  /// Artisan name to publish, falling back to [defaultArtisanName] when unset.
  String get effectiveName =>
      name.trim().isNotEmpty ? name.trim() : defaultArtisanName;

  /// Craft cluster name to publish, falling back to [defaultClusterName].
  String get effectiveClusterName =>
      clusterName.trim().isNotEmpty ? clusterName.trim() : defaultClusterName;

  /// Returns a copy with specified fields replaced.
  SellerProfile copyWith({
    String? sellerId,
    String? name,
    String? phone,
    String? clusterName,
    String? state,
    String? upiVpa,
    DateTime? updatedAt,
  }) {
    return SellerProfile(
      sellerId: sellerId ?? this.sellerId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      clusterName: clusterName ?? this.clusterName,
      state: state ?? this.state,
      upiVpa: upiVpa ?? this.upiVpa,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Serializes this profile using the snake_case keys of the `sellers` table.
  Map<String, dynamic> toJson() => {
    'seller_id': sellerId,
    'name': name,
    'phone': phone.isEmpty ? null : phone,
    'cluster_name': clusterName.isEmpty ? null : clusterName,
    'state': state.isEmpty ? null : state,
    'upi_vpa': upiVpa.isEmpty ? null : upiVpa,
    'updated_at': updatedAt?.toIso8601String(),
  };

  /// Deserializes a [SellerProfile] from backend or SharedPreferences JSON.
  factory SellerProfile.fromJson(Map<String, dynamic> json) {
    final rawUpdated = json['updated_at']?.toString();
    return SellerProfile(
      sellerId: json['seller_id']?.toString().trim().isNotEmpty == true
          ? json['seller_id'].toString().trim()
          : defaultSellerId,
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      clusterName: json['cluster_name']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      upiVpa: json['upi_vpa']?.toString() ?? '',
      updatedAt: rawUpdated != null ? DateTime.tryParse(rawUpdated) : null,
    );
  }
}
