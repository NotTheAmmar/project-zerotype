import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_strings.dart';
import '../../config/theme.dart';
import '../../controllers/seller_profile_controller.dart';
import '../../models/seller_profile.dart';
import '../widgets/bilingual_text.dart';

/// Artisan seller profile and KYC onboarding screen matching the `sellers`
/// table schema (`seller_id`, `name`, `phone`, `cluster_name`, `state`,
/// `upi_vpa`).
class SellerProfileScreen extends StatefulWidget {
  const SellerProfileScreen({super.key});

  @override
  State<SellerProfileScreen> createState() => _SellerProfileScreenState();
}

class _SellerProfileScreenState extends State<SellerProfileScreen> {
  static const List<String> _indianStates = [
    'Andhra Pradesh',
    'Arunachal Pradesh',
    'Assam',
    'Bihar',
    'Chhattisgarh',
    'Goa',
    'Gujarat',
    'Haryana',
    'Himachal Pradesh',
    'Jharkhand',
    'Karnataka',
    'Kerala',
    'Madhya Pradesh',
    'Maharashtra',
    'Manipur',
    'Meghalaya',
    'Mizoram',
    'Nagaland',
    'Odisha',
    'Punjab',
    'Rajasthan',
    'Sikkim',
    'Tamil Nadu',
    'Telangana',
    'Tripura',
    'Uttar Pradesh',
    'Uttarakhand',
    'West Bengal',
    'Delhi',
    'Jammu & Kashmir',
    'Ladakh',
    'Puducherry',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _clusterController;
  late final TextEditingController _upiController;
  String _selectedState = '';

  @override
  void initState() {
    super.initState();
    final existing = context.read<SellerProfileController>().profile;
    _nameController = TextEditingController(text: existing.name);
    _phoneController = TextEditingController(text: existing.phone);
    _clusterController = TextEditingController(text: existing.clusterName);
    _upiController = TextEditingController(text: existing.upiVpa);
    _selectedState = existing.state;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _clusterController.dispose();
    _upiController.dispose();
    super.dispose();
  }

  /// Validates and saves the artisan profile locally and attempts backend sync.
  Future<void> _handleSave() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ctrl = context.read<SellerProfileController>();
    final updated = ctrl.profile.copyWith(
      name: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      clusterName: _clusterController.text.trim(),
      state: _selectedState,
      upiVpa: _upiController.text.trim(),
    );

    final saved = await ctrl.saveProfile(updated);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (saved) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: ctrl.isSyncedToBackend
              ? AppColors.successGreen
              : AppColors.primaryTeal,
          content: Text(
            ctrl.isSyncedToBackend
                ? AppStrings.pair(
                    context,
                    en: 'Profile saved and synced to ONDC seller store.',
                    hi: 'प्रोफ़ाइल सहेजी गई और सिंक हो गई।',
                  )
                : AppStrings.pair(
                    context,
                    en: 'Profile saved locally. Used on your next listing.',
                    hi: 'प्रोफ़ाइल फोन में सहेजी गई। अगली लिस्टिंग में उपयोग होगी।',
                  ),
          ),
        ),
      );
      Navigator.of(context).maybePop();
    } else {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppColors.alertRed,
          content: Text(
            AppStrings.pair(
              context,
              en: 'Could not save profile. Please try again.',
              hi: 'प्रोफ़ाइल सहेजी नहीं जा सकी। कृपया पुनः प्रयास करें।',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<SellerProfileController>();
    final profile = ctrl.profile;

    return Scaffold(
      backgroundColor: AppColors.warmCream,
      appBar: AppBar(
        backgroundColor: AppColors.warmCream,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        title: BilingualText(
          english: 'Artisan Seller Profile',
          local: 'कारीगर प्रोफ़ाइल',
          englishStyle: AppTextStyles.serifHeading().copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          localStyle: AppTextStyles.caption.copyWith(fontSize: 12),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildStatusBanner(profile, ctrl.isSyncedToBackend),
                const SizedBox(height: 20),
                _buildTextField(
                  controller: _nameController,
                  labelEn: 'Artisan / Guild Name *',
                  labelHi: 'कारीगर / समूह का नाम *',
                  hint: 'e.g. Meera Devi Handlooms',
                  icon: Icons.person_outline_rounded,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return AppStrings.pair(
                        context,
                        en: 'Please enter your name',
                        hi: 'कृपया अपना नाम लिखें',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _phoneController,
                  labelEn: 'Mobile Number',
                  labelHi: 'मोबाइल नंबर',
                  hint: 'e.g. +91 98765 43210',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _clusterController,
                  labelEn: 'Craft Cluster / Village *',
                  labelHi: 'शिल्प क्लस्टर / गांव *',
                  hint: 'e.g. Chanderi Handloom Cluster',
                  icon: Icons.location_city_outlined,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return AppStrings.pair(
                        context,
                        en: 'Please enter your craft cluster',
                        hi: 'कृपया अपना शिल्प क्लस्टर लिखें',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                _buildStateDropdown(),
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _upiController,
                  labelEn: 'UPI ID (for direct payouts)',
                  labelHi: 'UPI आईडी (सीधे भुगतान के लिए)',
                  hint: 'e.g. artisan@upi',
                  icon: Icons.account_balance_wallet_outlined,
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isNotEmpty && !trimmed.contains('@')) {
                      return AppStrings.pair(
                        context,
                        en: 'Enter a valid UPI ID (e.g. name@bank)',
                        hi: 'सही UPI आईडी लिखें (जैसे name@bank)',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: ctrl.isSaving ? null : _handleSave,
                    icon: ctrl.isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline_rounded),
                    label: Text(
                      AppStrings.pair(
                        context,
                        en: 'Save Seller Profile',
                        hi: 'प्रोफ़ाइल सहेजें',
                      ),
                      style: AppTextStyles.label.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryTeal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBanner(SellerProfile profile, bool isSynced) {
    final color = profile.isComplete
        ? AppColors.successGreen
        : AppColors.secondaryTerracotta;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            profile.isComplete
                ? Icons.verified_user_rounded
                : Icons.badge_outlined,
            color: color,
            size: 26,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.isComplete
                      ? AppStrings.pair(
                          context,
                          en: isSynced
                              ? 'ONDC Seller Profile Active'
                              : 'Profile Saved on Device',
                          hi: isSynced
                              ? 'ONDC विक्रेता प्रोफ़ाइल सक्रिय'
                              : 'प्रोफ़ाइल डिवाइस पर सहेजी गई',
                        )
                      : AppStrings.pair(
                          context,
                          en: 'Complete your artisan profile',
                          hi: 'अपनी कारीगर प्रोफ़ाइल पूरी करें',
                        ),
                  style: AppTextStyles.label.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ID: ${profile.sellerId}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String labelEn,
    required String labelHi,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.pair(context, en: labelEn, hi: labelHi),
          style: AppTextStyles.label.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: AppColors.primaryTeal),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.cardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.cardBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.primaryTeal,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStateDropdown() {
    final currentValue = _indianStates.contains(_selectedState)
        ? _selectedState
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.pair(context, en: 'State / UT', hi: 'राज्य / केंद्र शासित प्रदेश'),
          style: AppTextStyles.label.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: currentValue,
          isExpanded: true,
          hint: Text(
            AppStrings.pair(context, en: 'Select state', hi: 'राज्य चुनें'),
          ),
          decoration: InputDecoration(
            prefixIcon: const Icon(
              Icons.map_outlined,
              color: AppColors.primaryTeal,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.cardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.cardBorder),
            ),
          ),
          items: _indianStates
              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
              .toList(),
          onChanged: (value) => setState(() => _selectedState = value ?? ''),
        ),
      ],
    );
  }
}
