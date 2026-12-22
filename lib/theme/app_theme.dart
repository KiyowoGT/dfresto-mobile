import 'package:flutter/material.dart';

import '../services/accessibility_service.dart';
import '../services/locale_service.dart';
import 'package:flutter/services.dart';
import '../core/theme/app_theme_extension.dart';

class AppColors {
  static const Color primary = Color(0xFFD62828);
  static const Color primaryDark = Color(0xFFB01E1E);
  static const Color primaryLight = Color(0xFFFFEBEB);

  /// Merah tua untuk TEKS/IKON di atas latar primaryLight (kontras 7,26:1).
  /// Jangan pakai primary di atas latar merah muda: kontrasnya cuma 4,37.
  static const Color primaryText = Color(0xFF991B1B);
  static const Color accent = Color(0xFFFFB703);
  static const Color accentSoft = Color(0xFFFFF6DF);
  static const Color background = Color(0xFFF6F7FB);
  static const Color surface = Colors.white;
  static const Color textDark = Color(0xFF151A2D);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textLight = Color(0xFF94A3B8);
  static const Color border = Color(0xFFE8ECF3);
  static const Color success = Color(0xFF10B981);
  static const Color successSoft = Color(0xFFE7F8F1);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningSoft = Color(0xFFFEF4E2);
  static const Color danger = Color(0xFFEF4444);
  static const Color dangerSoft = Color(0xFFFEECEC);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoSoft = Color(0xFFEBF3FF);
  static const Color charcoal = Color(0xFF1E2235);
}

class AppTheme {
  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        surface: AppColors.surface,
        error: AppColors.danger,
      ),
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: 'Roboto',
    );

    return base.copyWith(
      extensions: <ThemeExtension<dynamic>>[
        const AppThemeTokens(),
      ],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        titleTextStyle: TextStyle(
          color: AppColors.textDark,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textDark,
          side: const BorderSide(color: AppColors.border, width: 1.4),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: const TextStyle(
          color: AppColors.textLight,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        labelStyle: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: AppColors.textMuted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.4),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.primary,
        secondarySelectedColor: AppColors.primary,
        disabledColor: AppColors.border,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        labelStyle: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        // Chip terpilih berlatar merah: label & ikonnya wajib putih.
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
        iconTheme: const IconThemeData(color: AppColors.textMuted, size: 16),
        deleteIconColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : AppColors.textMuted,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.primaryText
                : AppColors.textMuted,
          ),
          iconColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.primaryText
                : AppColors.textMuted,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.primaryLight
                : Colors.white,
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          side: const WidgetStatePropertyAll(
            BorderSide(color: AppColors.border),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.charcoal,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }

  static ThemeData buildDark() {
    const darkBg = Color(0xFF0F131C);
    const darkSurface = Color(0xFF171C28);
    const darkSurfaceSoft = Color(0xFF1E2536);
    const darkBorder = Color(0xFF2B3448);
    const darkText = Color(0xFFF1F5F9);
    const darkTextMuted = Color(0xFF94A3B8);
    const darkTextLight = Color(0xFF64748B);
    const darkPrimaryLight = Color(0xFF3B161B);
    const darkPrimaryText = Color(0xFFFCA5A5);
    const darkAccentSoft = Color(0xFF33250B);
    const darkSuccess = Color(0xFF34D399);
    const darkSuccessSoft = Color(0xFF0E2E24);
    const darkSuccessText = Color(0xFF6EE7B7);
    const darkWarning = Color(0xFFFBBF24);
    const darkWarningSoft = Color(0xFF33250B);
    const darkWarningText = Color(0xFFFCD34D);
    const darkDanger = Color(0xFFF87171);
    const darkDangerSoft = Color(0xFF38161A);
    const darkDangerText = Color(0xFFFCA5A5);
    const darkInfo = Color(0xFF60A5FA);
    const darkInfoSoft = Color(0xFF132542);
    const darkInfoText = Color(0xFF93C5FD);
    const darkCharcoal = Color(0xFF0B0E16);

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        brightness: Brightness.dark,
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        onPrimary: Colors.white,
        secondary: AppColors.accent,
        surface: darkSurface,
        onSurface: darkText,
        error: darkDanger,
      ),
      scaffoldBackgroundColor: darkBg,
      canvasColor: darkSurface,
      fontFamily: 'Roboto',
    );

    return base.copyWith(
      extensions: const <ThemeExtension<dynamic>>[
        AppThemeTokens(
          isDark: true,
          primary: AppColors.primary,
          primaryDark: AppColors.primaryDark,
          primaryLight: darkPrimaryLight,
          primaryText: darkPrimaryText,
          accent: AppColors.accent,
          accentSoft: darkAccentSoft,
          background: darkBg,
          surface: darkSurface,
          surfaceSoft: darkSurfaceSoft,
          textDark: darkText,
          textMuted: darkTextMuted,
          textLight: darkTextLight,
          border: darkBorder,
          success: darkSuccess,
          successSoft: darkSuccessSoft,
          successText: darkSuccessText,
          warning: darkWarning,
          warningSoft: darkWarningSoft,
          warningText: darkWarningText,
          danger: darkDanger,
          dangerSoft: darkDangerSoft,
          dangerText: darkDangerText,
          info: darkInfo,
          infoSoft: darkInfoSoft,
          infoText: darkInfoText,
          charcoal: darkCharcoal,
        ),
      ],
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBg,
        foregroundColor: darkText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          color: darkText,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: darkPrimaryLight,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? darkPrimaryText
                : darkTextMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? darkText
                : darkTextMuted,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: darkBorder, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          color: darkText,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: const TextStyle(
          color: darkTextMuted,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: darkBorder, width: 1),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: darkText,
          side: const BorderSide(color: darkBorder, width: 1.4),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: darkPrimaryText,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurfaceSoft,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: const TextStyle(
          color: darkTextMuted,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        labelStyle: const TextStyle(
          color: darkTextMuted,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: darkTextMuted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: darkBorder, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: darkBorder, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: darkDanger, width: 1.4),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: darkSurfaceSoft,
        selectedColor: AppColors.primary,
        secondarySelectedColor: AppColors.primary,
        disabledColor: darkBorder,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        labelStyle: const TextStyle(
          color: darkTextMuted,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
        iconTheme: const IconThemeData(color: darkTextMuted, size: 16),
        deleteIconColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : darkTextMuted,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? darkPrimaryText
                : darkTextMuted,
          ),
          iconColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? darkPrimaryText
                : darkTextMuted,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? darkPrimaryLight
                : darkSurfaceSoft,
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          side: const WidgetStatePropertyAll(
            BorderSide(color: darkBorder),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: darkSurfaceSoft,
        contentTextStyle: const TextStyle(
          color: darkText,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: darkBorder,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }

  /// Terapkan mode Kontras Tinggi dan Target Sentuh Besar di atas tema terang/gelap.
  static ThemeData applyAccessibility(ThemeData base, AccessibilityState a11y) {
    var result = base;

    if (a11y.highContrast) {
      final isDark = base.brightness == Brightness.dark;
      final bg = isDark ? Colors.black : Colors.white;
      final surface = isDark ? const Color(0xFF0A0A0A) : Colors.white;
      final surfaceSoft = isDark ? const Color(0xFF171717) : const Color(0xFFF1F5F9);
      final fg = isDark ? Colors.white : Colors.black;
      final muted = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
      final borderColor = isDark ? Colors.white : Colors.black;
      final primary = isDark ? const Color(0xFFEF4444) : AppColors.primaryDark;
      final primaryText = isDark ? const Color(0xFFFCA5A5) : const Color(0xFF7F1D1D);
      final accent = isDark ? const Color(0xFFFACC15) : const Color(0xFF78350F);

      final hcTokens = AppThemeTokens(
        isDark: isDark,
        primary: primary,
        primaryDark: AppColors.primaryDark,
        primaryLight: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2),
        primaryText: primaryText,
        accent: accent,
        accentSoft: isDark ? const Color(0xFF422006) : const Color(0xFFFEF3C7),
        background: bg,
        surface: surface,
        surfaceSoft: surfaceSoft,
        textDark: fg,
        textMuted: muted,
        textLight: muted,
        border: borderColor,
        success: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
        successSoft: isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5),
        successText: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF064E3B),
        warning: isDark ? const Color(0xFFFACC15) : const Color(0xFFB45309),
        warningSoft: isDark ? const Color(0xFF422006) : const Color(0xFFFEF3C7),
        warningText: isDark ? const Color(0xFFFDE047) : const Color(0xFF78350F),
        danger: isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
        dangerSoft: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2),
        dangerText: isDark ? const Color(0xFFFECACA) : const Color(0xFF7F1D1D),
        info: isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8),
        infoSoft: isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE),
        infoText: isDark ? const Color(0xFFBFDBFE) : const Color(0xFF1E3A8A),
        charcoal: isDark ? Colors.black : const Color(0xFF0F172A),
      );

      final existingExts = Map<Object, ThemeExtension<dynamic>>.from(result.extensions);
      existingExts[AppThemeTokens] = hcTokens;

      result = result.copyWith(
        scaffoldBackgroundColor: bg,
        canvasColor: surface,
        extensions: existingExts.values,
        colorScheme: result.colorScheme.copyWith(
          primary: primary,
          onPrimary: isDark ? Colors.black : Colors.white,
          surface: surface,
          onSurface: fg,
          outline: borderColor,
        ),
        cardTheme: result.cardTheme.copyWith(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: borderColor, width: 2),
          ),
        ),
        inputDecorationTheme: result.inputDecorationTheme.copyWith(
          fillColor: surface,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: borderColor, width: 2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: primary, width: 2.5),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: (result.outlinedButtonTheme.style ?? OutlinedButton.styleFrom()).copyWith(
            foregroundColor: WidgetStatePropertyAll(fg),
            side: WidgetStatePropertyAll(BorderSide(color: borderColor, width: 2)),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        dividerTheme: DividerThemeData(color: borderColor, thickness: 1.5, space: 1),
      );
    }

    if (a11y.largeTouchTargets) {
      ButtonStyle? bump(ButtonStyle? s) {
        if (s == null) return null;
        final curMin = s.minimumSize?.resolve({});
        final nextW = (curMin != null && curMin.width.isInfinite) ? double.infinity : 48.0;
        return s.copyWith(
          minimumSize: WidgetStatePropertyAll(Size(nextW, 56)),
          tapTargetSize: MaterialTapTargetSize.padded,
        );
      }

      result = result.copyWith(
        materialTapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.comfortable,
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: bump(result.elevatedButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: bump(result.outlinedButtonTheme.style),
        ),
        textButtonTheme: TextButtonThemeData(
          style: bump(result.textButtonTheme.style),
        ),
      );
    }

    return result;
  }
}

class AppFormat {
  static bool get _isEn =>
      LocaleService.locale.value.languageCode == 'en';

  static const _monthsId = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
  ];
  static const _monthsEn = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  static List<String> get _months => _isEn ? _monthsEn : _monthsId;

  static String rupiah(num value) {
    final str = value.round().toString();
    final sep = _isEn ? ',' : '.';
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buffer.write(sep);
      buffer.write(str[i]);
    }
    return 'Rp $buffer';
  }

  static String dateTime(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '${dt.day} ${_months[dt.month - 1]} ${dt.year} • $hh:$mm';
    } catch (_) {
      return iso;
    }
  }

  static String shortDate(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.day} ${_months[dt.month - 1]}';
    } catch (_) {
      return iso;
    }
  }
}
