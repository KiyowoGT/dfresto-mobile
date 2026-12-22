import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// ThemeExtension untuk automatic design tokens.
/// Akses via: Theme.of(context).extension<AppThemeTokens>() atau context.appTokens
@immutable
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  final bool isDark;
  final Color primary;
  final Color primaryDark;
  final Color primaryLight;
  final Color primaryText;
  final Color accent;
  final Color accentSoft;
  final Color background;
  final Color surface;
  final Color surfaceSoft;
  final Color textDark;
  final Color textMuted;
  final Color textLight;
  final Color border;
  final Color success;
  final Color successSoft;
  final Color successText;
  final Color warning;
  final Color warningSoft;
  final Color warningText;
  final Color danger;
  final Color dangerSoft;
  final Color dangerText;
  final Color info;
  final Color infoSoft;
  final Color infoText;
  final Color charcoal;

  const AppThemeTokens({
    this.isDark = false,
    this.primary = AppColors.primary,
    this.primaryDark = AppColors.primaryDark,
    this.primaryLight = AppColors.primaryLight,
    this.primaryText = AppColors.primaryText,
    this.accent = AppColors.accent,
    this.accentSoft = AppColors.accentSoft,
    this.background = AppColors.background,
    this.surface = AppColors.surface,
    this.surfaceSoft = const Color(0xFFF8FAFC),
    this.textDark = AppColors.textDark,
    this.textMuted = AppColors.textMuted,
    this.textLight = AppColors.textLight,
    this.border = AppColors.border,
    this.success = AppColors.success,
    this.successSoft = AppColors.successSoft,
    this.successText = const Color(0xFF047857),
    this.warning = AppColors.warning,
    this.warningSoft = AppColors.warningSoft,
    this.warningText = const Color(0xFFB45309),
    this.danger = AppColors.danger,
    this.dangerSoft = AppColors.dangerSoft,
    this.dangerText = const Color(0xFF991B1B),
    this.info = AppColors.info,
    this.infoSoft = AppColors.infoSoft,
    this.infoText = const Color(0xFF1D4ED8),
    this.charcoal = AppColors.charcoal,
  });

  Color adaptive(Color lightColor, Color darkColor) =>
      isDark ? darkColor : lightColor;

  @override
  AppThemeTokens copyWith({
    bool? isDark,
    Color? primary,
    Color? primaryDark,
    Color? primaryLight,
    Color? primaryText,
    Color? accent,
    Color? accentSoft,
    Color? background,
    Color? surface,
    Color? surfaceSoft,
    Color? textDark,
    Color? textMuted,
    Color? textLight,
    Color? border,
    Color? success,
    Color? successSoft,
    Color? successText,
    Color? warning,
    Color? warningSoft,
    Color? warningText,
    Color? danger,
    Color? dangerSoft,
    Color? dangerText,
    Color? info,
    Color? infoSoft,
    Color? infoText,
    Color? charcoal,
  }) {
    return AppThemeTokens(
      isDark: isDark ?? this.isDark,
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      primaryLight: primaryLight ?? this.primaryLight,
      primaryText: primaryText ?? this.primaryText,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceSoft: surfaceSoft ?? this.surfaceSoft,
      textDark: textDark ?? this.textDark,
      textMuted: textMuted ?? this.textMuted,
      textLight: textLight ?? this.textLight,
      border: border ?? this.border,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      successText: successText ?? this.successText,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      warningText: warningText ?? this.warningText,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      dangerText: dangerText ?? this.dangerText,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      infoText: infoText ?? this.infoText,
      charcoal: charcoal ?? this.charcoal,
    );
  }

  @override
  AppThemeTokens lerp(ThemeExtension<AppThemeTokens>? other, double t) {
    if (other is! AppThemeTokens) return this;
    return AppThemeTokens(
      isDark: t < 0.5 ? isDark : other.isDark,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t) ?? primaryDark,
      primaryLight: Color.lerp(primaryLight, other.primaryLight, t) ?? primaryLight,
      primaryText: Color.lerp(primaryText, other.primaryText, t) ?? primaryText,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
      background: Color.lerp(background, other.background, t) ?? background,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceSoft: Color.lerp(surfaceSoft, other.surfaceSoft, t) ?? surfaceSoft,
      textDark: Color.lerp(textDark, other.textDark, t) ?? textDark,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      textLight: Color.lerp(textLight, other.textLight, t) ?? textLight,
      border: Color.lerp(border, other.border, t) ?? border,
      success: Color.lerp(success, other.success, t) ?? success,
      successSoft: Color.lerp(successSoft, other.successSoft, t) ?? successSoft,
      successText: Color.lerp(successText, other.successText, t) ?? successText,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t) ?? warningSoft,
      warningText: Color.lerp(warningText, other.warningText, t) ?? warningText,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t) ?? dangerSoft,
      dangerText: Color.lerp(dangerText, other.dangerText, t) ?? dangerText,
      info: Color.lerp(info, other.info, t) ?? info,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t) ?? infoSoft,
      infoText: Color.lerp(infoText, other.infoText, t) ?? infoText,
      charcoal: Color.lerp(charcoal, other.charcoal, t) ?? charcoal,
    );
  }
}

extension AppThemeContextExtension on BuildContext {
  AppThemeTokens get appTokens =>
      Theme.of(this).extension<AppThemeTokens>() ?? const AppThemeTokens();
}
