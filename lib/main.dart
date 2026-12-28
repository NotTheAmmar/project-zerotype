import 'config/constants.dart';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'controllers/capture_controller.dart';
import 'controllers/catalog_controller.dart';
import 'controllers/language_controller.dart';
import 'controllers/pricing_controller.dart';
import 'controllers/seller_profile_controller.dart';
import 'controllers/voice_controller.dart';
import 'services/api_service.dart';
import 'services/audio_service.dart';
import 'services/image_service.dart';
import 'services/storage_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // .env is optional when running mock mode
  }
  await AppConstants.loadCustomConfig();

  // Pre-load language preferences so initialRoute can deterministically route on first frame
  final languageCtrl = LanguageController(autoLoad: false);
  await languageCtrl.loadLanguagePreference();

  final imageService = ImageService();
  final audioService = AudioService();
  final storageService = StorageService();
  final apiService = ApiService();

  final sellerProfileCtrl = SellerProfileController(
    storageService: storageService,
    apiService: apiService,
    autoLoad: false,
  );
  await sellerProfileCtrl.loadProfile();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: languageCtrl),
        ChangeNotifierProvider.value(value: sellerProfileCtrl),
        ChangeNotifierProvider(
          create: (_) => CaptureController(imageService: imageService),
        ),
        ChangeNotifierProvider(
          create: (_) => VoiceController(audioService: audioService),
        ),
        ChangeNotifierProvider(
          create: (_) => CatalogController(
            apiService: apiService,
            audioService: audioService,
            storageService: storageService,
          ),
        ),
        ChangeNotifierProvider(create: (_) => PricingController()),
      ],
      child: const BazaarSetuApp(),
    ),
  );
}
