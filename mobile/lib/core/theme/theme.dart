import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

ThemeData buildBasmaTheme() {
  const scheme = ColorScheme.dark(
    primary: BasmaColors.primary,
    onPrimary: BasmaColors.onPrimary,
    primaryContainer: BasmaColors.primaryContainer,
    onPrimaryContainer: BasmaColors.ink2,
    secondary: BasmaColors.primary,
    onSecondary: BasmaColors.onPrimary,
    surface: BasmaColors.surface,
    onSurface: BasmaColors.on,
    onSurfaceVariant: BasmaColors.mute,
    error: BasmaColors.error,
    onError: BasmaColors.onPrimary,
    errorContainer: BasmaColors.errorContainer,
    outline: BasmaColors.outline,
    outlineVariant: BasmaColors.outline,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: kFont,
    scaffoldBackgroundColor: BasmaColors.bg,
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: BasmaColors.on, displayColor: BasmaColors.on, fontFamily: kFont),
    appBarTheme: const AppBarTheme(
      backgroundColor: BasmaColors.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: BasmaColors.primary,
      selectionColor: BasmaColors.primaryContainer,
      selectionHandleColor: BasmaColors.primary,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: BasmaColors.surface,
      contentTextStyle: TextStyle(fontFamily: kFont, color: BasmaColors.on, fontSize: 13.5),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: BasmaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BasmaRadius.lg),
        side: const BorderSide(color: BasmaColors.outline),
      ),
      titleTextStyle: const TextStyle(fontFamily: kFont, fontSize: 18, fontWeight: FontWeight.w600, color: BasmaColors.on),
      contentTextStyle: const TextStyle(fontFamily: kFont, fontSize: 13.5, color: BasmaColors.mute, height: 1.6),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: BasmaColors.surface),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: BasmaColors.primary),
    dividerColor: BasmaColors.outline,
  );
}

/// Text styles taken from the design (`font-size` / `font-weight` pairs).
abstract final class T {
  static const appTitle = TextStyle(fontSize: 19, fontWeight: FontWeight.w600, height: 1.3);
  static const title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600);
  static const meta = TextStyle(fontSize: 12, color: BasmaColors.mute);
  static const body = TextStyle(fontSize: 13, height: 1.5);
  static const sect = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
  static const num = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
}
