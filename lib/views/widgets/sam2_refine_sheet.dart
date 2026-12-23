import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../config/app_strings.dart';
import '../../config/theme.dart';
import '../../models/sam2_refine_models.dart';
import '../widgets/bilingual_text.dart';

/// Callback signature invoked when the seller taps a normalized coordinate
/// `(normX, normY)` on the cutout preview.
typedef Sam2TapCallback =
    Future<Sam2RefineResult?> Function(
      double normX,
      double normY,
      bool isForeground,
    );

class _TapMarker {
  final double normX;
  final double normY;
  final bool isForeground;

  const _TapMarker({
    required this.normX,
    required this.normY,
    required this.isForeground,
  });
}

/// Interactive bottom sheet for SAM 2 single-tap edge refinement against
/// `POST /v1/jobs/{job_id}/refine`.
class Sam2RefineSheet extends StatefulWidget {
  final String imagePath;
  final String? jobId;
  final Sam2TapCallback onRefineTap;

  const Sam2RefineSheet({
    super.key,
    required this.imagePath,
    required this.jobId,
    required this.onRefineTap,
  });

  @override
  State<Sam2RefineSheet> createState() => _Sam2RefineSheetState();
}

class _Sam2RefineSheetState extends State<Sam2RefineSheet> {
  bool _isForeground = true;
  bool _isRefining = false;
  late String _currentImagePath;
  int _cacheBustVersion = 0;
  final List<_TapMarker> _markers = [];
  Sam2RefineResult? _lastResult;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _currentImagePath = widget.imagePath;
  }

  /// Handles a tap on the image preview, converting local coordinates to
  /// normalized `[0.0, 1.0]` values expected by `TapRefineRequest`.
  Future<void> _handleTapUp(TapUpDetails details, Size renderSize) async {
    if (_isRefining || renderSize.width <= 0 || renderSize.height <= 0) return;

    final normX = (details.localPosition.dx / renderSize.width).clamp(0.0, 1.0);
    final normY = (details.localPosition.dy / renderSize.height).clamp(
      0.0,
      1.0,
    );

    if (widget.jobId == null || widget.jobId!.isEmpty) {
      setState(() {
        _statusMessage = AppStrings.pair(
          context,
          en: 'Connect Kaggle GPU and process the photo to enable edge refinement.',
          hi: 'किनारे सुधारने के लिए Kaggle GPU कनेक्ट करें।',
        );
      });
      return;
    }

    setState(() {
      _isRefining = true;
      _statusMessage = null;
      _markers.add(
        _TapMarker(normX: normX, normY: normY, isForeground: _isForeground),
      );
    });

    try {
      final result = await widget.onRefineTap(normX, normY, _isForeground);
      if (!mounted) return;
      if (result != null) {
        setState(() {
          _lastResult = result;
          _cacheBustVersion++;
          final nextUrl = result.marketplaceUrl;
          if (nextUrl != null && nextUrl.isNotEmpty) {
            _currentImagePath = nextUrl;
          }
          _statusMessage = result.sellerMessage.isNotEmpty
              ? result.sellerMessage
              : AppStrings.pair(
                  context,
                  en: 'Edge refined successfully.',
                  hi: 'किनारे सफलतापूर्वक सुधारे गए।',
                );
        });
      } else {
        setState(() {
          _statusMessage = AppStrings.pair(
            context,
            en: 'Could not reach SAM 2 GPU server. Please check connection.',
            hi: 'SAM 2 GPU सर्वर से संपर्क नहीं हो सका।',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isRefining = false);
      }
    }
  }

  Widget _buildPreviewImage() {
    final path = _currentImagePath;
    if (path.startsWith('http')) {
      final sep = path.contains('?') ? '&' : '?';
      final displayUrl = _cacheBustVersion > 0
          ? '$path${sep}v=$_cacheBustVersion'
          : path;
      return Image.network(
        displayUrl,
        fit: BoxFit.contain,
        headers: path.contains('supabase.co')
            ? null
            : const {
                'bypass-tunnel-reminder': 'true',
                'ngrok-skip-browser-warning': 'true',
              },
        errorBuilder: (_, _, _) => const Center(
          child: Icon(Icons.broken_image_outlined, size: 48),
        ),
      );
    }
    if (!kIsWeb && File(path).existsSync()) {
      return Image.file(File(path), fit: BoxFit.contain);
    }
    return const Center(child: Icon(Icons.image_outlined, size: 48));
  }

  @override
  Widget build(BuildContext context) {
    final hasJob = widget.jobId != null && widget.jobId!.isNotEmpty;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.auto_fix_high_rounded,
                  color: AppColors.primaryTeal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BilingualText(
                    english: 'Refine Cutout Edges (SAM 2)',
                    local: 'फोटो के किनारे सुधारें',
                    englishStyle: AppTextStyles.label.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                    localStyle: AppTextStyles.caption,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.pair(
                context,
                en: 'Tap any edge on the photo to keep product parts or remove leftover background.',
                hi: 'सामान रखने या पीछे का हिस्सा हटाने के लिए फोटो पर टैप करें।',
              ),
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    selected: _isForeground,
                    selectedColor: AppColors.successGreen.withValues(
                      alpha: 0.18,
                    ),
                    avatar: const Icon(
                      Icons.add_circle_outline_rounded,
                      size: 18,
                      color: AppColors.successGreen,
                    ),
                    label: Text(
                      AppStrings.pair(context, en: 'Keep Part', hi: 'हिस्सा रखें'),
                    ),
                    onSelected: (_) => setState(() => _isForeground = true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    selected: !_isForeground,
                    selectedColor: AppColors.alertRed.withValues(alpha: 0.18),
                    avatar: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 18,
                      color: AppColors.alertRed,
                    ),
                    label: Text(
                      AppStrings.pair(context, en: 'Remove BG', hi: 'बैकग्राउंड हटाएं'),
                    ),
                    onSelected: (_) => setState(() => _isForeground = false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 1.0,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    return GestureDetector(
                      onTapUp: (details) => _handleTapUp(details, size),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _buildPreviewImage(),
                          for (final marker in _markers)
                            Positioned(
                              left: marker.normX * size.width - 8,
                              top: marker.normY * size.height - 8,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: marker.isForeground
                                      ? AppColors.successGreen
                                      : AppColors.alertRed,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          if (_isRefining)
                            Container(
                              color: Colors.black.withValues(alpha: 0.25),
                              child: const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_statusMessage != null || !hasJob)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warmCream,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _statusMessage ??
                          AppStrings.pair(
                            context,
                            en: 'No active Kaggle GPU job ID for this photo yet.',
                            hi: 'इस फोटो के लिए सक्रिय GPU जॉब उपलब्ध नहीं है।',
                          ),
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (_lastResult?.maskIou != null ||
                        _lastResult?.deltaE00 != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (_lastResult?.maskIou != null)
                            'IoU: ${(_lastResult!.maskIou! * 100).toStringAsFixed(1)}%',
                          if (_lastResult?.deltaE00 != null)
                            'ΔE00: ${_lastResult!.deltaE00!.toStringAsFixed(2)}',
                        ].join(' • '),
                        style: AppTextStyles.labelSmall.copyWith(
                          color: AppColors.successGreen,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
