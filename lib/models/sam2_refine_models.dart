/// Response from `POST /v1/jobs/{job_id}/refine` on `ai_backend` (SAM 2
/// single-tap edge refinement followed by Stage F polish and Stage G render).
class Sam2RefineResult {
  final String jobId;
  final String productId;
  final String status;
  final String sellerMessage;
  final String qualityCode;
  final Map<String, String> urls;
  final double? deltaE00;
  final double? boundaryF1;
  final double? maskIou;
  final bool verified;

  const Sam2RefineResult({
    required this.jobId,
    required this.productId,
    required this.status,
    this.sellerMessage = '',
    this.qualityCode = 'OK',
    this.urls = const {},
    this.deltaE00,
    this.boundaryF1,
    this.maskIou,
    this.verified = false,
  });

  /// Convenience getter for the refined marketplace studio image URL.
  String? get marketplaceUrl =>
      urls['marketplace'] ?? urls['studio'] ?? urls['marketplace_image'];

  /// Convenience getter for the refined thumbnail URL.
  String? get thumbnailUrl => urls['thumbnail'] ?? urls['thumb'];

  /// Deserializes a `JobStatusResponse` JSON payload returned by `/refine`.
  factory Sam2RefineResult.fromJson(Map<String, dynamic> json) {
    final rawUrls = json['urls'];
    final parsedUrls = <String, String>{};
    if (rawUrls is Map) {
      rawUrls.forEach((key, value) {
        if (value != null && value.toString().isNotEmpty) {
          parsedUrls[key.toString()] = value.toString();
        }
      });
    }

    final fidelity = json['fidelity'];
    final fidelityMap = fidelity is Map ? fidelity : null;

    return Sam2RefineResult(
      jobId: json['job_id']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'COMPLETED',
      sellerMessage: json['seller_message']?.toString() ?? '',
      qualityCode: json['quality_code']?.toString() ?? 'OK',
      urls: parsedUrls,
      deltaE00: (fidelityMap?['delta_e00'] as num?)?.toDouble(),
      boundaryF1: (fidelityMap?['boundary_f1'] as num?)?.toDouble(),
      maskIou: (fidelityMap?['mask_iou'] as num?)?.toDouble(),
      verified: fidelityMap?['verified'] == true,
    );
  }
}
