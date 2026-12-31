import 'package:flutter/material.dart';

enum NeoThemePreset {
  minimalMono,
  violetGlass,
  daylightLight,
}

class NeoRadii {
  static const double chip = 999;
  static const double badge = 10;
  static const double control = 14;
  static const double card = 26;
  static const double carouselCard = 28;
  static const double navBar = 999;
  static const double sheet = 32;
}

class NeoPalette extends ThemeExtension<NeoPalette> {
  final NeoThemePreset preset;
  final String displayName;
  final String subtitle;
  final bool isGlass;
  final bool isLight;
  final Color scaffoldBg;
  final Color surface;
  final Color surfaceAlt;
  final Color cardBorder;
  final Color borderActive;
  final Color accent;
  final Color accentSecondary;
  final Color accentSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color success;
  final Color warning;
  final Color danger;

  const NeoPalette({
    required this.preset,
    required this.displayName,
    required this.subtitle,
    required this.isGlass,
    required this.isLight,
    required this.scaffoldBg,
    required this.surface,
    required this.surfaceAlt,
    required this.cardBorder,
    required this.borderActive,
    required this.accent,
    required this.accentSecondary,
    required this.accentSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.success,
    required this.warning,
    required this.danger,
  });

  @override
  NeoPalette copyWith({
    NeoThemePreset? preset,
    String? displayName,
    String? subtitle,
    bool? isGlass,
    bool? isLight,
    Color? scaffoldBg,
    Color? surface,
    Color? surfaceAlt,
    Color? cardBorder,
    Color? borderActive,
    Color? accent,
    Color? accentSecondary,
    Color? accentSoft,
    Color? textPrimary,
    Color? textSecondary,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return NeoPalette(
      preset: preset ?? this.preset,
      displayName: displayName ?? this.displayName,
      subtitle: subtitle ?? this.subtitle,
      isGlass: isGlass ?? this.isGlass,
      isLight: isLight ?? this.isLight,
      scaffoldBg: scaffoldBg ?? this.scaffoldBg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      cardBorder: cardBorder ?? this.cardBorder,
      borderActive: borderActive ?? this.borderActive,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      accentSoft: accentSoft ?? this.accentSoft,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  NeoPalette lerp(ThemeExtension<NeoPalette>? other, double t) {
    if (other is! NeoPalette) return this;
    return NeoPalette(
      preset: t < 0.5 ? preset : other.preset,
      displayName: t < 0.5 ? displayName : other.displayName,
      subtitle: t < 0.5 ? subtitle : other.subtitle,
      isGlass: t < 0.5 ? isGlass : other.isGlass,
      isLight: t < 0.5 ? isLight : other.isLight,
      scaffoldBg: Color.lerp(scaffoldBg, other.scaffoldBg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      borderActive: Color.lerp(borderActive, other.borderActive, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

class NeoThemes {
  // Exact OG MinimalMonoPalette tokens (AMOLED black Swiss monochrome, zero glow)
  static const NeoPalette minimalMonoPalette = NeoPalette(
    preset: NeoThemePreset.minimalMono,
    displayName: 'Minimal Mono',
    subtitle: 'AMOLED Swiss monochrome',
    isGlass: false,
    isLight: false,
    scaffoldBg: Color(0xFF000000),
    surface: Color(0xFF0A0A0C),
    surfaceAlt: Color(0xFF141417),
    cardBorder: Color(0xFF26262B),
    borderActive: Color(0xFF3F3F46),
    accent: Color(0xFFFFFFFF),
    accentSecondary: Color(0xFFA1A1AA),
    accentSoft: Color(0x22FFFFFF),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF8E8E98),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  );

  // Exact OG VioletGlassPalette tokens (AMOLED black + soft violet + pink accent)
  static const NeoPalette violetGlassPalette = NeoPalette(
    preset: NeoThemePreset.violetGlass,
    displayName: 'Violet Glass',
    subtitle: 'Translucent violet & pink',
    isGlass: true,
    isLight: false,
    scaffoldBg: Color(0xFF000000),
    surface: Color(0xEB120E1C),
    surfaceAlt: Color(0xFF1B152A),
    cardBorder: Color(0xFF2E2347),
    borderActive: Color(0xFFA78BFA),
    accent: Color(0xFFA78BFA),
    accentSecondary: Color(0xFFF472B6),
    accentSoft: Color(0x2AA78BFA),
    textPrimary: Color(0xFFF7F4FF),
    textSecondary: Color(0xFFA79BC2),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFFB7185),
  );

  // Exact OG LightPalette tokens (crisp white cards + sky blue + violet accent)
  static const NeoPalette daylightLightPalette = NeoPalette(
    preset: NeoThemePreset.daylightLight,
    displayName: 'Daylight Light',
    subtitle: 'Crisp sky blue & white',
    isGlass: false,
    isLight: true,
    scaffoldBg: Color(0xFFF5F7FB),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEEF2F8),
    cardBorder: Color(0xFFE2E8F0),
    borderActive: Color(0xFF0284C7),
    accent: Color(0xFF0284C7),
    accentSecondary: Color(0xFF7C3AED),
    accentSoft: Color(0x1E0284C7),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  );

  static NeoPalette paletteFor(NeoThemePreset preset) {
    switch (preset) {
      case NeoThemePreset.minimalMono:
        return minimalMonoPalette;
      case NeoThemePreset.violetGlass:
        return violetGlassPalette;
      case NeoThemePreset.daylightLight:
        return daylightLightPalette;
    }
  }

  static ThemeData buildTheme(NeoThemePreset preset) {
    final p = paletteFor(preset);
    final brightness = p.isLight ? Brightness.light : Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: p.scaffoldBg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: p.accent,
        onPrimary: p.isLight
            ? Colors.white
            : (preset == NeoThemePreset.minimalMono ? Colors.black : const Color(0xFF000000)),
        secondary: p.accentSecondary,
        onSecondary: Colors.white,
        error: p.danger,
        onError: Colors.white,
        surface: p.surface,
        onSurface: p.textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: p.textPrimary,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      dividerColor: p.cardBorder,
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: p.cardBorder, width: 1),
        selectedColor: p.accentSoft,
        backgroundColor: p.surface,
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: p.textPrimary,
        ),
      ),
      extensions: [p],
    );
  }
}

extension NeoPaletteContext on BuildContext {
  NeoPalette get neo => Theme.of(this).extension<NeoPalette>()!;
}
