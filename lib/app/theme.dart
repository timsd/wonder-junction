import 'package:flutter/material.dart';

/// Design tokens from `references/visual-style.md`.
///
/// Calm, luminous, hopeful palette. Never use red for errors or misses.
abstract final class WjColors {
  static const bgDeep = Color(0xFF17701F);
  static const bgMid = Color(0xFF2C9F2C);
  static const bgBright = Color(0xFF6FDC36);
  static const bgGlow = Color(0xFFD4FF8A);

  static const path = Color(0xFFF6FCEE);
  static const pathDot = Color(0xFF8FD35A);

  static const figureLight = Color(0xFFB4F55C);
  static const figureLightOutline = Color(0xFF106018);
  static const figureDark = Color(0xFF0C4A14);
  static const figureDarkOutline = Color(0xFF052E0A);

  static const ink = Color(0xFF0B3D12);
  static const inkSoft = Color(0xFF2F6B36);
  static const accentWarm = Color(0xFFFFD86B);
  static const gentle = Color(0xFFE9F7D7);

  // Stage palette accents
  static const stageSunrise = Color(0xFFFFE9A8);
  static const stageWater = Color(0xFF9ADBD0);
  static const stageGold = Color(0xFFFFD86B);
}

abstract final class WjRadii {
  static const double card = 16.0;
  static const double control = 12.0;
  static const double sheet = 20.0;
  static const double pill = 999.0;
}

abstract final class WjMotion {
  static const Curve defaultCurve = Curves.easeInOutCubic;
  static const Duration fast = Duration(milliseconds: 250);
  static const Duration medium = Duration(milliseconds: 450);
  static const Duration pull = Duration(milliseconds: 600);
}

abstract final class WjTextStyles {
  static const String fontFamily = 'Nunito';

  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    height: 32 / 28,
    fontWeight: FontWeight.w800,
    color: WjColors.ink,
  );

  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w700,
    color: WjColors.ink,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: WjColors.ink,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w600,
    color: WjColors.inkSoft,
  );

  static const TextStyle verse = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    height: 28 / 18,
    fontWeight: FontWeight.w600,
    color: WjColors.ink,
  );
}

abstract final class WjTheme {
  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: WjColors.bgMid,
      onPrimary: WjColors.path,
      secondary: WjColors.figureLight,
      onSecondary: WjColors.ink,
      tertiary: WjColors.accentWarm,
      onTertiary: WjColors.ink,
      // Keep error colors calm and non-punitive (never red).
      error: WjColors.inkSoft,
      onError: WjColors.path,
      surface: WjColors.path,
      onSurface: WjColors.ink,
      surfaceContainerHighest: WjColors.gentle,
      onSurfaceVariant: WjColors.inkSoft,
      outline: WjColors.pathDot,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: WjTextStyles.fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: WjColors.bgDeep,
      textTheme: const TextTheme(
        displaySmall: WjTextStyles.display,
        titleLarge: WjTextStyles.title,
        bodyLarge: WjTextStyles.body,
        bodyMedium: WjTextStyles.body,
        bodySmall: WjTextStyles.caption,
        labelLarge: TextStyle(
          fontFamily: WjTextStyles.fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: WjColors.path,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WjRadii.card),
          side: BorderSide(
            color: WjColors.pathDot.withValues(alpha: 0.45),
            width: 0.8,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: WjColors.path,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(WjRadii.control),
          borderSide: BorderSide(color: WjColors.pathDot.withValues(alpha: 0.6)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(WjRadii.control),
          borderSide: BorderSide(color: WjColors.pathDot.withValues(alpha: 0.6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(WjRadii.control),
          borderSide: const BorderSide(color: WjColors.bgMid, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: WjColors.path,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WjRadii.sheet),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: WjColors.path,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: WjColors.bgMid,
          foregroundColor: WjColors.path,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: WjColors.ink,
          side: const BorderSide(color: WjColors.pathDot, width: 1.5),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }
}

/// Radial luminous green background matching `visual-style.md` §1 (center 72% / 26%).
class WjBackground extends StatelessWidget {
  const WjBackground({
    super.key,
    required this.child,
    this.glowColor = WjColors.bgGlow,
  });

  final Widget child;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          // 72% horizontal -> 0.44 in [-1, 1]; 26% vertical -> -0.48 in [-1, 1].
          center: const Alignment(0.44, -0.48),
          radius: 1.35,
          colors: [
            glowColor,
            WjColors.bgBright,
            WjColors.bgMid,
            WjColors.bgDeep,
          ],
          stops: const [0.0, 0.28, 0.65, 1.0],
        ),
      ),
      child: child,
    );
  }
}
