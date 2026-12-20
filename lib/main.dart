import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';
import 'app.dart';
import 'core/utils/platform_utils.dart';
import 'data/services/local_storage_service.dart';
import 'providers/storage_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize libmpv via media_kit before creating any Player instances
  MediaKit.ensureInitialized();

  // Configure desktop window minimum bounds on Windows
  if (PlatformUtils.isWindows) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      size: Size(1380, 840),
      minimumSize: Size(960, 620),
      center: true,
      backgroundColor: Color(0xFF08090D),
      title: 'Lumina IPTV',
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  // Initialize Hive persistence and disk cache directory
  final storage = LocalStorageService();
  await storage.init();

  runApp(
    ProviderScope(
      overrides: [
        localStorageProvider.overrideWithValue(storage),
      ],
      child: const LuminaIptvApp(),
    ),
  );
}
