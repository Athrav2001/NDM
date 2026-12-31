import 'package:flutter/material.dart';

enum NeoThemePreset {
  minimalMono,
  violetGlass,
  daylightLight,
}

class NeoPalette extends ThemeExtension<NeoPalette> {
  final NeoThemePreset preset;
  final String displayName;
  final String subtitle;
  final bool isGlass;
  final Color scaffoldBg;
  final Color surface;
  final Color surfaceAlt;
  final Color cardBorder;
  final Color accent;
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
    required this.scaffoldBg,
    required this.surface,
    required this.surfaceAlt,
    required this.cardBorder,
    required this.accent,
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
    Color? scaffoldBg,
    Color? surface,
    Color? surfaceAlt,
    Color? cardBorder,
    Color? accent,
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
      scaffoldBg: scaffoldBg ?? this.scaffoldBg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      cardBorder: cardBorder ?? this.cardBorder,
      accent: accent ?? this.accent,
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
      scaffoldBg: Color.lerp(scaffoldBg, other.scaffoldBg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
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
  static const NeoPalette minimalMonoPalette = NeoPalette(
    preset: NeoThemePreset.minimalMono,
    displayName: 'Minimal Mono',
    subtitle: 'Pure monochrome dark minimalism',
    isGlass: false,
    scaffoldBg: Color(0xFF0A0A0B),
    surface: Color(0xFF141416),
    surfaceAlt: Color(0xFF1E1E22),
    cardBorder: Color(0xFF2B2B30),
    accent: Color(0xFFF5F5F7),
    accentSoft: Color(0x26FFFFFF),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFF9A9AA3),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  );

  static const NeoPalette violetGlassPalette = NeoPalette(
    preset: NeoThemePreset.violetGlass,
    displayName: 'Violet Glass',
    subtitle: 'Frosted dark cards with violet glow',
    isGlass: true,
    scaffoldBg: Color(0xFF0C0818),
    surface: Color(0x991C1433),
    surfaceAlt: Color(0xB3281E47),
    cardBorder: Color(0x55A78BFA),
    accent: Color(0xFFA78BFA),
    accentSoft: Color(0x338B5CF6),
    textPrimary: Color(0xFFF5F3FF),
    textSecondary: Color(0xFFC4B5FD),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFFB7185),
  );

  static const NeoPalette daylightLightPalette = NeoPalette(
    preset: NeoThemePreset.daylightLight,
    displayName: 'Daylight Light',
    subtitle: 'Crisp airy daylight experience',
    isGlass: false,
    scaffoldBg: Color(0xFFF4F6FA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEAEEF5),
    cardBorder: Color(0xFFD8DFEB),
    accent: Color(0xFF2563EB),
    accentSoft: Color(0x1A2563EB),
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
    final isLight = preset == NeoThemePreset.daylightLight;
    final brightness = isLight ? Brightness.light : Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: p.scaffoldBg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: p.accent,
        onPrimary: isLight
            ? Colors.white
            : (preset == NeoThemePreset.minimalMono ? Colors.black : const Color(0xFF0C0818)),
        secondary: p.accent,
        onSecondary: isLight ? Colors.white : Colors.black,
        error: p.danger,
        onError: Colors.white,
        surface: p.surface,
        onSurface: p.textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.textPrimary,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isLight ? Colors.white : p.scaffoldBg.withValues(alpha: 0.96),
        indicatorColor: p.accentSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? p.textPrimary : p.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? p.accent : p.textSecondary,
            size: 22,
          );
        }),
      ),
      dividerColor: p.cardBorder,
      extensions: [p],
    );
  }
}

extension NeoPaletteContext on BuildContext {
  NeoPalette get neo => Theme.of(this).extension<NeoPalette>()!;
}
