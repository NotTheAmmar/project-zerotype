import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/catalog_item.dart';
import '../../models/system2_models.dart';

/// Displays System 2 Visual Catalog Intelligence on [CatalogScreen]:
/// 1. Live System 2 analysis progress banner (while queued/processing)
/// 2. Duplicate catalog similarity alert (if matches found)
/// 3. Detected certification seals & craft technique pills
/// 4. Zero-fluff product-specific verification & completion MCQs
class System2IntelligenceSection extends StatefulWidget {
  final CatalogItem item;
  final bool isSubmitting;
  final bool isReadOnly;
  final VoidCallback? onRefreshStatus;
  final Future<bool> Function(Map<String, dynamic> answers) onSubmitMcqs;

  const System2IntelligenceSection({
    super.key,
    required this.item,
    required this.onSubmitMcqs,
    this.isSubmitting = false,
    this.isReadOnly = false,
    this.onRefreshStatus,
  });

  @override
  State<System2IntelligenceSection> createState() =>
      _System2IntelligenceSectionState();
}

class _System2IntelligenceSectionState
    extends State<System2IntelligenceSection> {
  final Map<String, dynamic> _selectedAnswers = {};
  final Map<String, TextEditingController> _customControllers = {};
  final Set<String> _customActive = {};
  bool _justVerified = false;

  @override
  void initState() {
    super.initState();
    _seedInitialAnswers(widget.item);
  }

  @override
  void didUpdateWidget(covariant System2IntelligenceSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _selectedAnswers.clear();
      _customActive.clear();
      _justVerified = false;
      _seedInitialAnswers(widget.item);
      return;
    }

    final questionsChanged =
        oldWidget.item.verificationQuestions.length !=
        widget.item.verificationQuestions.length;
    final sealsChanged = !_listEquals(
      oldWidget.item.certificationSeals,
      widget.item.certificationSeals,
    );
    if (questionsChanged) {
      _justVerified = false;
    }
    if (questionsChanged || sealsChanged) {
      _syncAnswersFromItem(widget.item);
    }
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _syncAnswersFromItem(CatalogItem item) {
    for (final q in item.verificationQuestions) {
      if (item.catalogSpecs.containsKey(q.questionId)) {
        _selectedAnswers[q.questionId] = item.catalogSpecs[q.questionId];
      } else if (q.questionId == 'verify_certification_seals') {
        _selectedAnswers[q.questionId] = item.certificationSeals.isNotEmpty
            ? List<String>.from(item.certificationSeals)
            : const ['No Certification Seal'];
      }
    }
    _seedInitialAnswers(item);
  }

  void _seedInitialAnswers(CatalogItem item) {
    for (final q in item.verificationQuestions) {
      if (_selectedAnswers.containsKey(q.questionId)) continue;
      if (item.catalogSpecs.containsKey(q.questionId)) {
        _selectedAnswers[q.questionId] = item.catalogSpecs[q.questionId];
        continue;
      }
      if (q.defaultOptionId != null && q.options.isNotEmpty) {
        final match = q.options.where((o) => o.optionId == q.defaultOptionId);
        if (match.isNotEmpty) {
          final val = match.first.value ?? match.first.label;
          _selectedAnswers[q.questionId] = q.allowMultiple ? [val] : val;
        }
      }
    }
  }

  @override
  void dispose() {
    for (final c in _customControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _hasContent {
    final item = widget.item;
    final inProgress =
        item.system2Status == 'queued' || item.system2Status == 'processing';
    return inProgress ||
        item.duplicateMatches.isNotEmpty ||
        item.certificationSeals.isNotEmpty ||
        item.craftTechniques.isNotEmpty ||
        item.needsSellerReview.isNotEmpty ||
        item.verificationQuestions.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasContent) return const SizedBox.shrink();

    final item = widget.item;
    final inProgress =
        item.system2Status == 'queued' || item.system2Status == 'processing';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (inProgress) ...[
          _buildAnalyzingBanner(),
          const SizedBox(height: 12),
        ],
        if (item.duplicateMatches.isNotEmpty) ...[
          _buildDuplicateBanner(item.duplicateMatches),
          const SizedBox(height: 12),
        ],
        if (item.certificationSeals.isNotEmpty ||
            item.craftTechniques.isNotEmpty) ...[
          _buildBadgesCard(item),
          const SizedBox(height: 12),
        ],
        if (!widget.isReadOnly &&
            (item.verificationQuestions.isNotEmpty ||
                item.needsSellerReview.isNotEmpty)) ...[
          _buildVerificationCard(item),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildAnalyzingBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primaryContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryTeal.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primaryTeal,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Analyzing craft details, seals & ONDC attributes...',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (widget.onRefreshStatus != null)
            TextButton(
              onPressed: widget.onRefreshStatus,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Refresh',
                style: AppTextStyles.labelSmall.copyWith(
                  color: AppColors.primaryTeal,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDuplicateBanner(List<System2DuplicateMatch> matches) {
    final top = matches.first;
    final pct = (top.similarity * 100).round();
    final label = top.titleEn.isNotEmpty ? top.titleEn : top.productId;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningAmberLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.warningAmber.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.content_copy_rounded,
            size: 18,
            color: AppColors.accentTerracotta,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Possible duplicate listing ($pct% match): $label',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadgesCard(CatalogItem item) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified_outlined,
                size: 16,
                color: AppColors.primaryTeal,
              ),
              const SizedBox(width: 6),
              Text(
                'Craft & Certification Marks',
                style: AppTextStyles.label.copyWith(fontSize: 13),
              ),
              if (item.exportDomainCode != null &&
                  item.exportDomainCode!.isNotEmpty) ...[
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warmCream,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Text(
                    item.exportDomainCode!,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final seal in item.certificationSeals)
                _buildBadgePill(
                  seal,
                  icon: Icons.workspace_premium_rounded,
                  bg: AppColors.successGreenLight,
                  fg: AppColors.successGreen,
                ),
              for (final tech in item.craftTechniques)
                _buildBadgePill(
                  _formatLabel(tech),
                  icon: Icons.handyman_outlined,
                  bg: AppColors.secondaryContainer,
                  fg: AppColors.accentTerracotta,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBadgePill(
    String text, {
    required IconData icon,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 5),
          Text(
            text,
            style: AppTextStyles.caption.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationCard(CatalogItem item) {
    final needsReviewCount = item.needsSellerReview.length;
    final hasQuestions = item.verificationQuestions.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: needsReviewCount > 0
              ? AppColors.warningAmber.withValues(alpha: 0.7)
              : AppColors.primaryTeal.withValues(alpha: 0.3),
          width: needsReviewCount > 0 ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                needsReviewCount > 0
                    ? Icons.fact_check_outlined
                    : Icons.check_circle_outline_rounded,
                size: 18,
                color: needsReviewCount > 0
                    ? AppColors.accentTerracotta
                    : AppColors.successGreen,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  needsReviewCount > 0
                      ? 'Quick Catalog Verification ($needsReviewCount check${needsReviewCount == 1 ? '' : 's'})'
                      : (_justVerified
                          ? 'Catalog Details Verified'
                          : 'Confirm Product Details'),
                  style: AppTextStyles.serifTitle().copyWith(fontSize: 16),
                ),
              ),
            ],
          ),
          if (needsReviewCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              'Tap the right options below to confirm AI predictions and complete ONDC specs.',
              style: AppTextStyles.caption,
            ),
          ],
          if (hasQuestions) ...[
            const SizedBox(height: 14),
            for (final q in item.verificationQuestions) ...[
              _buildQuestionBlock(q),
              const SizedBox(height: 14),
            ],
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                onPressed: widget.isSubmitting || _selectedAnswers.isEmpty
                    ? null
                    : () async {
                        final ok = await widget.onSubmitMcqs(
                          Map<String, dynamic>.from(_selectedAnswers),
                        );
                        if (ok && mounted) {
                          setState(() => _justVerified = true);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Catalog specs verified and updated • विवरण सत्यापित हुए',
                              ),
                              backgroundColor: AppColors.primaryTeal,
                              duration: Duration(seconds: 2),
                            ),
                          );
                        }
                      },
                icon: widget.isSubmitting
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
                  widget.isSubmitting
                      ? 'Saving...'
                      : (_justVerified
                          ? 'Update Verification'
                          : 'Confirm & Update Catalog'),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryTeal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ] else if (needsReviewCount > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: item.needsSellerReview
                  .map(
                    (f) => _buildBadgePill(
                      _formatFieldPath(f),
                      icon: Icons.edit_note_rounded,
                      bg: AppColors.warningAmberLight,
                      fg: AppColors.accentTerracotta,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuestionBlock(System2Mcq q) {
    final current = _selectedAnswers[q.questionId];
    final isVerify = q.purpose == 'verify_prediction';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                q.questionText,
                style: AppTextStyles.bodyMedium.copyWith(fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isVerify
                    ? AppColors.warningAmberLight
                    : AppColors.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                isVerify ? 'VERIFY' : 'SPEC',
                style: AppTextStyles.caption.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: isVerify
                      ? AppColors.accentTerracotta
                      : AppColors.primaryTeal,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final opt in q.options) _buildOptionChip(q, opt, current),
            if (q.allowCustomInput)
              ChoiceChip(
                label: Text(
                  'Other',
                  style: AppTextStyles.caption.copyWith(
                    color: _customActive.contains(q.questionId)
                        ? AppColors.primaryDark
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                selected: _customActive.contains(q.questionId),
                selectedColor: AppColors.primaryContainer,
                backgroundColor: AppColors.warmCream,
                onSelected: (_) {
                  setState(() {
                    _customActive.add(q.questionId);
                  });
                },
              ),
          ],
        ),
        if (_customActive.contains(q.questionId)) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _customControllers.putIfAbsent(
              q.questionId,
              () => TextEditingController(),
            ),
            decoration: InputDecoration(
              hintText: 'Enter custom value...',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onChanged: (txt) {
              final trimmed = txt.trim();
              setState(() {
                if (trimmed.isNotEmpty) {
                  _selectedAnswers[q.questionId] =
                      q.allowMultiple ? [trimmed] : trimmed;
                }
              });
            },
          ),
        ],
      ],
    );
  }

  Widget _buildOptionChip(
    System2Mcq q,
    System2McqOption opt,
    dynamic currentVal,
  ) {
    final optVal = opt.value ?? opt.label;
    final bool isSelected = q.allowMultiple
        ? (currentVal is List && currentVal.contains(optVal))
        : (currentVal == optVal);

    return FilterChip(
      label: Text(
        opt.isModelPrediction ? '${opt.label} (AI)' : opt.label,
        style: AppTextStyles.caption.copyWith(
          color: isSelected ? AppColors.primaryDark : AppColors.textPrimary,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      selected: isSelected,
      showCheckmark: true,
      checkmarkColor: AppColors.primaryTeal,
      selectedColor: AppColors.primaryContainer,
      backgroundColor: AppColors.warmCream,
      side: BorderSide(
        color: isSelected ? AppColors.primaryTeal : AppColors.cardBorder,
      ),
      onSelected: (_) {
        setState(() {
          _customActive.remove(q.questionId);
          if (q.allowMultiple) {
            final list = List<dynamic>.from(
              currentVal is List ? currentVal : const [],
            );
            if (list.contains(optVal)) {
              list.remove(optVal);
            } else {
              list.add(optVal);
            }
            if (list.isEmpty) {
              _selectedAnswers.remove(q.questionId);
            } else {
              _selectedAnswers[q.questionId] = list;
            }
          } else {
            _selectedAnswers[q.questionId] = optVal;
          }
        });
      },
    );
  }

  static String _formatLabel(String raw) {
    return raw
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static String _formatFieldPath(String path) {
    return path
        .replaceAll('[0]', '')
        .split('.')
        .last
        .replaceAll('_', ' ')
        .trim();
  }
}

