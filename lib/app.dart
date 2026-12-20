import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/cinema_theme.dart';
import 'providers/settings_provider.dart';
import 'ui/shell/adaptive_shell.dart';

class LuminaIptvApp extends ConsumerWidget {
  const LuminaIptvApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final locale = Locale(settings.language == 'en' ? 'en' : 'ar');

    return MaterialApp(
      title: 'Lumina IPTV',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: CinemaTheme.buildDarkTheme(),
      locale: locale,
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AdaptiveShell(),
    );
  }
}
