import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../config/app_strings.dart';
import '../../config/theme.dart';
import '../../models/system2_models.dart';

/// Opens the interactive SAM 2 / GrabCut cutout refinement bottom sheet.
Future<bool?> showSam2RefinementSheet(
  BuildContext context, {
  String? rawImagePath,
  String? studioImagePath,
  required Future<CutoutRefinementResult?> Function({
    required List<Sam2TapPin> points,
    bool resetToAuto,
    String? assetId,
  })
  onRequestRefine,
  required Future<bool> Function(String finalPreviewUrl) onSaveCutout,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.65,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollCtrl) => Sam2RefinementSheet(
        rawImagePath: rawImagePath,
        studioImagePath: studioImagePath,
        scrollController: scrollCtrl,
        onRequestRefine: onRequestRefine,
        onSaveCutout: onSaveCutout,
      ),
    ),
  );
}

/// Interactive cutout refinement UI allowing artisans to tap Keep (+) or
/// Remove (-) pins directly on the craft photo, preview the updated AI Studio
/// cutout live, undo or reset to the automatic BiRefNet cutout, and save.
class Sam2RefinementSheet extends StatefulWidget {
  /// Original camera photo path or URL (pixel space matches backend SAM 2).
  final String? rawImagePath;

  /// Current studio cutout URL or path shown in the live preview strip.
  final String? studioImagePath;

  /// Optional scroll controller supplied when presented in a draggable sheet.
  final ScrollController? scrollController;

  /// Invoked after every tap, undo, or reset to recompute the studio cutout.
  final Future<CutoutRefinementResult?> Function({
    required List<Sam2TapPin> points,
    bool resetToAuto,
    String? assetId,
  })
  onRequestRefine;

  /// Invoked when the seller confirms and saves the final cutout URL.
  final Future<bool> Function(String finalPreviewUrl) onSaveCutout;

  /// Creates an interactive cutout refinement panel.
  const Sam2RefinementSheet({
    super.key,
    this.rawImagePath,
    this.studioImagePath,
    this.scrollController,
    required this.onRequestRefine,
    required this.onSaveCutout,
  });

  @override
  State<Sam2RefinementSheet> createState() => _Sam2RefinementSheetState();
}

class _Sam2RefinementSheetState extends State<Sam2RefinementSheet> {
  static const double _defaultAspectRatio = 4.0 / 3.0;
  static const double _minAspectRatio = 0.55;
  static const double _maxAspectRatio = 1.85;

  final List<Sam2TapPin> _pins = [];
  bool _isForegroundTool = true;
  bool _showStudioFullCanvas = false;
  bool _isRefining = false;
  bool _isSaving = false;
  double _imageAspectRatio = _defaultAspectRatio;
  String? _previewStudioUrl;
  String? _assetId;
  String? _methodLabel;
  double? _lastLatencyMs;
  String? _statusMessage;
  bool _hasUnsavedRefinement = false;

  @override
  void initState() {
    super.initState();
    _previewStudioUrl = widget.studioImagePath;
    _resolveNaturalAspectRatio();
  }

  String? get _tapCanvasSource =>
      (widget.rawImagePath != null && widget.rawImagePath!.trim().isNotEmpty)
      ? widget.rawImagePath
      : widget.studioImagePath;

  Map<String, String>? _headersForUrl(String url) => url.contains('supabase.co')
      ? null
      : const {
          'bypass-tunnel-reminder': 'true',
          'ngrok-skip-browser-warning': 'true',
        };

  void _resolveNaturalAspectRatio() {
    final src = _tapCanvasSource;
    if (src == null || src.isEmpty) return;

    ImageProvider? provider;
    if (src.startsWith('http') || kIsWeb || src.startsWith('blob:')) {
      provider = NetworkImage(src, headers: _headersForUrl(src));
    } else if (File(src).existsSync()) {
      provider = FileImage(File(src));
    }
    if (provider == null) return;

    final stream = provider.resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      final w = info.image.width.toDouble();
      final h = info.image.height.toDouble();
      if (w > 0 && h > 0 && mounted) {
        setState(() {
          _imageAspectRatio = (w / h).clamp(_minAspectRatio, _maxAspectRatio);
        });
      }
      stream.removeListener(listener);
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  Future<void> _handleTapUp(TapUpDetails details, Size boxSize) async {
    if (_isRefining || _isSaving || _showStudioFullCanvas) return;
    if (boxSize.width <= 0 || boxSize.height <= 0) return;

    final normX = (details.localPosition.dx / boxSize.width).clamp(0.0, 1.0);
    final normY = (details.localPosition.dy / boxSize.height).clamp(0.0, 1.0);
    final pin = Sam2TapPin(
      normX: double.parse(normX.toStringAsFixed(4)),
      normY: double.parse(normY.toStringAsFixed(4)),
      isForeground: _isForegroundTool,
    );

    setState(() {
      _pins.add(pin);
      _isRefining = true;
      _statusMessage = null;
    });

    await _runRefinementRequest(resetToAuto: false);
  }

  Future<void> _undoLastPin() async {
    if (_pins.isEmpty || _isRefining || _isSaving) return;
    setState(() {
      _pins.removeLast();
      _isRefining = true;
      _statusMessage = null;
    });
    await _runRefinementRequest(resetToAuto: _pins.isEmpty);
  }

  Future<void> _resetToAutoCutout() async {
    if (_isRefining || _isSaving) return;
    setState(() {
      _pins.clear();
      _isRefining = true;
      _statusMessage = null;
    });
    await _runRefinementRequest(resetToAuto: true);
  }

  Future<void> _runRefinementRequest({required bool resetToAuto}) async {
    try {
      final res = await widget.onRequestRefine(
        points: List<Sam2TapPin>.unmodifiable(_pins),
        resetToAuto: resetToAuto,
        assetId: _assetId,
      );
      if (!mounted) return;

      if (res != null && res.studioImageUrl.isNotEmpty) {
        setState(() {
          _assetId = res.assetId.isNotEmpty ? res.assetId : _assetId;
          _previewStudioUrl = res.studioImageUrl;
          _methodLabel = res.methodUsed;
          _lastLatencyMs = res.latencyMs;
          _hasUnsavedRefinement = true;
          _statusMessage = resetToAuto
              ? 'Automatic studio cutout restored.'
              : 'Cutout updated with ${_pins.length} pin${_pins.length == 1 ? '' : 's'}.';
        });
      } else {
        setState(() {
          _statusMessage = 'GPU server offline or unreachable. Check KAGGLE_URL in GPU Settings.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isRefining = false);
      }
    }
  }

  Future<void> _saveApprovedCutout() async {
    final finalUrl = _previewStudioUrl;
    if (finalUrl == null || finalUrl.isEmpty || _isSaving || _isRefining) {
      return;
    }
    setState(() => _isSaving = true);
    try {
      final ok = await widget.onSaveCutout(finalUrl);
      if (mounted && ok) {
        Navigator.of(context).pop(true);
      } else if (mounted) {
        setState(() {
          _statusMessage = 'Could not save refined cutout. Please retry.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildImageDisplay(String? path, {BoxFit fit = BoxFit.contain}) {
    if (path != null && path.isNotEmpty) {
      if (path.startsWith('http') || kIsWeb || path.startsWith('blob:')) {
        return Image.network(
          path,
          key: ValueKey(path),
          fit: fit,
          headers: _headersForUrl(path),
          errorBuilder: (_, _, _) =>
              const Center(child: Icon(Icons.broken_image_outlined, size: 42)),
        );
      }
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(file, key: ValueKey(path), fit: fit);
      }
    }
    return const Center(
      child: Icon(Icons.image_not_supported_outlined, size: 42),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCanvasUrl = _showStudioFullCanvas
        ? (_previewStudioUrl ?? _tapCanvasSource)
        : _tapCanvasSource;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.warmCream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          _buildHeader(context),
          const SizedBox(height: 10),
          _buildModeSwitch(context),
          const SizedBox(height: 10),
          _buildInteractiveCanvas(context, activeCanvasUrl),
          const SizedBox(height: 12),
          _buildToolControls(context),
          const SizedBox(height: 12),
          _buildLivePreviewCard(context),
          if (_statusMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _statusMessage!,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _buildFooterActions(context),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.auto_fix_high_rounded, color: AppColors.primaryTeal),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppStrings.pair(
                  context,
                  en: 'Refine Cutout (SAM 2 Tap)',
                  hi: 'कटआउट सुधारें',
                ),
                style: AppTextStyles.subhead.copyWith(fontSize: 17),
              ),
              Text(
                AppStrings.pair(
                  context,
                  en: 'Tap craft parts to Keep (+) or background to Remove (-)',
                  hi: 'शिल्प हिस्से पर (+) या बैकग्राउंड पर (-) टैप करें',
                ),
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }

  Widget _buildModeSwitch(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment<bool>(
                value: false,
                icon: const Icon(Icons.touch_app_rounded, size: 16),
                label: Text(
                  AppStrings.pair(context, en: 'Place Pins', hi: 'पिन लगाएं'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                label: Text(
                  AppStrings.pair(
                    context,
                    en: 'Preview Cutout',
                    hi: 'कटआउट देखें',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
            selected: {_showStudioFullCanvas},
            onSelectionChanged: (sel) {
              setState(() => _showStudioFullCanvas = sel.first);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildInteractiveCanvas(BuildContext context, String? imageUrl) {
    final aspect = _showStudioFullCanvas ? 1.0 : _imageAspectRatio;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: aspect,
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final size = constraints.biggest;
            return GestureDetector(
              key: const Key('sam2_tap_canvas'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => _handleTapUp(details, size),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildImageDisplay(imageUrl, fit: BoxFit.contain),
                  if (!_showStudioFullCanvas)
                    for (int i = 0; i < _pins.length; i++)
                      Positioned(
                        left: (_pins[i].normX * size.width) - 13,
                        top: (_pins[i].normY * size.height) - 13,
                        child: _PinMarker(
                          index: i + 1,
                          isForeground: _pins[i].isForeground,
                        ),
                      ),
                  if (_isRefining)
                    Container(
                      color: Colors.black.withValues(alpha: 0.28),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                AppStrings.pair(
                                  context,
                                  en: 'Refining edges...',
                                  hi: 'किनारे सुधर रहे हैं...',
                                ),
                                style: AppTextStyles.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildToolControls(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ChoiceChip(
          avatar: const Icon(
            Icons.add_circle_outline,
            size: 16,
            color: Colors.teal,
          ),
          label: Text(
            AppStrings.pair(context, en: 'Keep (+)', hi: 'रखें (+)'),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: _isForegroundTool ? Colors.white : AppColors.textPrimary,
            ),
          ),
          selected: _isForegroundTool,
          selectedColor: AppColors.primaryTeal,
          backgroundColor: Colors.white,
          onSelected: (_) => setState(() {
            _isForegroundTool = true;
            _showStudioFullCanvas = false;
          }),
        ),
        ChoiceChip(
          avatar: Icon(
            Icons.remove_circle_outline,
            size: 16,
            color: _isForegroundTool
                ? AppColors.secondaryTerracotta
                : Colors.white,
          ),
          label: Text(
            AppStrings.pair(context, en: 'Remove (-)', hi: 'हटाएं (-)'),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: !_isForegroundTool ? Colors.white : AppColors.textPrimary,
            ),
          ),
          selected: !_isForegroundTool,
          selectedColor: AppColors.secondaryTerracotta,
          backgroundColor: Colors.white,
          onSelected: (_) => setState(() {
            _isForegroundTool = false;
            _showStudioFullCanvas = false;
          }),
        ),
        OutlinedButton.icon(
          onPressed: _pins.isEmpty || _isRefining ? null : _undoLastPin,
          icon: const Icon(Icons.undo_rounded, size: 16),
          label: Text(AppStrings.pair(context, en: 'Undo', hi: 'पूर्ववत')),
        ),
        TextButton.icon(
          onPressed: _isRefining ? null : _resetToAutoCutout,
          icon: const Icon(Icons.restart_alt_rounded, size: 16),
          label: Text(AppStrings.pair(context, en: 'Reset', hi: 'रीसेट')),
        ),
      ],
    );
  }

  Widget _buildLivePreviewCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => setState(() => _showStudioFullCanvas = true),
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppColors.warmCream,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.cardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: _buildImageDisplay(_previewStudioUrl, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.pair(
                    context,
                    en: 'Live AI Studio Preview',
                    hi: 'लाइव स्टूडियो प्रीव्यू',
                  ),
                  style: AppTextStyles.label.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  _methodLabel != null
                      ? '$_methodLabel · ${_lastLatencyMs?.round() ?? 0} ms'
                      : AppStrings.pair(
                          context,
                          en: 'Tap anywhere on the photo above to refine cutout edges',
                          hi: 'किनारे सुधारने के लिए ऊपर फोटो पर टैप करें',
                        ),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterActions(BuildContext context) {
    final canSave =
        _hasUnsavedRefinement &&
        _previewStudioUrl != null &&
        _previewStudioUrl!.isNotEmpty &&
        !_isRefining &&
        !_isSaving;

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _isSaving
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(
              AppStrings.pair(context, en: 'Cancel', hi: 'रद्द करें'),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: ElevatedButton.icon(
            onPressed: canSave ? _saveApprovedCutout : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryTeal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_rounded, size: 18),
            label: Text(
              AppStrings.pair(context, en: 'Save Cutout', hi: 'कटआउट सहेजें'),
            ),
          ),
        ),
      ],
    );
  }
}

class _PinMarker extends StatelessWidget {
  final int index;
  final bool isForeground;

  const _PinMarker({required this.index, required this.isForeground});

  @override
  Widget build(BuildContext context) {
    final color = isForeground
        ? AppColors.primaryTeal
        : AppColors.secondaryTerracotta;
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        isForeground ? '+$index' : '-$index',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
