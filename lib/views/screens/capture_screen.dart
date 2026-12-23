import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../config/app_strings.dart';
import '../../config/routes.dart';
import '../../config/theme.dart';
import '../../controllers/capture_controller.dart';
import '../../controllers/catalog_controller.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> with WidgetsBindingObserver {
  bool _cameraInitStarted = false;
  CaptureController? _captureCtrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_cameraInitStarted && mounted) {
        _cameraInitStarted = true;
        _captureCtrl = context.read<CaptureController>();
        _captureCtrl!.initCamera();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _captureCtrl?.turnOffFlash();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _captureCtrl?.turnOffFlash();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CaptureController>(
      builder: (context, ctrl, _) {
        return PopScope(
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) {
              ctrl.turnOffFlash();
            }
          },
          child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // ── 1. Full-Screen Camera Viewfinder ────────────────────────
              _buildCameraPreview(ctrl),

              // ── 2. Subtle 3x3 Composition Grid ──────────────────────────
              if (ctrl.showGrid) _buildGridOverlay(),

              // ── 3. Top Floating App Bar ─────────────────────────────────
              _buildTopBar(context, ctrl),

              // ── 4. Quality Warning Floating Pill ────────────────────────
              if (ctrl.isQualityWarningBlur || ctrl.isQualityWarningLight)
                _buildQualityWarning(ctrl),

              // ── 5. Bottom Interactive Controls Dock ─────────────────────
              _buildBottomDock(context, ctrl),
            ],
          ),
        ),
        );
      },
    );
  }

  // ── Full-Screen Camera Preview with BoxFit.cover scale ──────────────────────
  Widget _buildCameraPreview(CaptureController ctrl) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final camera = ctrl.cameraController;
        if (ctrl.isCameraReady &&
            camera != null &&
            camera.value.isInitialized) {
          var scale =
              constraints.biggest.aspectRatio * camera.value.aspectRatio;
          if (scale < 1) scale = 1 / scale;

          return SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxWidth * camera.value.aspectRatio,
                child: CameraPreview(camera),
              ),
            ),
          );
        }

        // Elegant dark camera placeholder when loading or running on desktop/web
        return Container(
          color: const Color(0xFF121212),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.photo_camera_rounded,
                    size: 48,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  ctrl.isBusy
                      ? AppStrings.pair(
                          context,
                          en: 'Starting camera...',
                          hi: 'कैमरा शुरू हो रहा है...',
                        )
                      : AppStrings.pair(
                          context,
                          en: 'Camera Ready',
                          hi: 'कैमरा तैयार है',
                        ),
                  style: AppTextStyles.label.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 6),
                Text(
                  AppStrings.pair(
                    context,
                    en: 'Take a photo or pick from gallery',
                    hi: 'फोटो खींचें या नीचे गैलरी से चुनें',
                  ),
                  style: AppTextStyles.caption.copyWith(color: Colors.white60),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Subtle 3x3 Framing Grid ────────────────────────────────────────────────
  Widget _buildGridOverlay() {
    return IgnorePointer(
      child: Column(
        children: [
          Expanded(child: _buildGridRow()),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
          Expanded(child: _buildGridRow()),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
          Expanded(child: _buildGridRow()),
        ],
      ),
    );
  }

  Widget _buildGridRow() {
    return Row(
      children: [
        const Expanded(child: SizedBox()),
        Container(width: 1, color: Colors.white.withValues(alpha: 0.18)),
        const Expanded(child: SizedBox()),
        Container(width: 1, color: Colors.white.withValues(alpha: 0.18)),
        const Expanded(child: SizedBox()),
      ],
    );
  }

  // ── Top Floating Bar ───────────────────────────────────────────────────────
  Widget _buildTopBar(BuildContext context, CaptureController ctrl) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black.withValues(alpha: 0.75), Colors.transparent],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                // Back Button
                _buildCircleIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: AppStrings.pair(context, en: 'Back', hi: 'पीछे'),
                  onTap: () async {
                    await ctrl.turnOffFlash();
                    if (context.mounted) {
                      Navigator.of(context).maybePop();
                    }
                  },
                ),
                const Spacer(),

                // Photos Count Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24, width: 1),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.photo_library_outlined,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        AppStrings.pair(
                          context,
                          en: '${ctrl.photosTakenCount} Photo${ctrl.photosTakenCount == 1 ? '' : 's'}',
                          hi: '${ctrl.photosTakenCount} फ़ोटो',
                        ),
                        style: AppTextStyles.labelSmall.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),

                // Grid Toggle
                _buildCircleIconButton(
                  icon: ctrl.showGrid
                      ? Icons.grid_on_rounded
                      : Icons.grid_off_rounded,
                  tooltip: AppStrings.pair(context, en: 'Grid', hi: 'ग्रिड'),
                  isActive: ctrl.showGrid,
                  onTap: ctrl.toggleGrid,
                ),
                const SizedBox(width: 10),

                // Flash Toggle
                _buildCircleIconButton(
                  icon: ctrl.flashOn
                      ? Icons.flash_on_rounded
                      : Icons.flash_off_rounded,
                  tooltip: AppStrings.pair(context, en: 'Flash', hi: 'फ़्लैश'),
                  isActive: ctrl.flashOn,
                  onTap: ctrl.toggleFlash,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCircleIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive
                ? AppColors.tertiarySaffron.withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.45),
            border: Border.all(
              color: isActive ? AppColors.tertiarySaffron : Colors.white24,
              width: 1,
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color: isActive ? AppColors.tertiarySaffron : Colors.white,
          ),
        ),
      ),
    );
  }

  // ── Quality Warning Banner ─────────────────────────────────────────────────
  Widget _buildQualityWarning(CaptureController ctrl) {
    return Positioned(
      top: 90,
      left: 20,
      right: 20,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.warningAmber.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wb_incandescent_outlined,
                color: Colors.black87,
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                ctrl.isQualityWarningBlur
                    ? AppStrings.pair(
                        context,
                        en: 'Hold camera steady',
                        hi: 'फोटो थोड़ी धुंधली है',
                      )
                    : AppStrings.pair(
                        context,
                        en: 'Better light recommended',
                        hi: 'कम रोशनी',
                      ),
                style: AppTextStyles.caption.copyWith(
                  color: Colors.black87,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Bottom Controls Dock ───────────────────────────────────────────────────
  Widget _buildBottomDock(BuildContext context, CaptureController ctrl) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withValues(alpha: 0.92),
              Colors.black.withValues(alpha: 0.65),
              Colors.transparent,
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Open-Ended Photo Tray ──
                _buildPhotoTray(context, ctrl),
                const SizedBox(height: 18),

                // ── Shutter & Actions Row ──
                _buildShutterRow(context, ctrl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Open-Ended Photo Tray ─────────────────────────────────────────────────
  Widget _buildPhotoTray(BuildContext context, CaptureController ctrl) {
    if (ctrl.photosCount == 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.add_a_photo_outlined,
              size: 16,
              color: Colors.white70,
            ),
            const SizedBox(width: 8),
            Text(
              AppStrings.pair(
                context,
                en: 'Take craft photos (at least 1)',
                hi: 'शिल्प की तस्वीरें लें (कम से कम 1 ज़रूरी)',
              ),
              style: AppTextStyles.caption.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w500,
                fontSize: 11,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Counter badge
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryTeal.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primaryTeal.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: AppColors.primaryTeal,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppStrings.pair(
                        context,
                        en: '${ctrl.photosCount} photo${ctrl.photosCount > 1 ? 's' : ''} added',
                        hi: '${ctrl.photosCount} फ़ोटो जोड़ी गईं',
                      ),
                      style: AppTextStyles.caption.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Horizontal scrollable thumbnail filmstrip
        SizedBox(
          height: 68,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: ctrl.photosCount,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final path = ctrl.capturedPhotos[index];
              final isMain = index == 0;
              final isFile = !kIsWeb && File(path).existsSync();

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isMain ? AppColors.primaryTeal : Colors.white60,
                        width: isMain ? 2.0 : 1.0,
                      ),
                      color: Colors.black45,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: isFile
                          ? Image.file(File(path), fit: BoxFit.cover)
                          : (path.startsWith('http') ||
                                (kIsWeb && path.startsWith('blob:')))
                          ? Image.network(
                              path,
                              fit: BoxFit.cover,
                              headers: const {'bypass-tunnel-reminder': 'true'},
                              errorBuilder: (ctx, err, stack) => const Icon(
                                Icons.image,
                                color: Colors.white70,
                                size: 24,
                              ),
                            )
                          : const Icon(
                              Icons.image,
                              color: Colors.white70,
                              size: 24,
                            ),
                    ),
                  ),
                  // Index / Main badge
                  Positioned(
                    bottom: 2,
                    left: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: isMain
                            ? AppColors.primaryTeal
                            : Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isMain
                            ? AppStrings.pair(
                                context,
                                en: 'Main #1',
                                hi: 'मुख्य #1',
                              )
                            : '#${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  // Delete button
                  Positioned(
                    top: -6,
                    right: -6,
                    child: GestureDetector(
                      onTap: () => ctrl.removePhotoAt(index),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Shutter Row ────────────────────────────────────────────────────────────
  Widget _buildShutterRow(BuildContext context, CaptureController ctrl) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Gallery Button
        SizedBox(
          width: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(
                  Icons.photo_library_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                onPressed: ctrl.isBusy ? null : ctrl.pickFromGallery,
                tooltip: AppStrings.pair(
                  context,
                  en: 'Choose from gallery',
                  hi: 'गैलरी से चुनें',
                ),
              ),
              Text(
                AppStrings.pair(context, en: 'Gallery', hi: 'गैलरी'),
                style: AppTextStyles.caption.copyWith(
                  color: Colors.white70,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),

        // Shutter Button
        GestureDetector(
          onTap: ctrl.isBusy ? null : ctrl.capturePhoto,
          child: Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
            ),
            padding: const EdgeInsets.all(4),
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: ctrl.isBusy
                  ? const Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: AppColors.primaryTeal,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),

        // Next / Voice Button
        SizedBox(
          width: 72,
          child: ctrl.canProceed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        HapticFeedback.mediumImpact();
                        ctrl.ensurePendingCatalogId();
                        await ctrl.turnOffFlash();
                        if (context.mounted) {
                          final api = context.read<CatalogController?>()?.apiService;
                          if (api != null) {
                            unawaited(ctrl.startEarlyAnalysis(api));
                          }
                          Navigator.of(context).pushNamed(AppRoutes.voice);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(12),
                        backgroundColor: AppColors.primaryTeal,
                        foregroundColor: Colors.white,
                        elevation: 4,
                      ),
                      child: const Icon(Icons.arrow_forward_rounded, size: 22),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppStrings.pair(context, en: 'Voice', hi: 'आगे'),
                      style: AppTextStyles.caption.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                    ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
