import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

enum ScreenClass { mobile, tablet, desktop }

class PlatformUtils {
  PlatformUtils._();

  static bool get isWindows => !kIsWeb && Platform.isWindows;
  static bool get isIOS => !kIsWeb && Platform.isIOS;
  static bool get isDesktopPlatform =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);
  static bool get isTouchPrimary => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  static ScreenClass screenClassForWidth(double width) {
    if (width >= 1100) return ScreenClass.desktop;
    if (width >= 700) return ScreenClass.tablet;
    return ScreenClass.mobile;
  }

  static int posterGridColumns(double width) {
    if (width >= 1360) return 6;
    if (width >= 1080) return 5;
    if (width >= 800) return 4;
    if (width >= 540) return 3;
    return 2;
  }
}
