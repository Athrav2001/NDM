import 'package:flutter/material.dart';

enum NeoThemePreset {
  violetGlass,
  minimalMono,
  daylightLight,
}

class NeoRadii {
  static const double defaultRounded = 24;
  static const double card = 26;
  static const double carouselCard = 28;
  static const double dialog = 28;
  static const double bottomSheetTop = 32;
  static const double iconTile = 16;
  static const double badge = 10;
  static const double control = 14;
  static const double pill = 999;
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
  final Color accentBright;
  final Color onPrimary;
  final Color accentSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color statusDownloading;
  final Color statusAudio;
  final Color statusMerging;
  final Color statusPaused;
  final Color statusCompleted;
  final Color statusError;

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
    required this.accentBright,
    required this.onPrimary,
    required this.accentSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.statusDownloading,
    required this.statusAudio,
    required this.statusMerging,
    required this.statusPaused,
    required this.statusCompleted,
    required this.statusError,
  });

  // Backwards-compatible aliases
  Color get accentSecondary => statusAudio;
  Color get success => statusCompleted;
  Color get warning => statusMerging;
  Color get danger => statusError;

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
    Color? accentBright,
    Color? onPrimary,
    Color? accentSoft,
    Color? textPrimary,
    Color? textSecondary,
    Color? statusDownloading,
    Color? statusAudio,
    Color? statusMerging,
    Color? statusPaused,
    Color? statusCompleted,
    Color? statusError,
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
      accentBright: accentBright ?? this.accentBright,
      onPrimary: onPrimary ?? this.onPrimary,
      accentSoft: accentSoft ?? this.accentSoft,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      statusDownloading: statusDownloading ?? this.statusDownloading,
      statusAudio: statusAudio ?? this.statusAudio,
      statusMerging: statusMerging ?? this.statusMerging,
      statusPaused: statusPaused ?? this.statusPaused,
      statusCompleted: statusCompleted ?? this.statusCompleted,
      statusError: statusError ?? this.statusError,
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
      accentBright: Color.lerp(accentBright, other.accentBright, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      statusDownloading: Color.lerp(statusDownloading, other.statusDownloading, t)!,
      statusAudio: Color.lerp(statusAudio, other.statusAudio, t)!,
      statusMerging: Color.lerp(statusMerging, other.statusMerging, t)!,
      statusPaused: Color.lerp(statusPaused, other.statusPaused, t)!,
      statusCompleted: Color.lerp(statusCompleted, other.statusCompleted, t)!,
      statusError: Color.lerp(statusError, other.statusError, t)!,
    );
  }
}

class NeoThemes {
  // 1) Violet Glass (Dark AMOLED) — DEFAULT
  static const NeoPalette violetGlassPalette = NeoPalette(
    preset: NeoThemePreset.violetGlass,
    displayName: 'Violet Glass',
    subtitle: 'AMOLED black & frosted violet',
    isGlass: true,
    isLight: false,
    scaffoldBg: Color(0xFF000000),
    surface: Color(0xFF111116),
    surfaceAlt: Color(0xFF181822),
    cardBorder: Color(0x388B5CF6),
    borderActive: Color(0xFFA78BFA),
    accent: Color(0xFF8B5CF6),
    accentBright: Color(0xFFA78BFA),
    onPrimary: Color(0xFFFFFFFF),
    accentSoft: Color(0x2B8B5CF6),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF9CA3AF),
    statusDownloading: Color(0xFFA78BFA),
    statusAudio: Color(0xFF38BDF8),
    statusMerging: Color(0xFFF59E0B),
    statusPaused: Color(0xFF9CA3AF),
    statusCompleted: Color(0xFF22C55E),
    statusError: Color(0xFFEF4444),
  );

  // 2) Minimal Mono (Dark AMOLED)
  static const NeoPalette minimalMonoPalette = NeoPalette(
    preset: NeoThemePreset.minimalMono,
    displayName: 'Minimal Mono',
    subtitle: 'AMOLED Swiss monochrome',
    isGlass: false,
    isLight: false,
    scaffoldBg: Color(0xFF000000),
    surface: Color(0xFF121212),
    surfaceAlt: Color(0xFF1A1A1A),
    cardBorder: Color(0x24FFFFFF),
    borderActive: Color(0xFFFFFFFF),
    accent: Color(0xFFFFFFFF),
    accentBright: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF000000),
    accentSoft: Color(0x22FFFFFF),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA1A1AA),
    statusDownloading: Color(0xFFFFFFFF),
    statusAudio: Color(0xFFD4D4D8),
    statusMerging: Color(0xFFA1A1AA),
    statusPaused: Color(0xFF71717A),
    statusCompleted: Color(0xFF22C55E),
    statusError: Color(0xFFEF4444),
  );

  // 3) Daylight Light
  static const NeoPalette daylightLightPalette = NeoPalette(
    preset: NeoThemePreset.daylightLight,
    displayName: 'Daylight Light',
    subtitle: 'Crisp light & deep violet',
    isGlass: false,
    isLight: true,
    scaffoldBg: Color(0xFFF5F6FA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEEF0F6),
    cardBorder: Color(0x1A0F172A),
    borderActive: Color(0xFF6D28D9),
    accent: Color(0xFF6D28D9),
    accentBright: Color(0xFF6D28D9),
    onPrimary: Color(0xFFFFFFFF),
    accentSoft: Color(0x1A6D28D9),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    statusDownloading: Color(0xFF6D28D9),
    statusAudio: Color(0xFF0284C7),
    statusMerging: Color(0xFFD97706),
    statusPaused: Color(0xFF64748B),
    statusCompleted: Color(0xFF16A34A),
    statusError: Color(0xFFDC2626),
  );

  static NeoPalette paletteFor(NeoThemePreset preset) {
    switch (preset) {
      case NeoThemePreset.violetGlass:
        return violetGlassPalette;
      case NeoThemePreset.minimalMono:
        return minimalMonoPalette;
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
        onPrimary: p.onPrimary,
        secondary: p.accentBright,
        onSecondary: p.onPrimary,
        error: p.statusError,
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
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NeoRadii.dialog),
          side: BorderSide(color: p.cardBorder, width: 1),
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
