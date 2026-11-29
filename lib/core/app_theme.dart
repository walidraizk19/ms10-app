import 'package:material_ui/material_ui.dart';

class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF8B5CF6);
  static const Color primaryDeep = Color(0xFF5B3FD9);
  static const Color accent = Color(0xFF22D3EE);
  static const Color success = Color(0xFF34D399);
  static const Color danger = Color(0xFFF87171);
  static const Color warning = Color(0xFFFBBF24);

  static const Color bgDark = Color(0xFF05070D);
  static const Color surfaceDark = Color(0xFF090E17);
  static const Color surfaceDarkAlt = Color(0xFF141C2E);
  static const Color textDark = Color(0xFFF2F4F8);
  static const Color textMutedDark = Color(0xFF9AA6BC);

  static const Color bgLight = Color(0xFFF5F6FB);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceLightAlt = Color(0xFFEEF1F8);
  static const Color textLight = Color(0xFF111726);
  static const Color textMutedLight = Color(0xFF667085);

  static const LinearGradient heroGradient = LinearGradient(
    colors: [primary, accent],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient softGradient = LinearGradient(
    colors: [Color(0x337C5CFF), Color(0x2222D3EE)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppRadius {
  const AppRadius._();
  static const double card = 20;
  static const double field = 16;
  static const double chip = 999;
}

ThemeData buildAppTheme(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  final Color surface = dark ? AppColors.surfaceDark : AppColors.surfaceLight;
  final Color onSurface = dark ? AppColors.textDark : AppColors.textLight;
  final Color muted = dark ? AppColors.textMutedDark : AppColors.textMutedLight;

  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: brightness,
  ).copyWith(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    secondary: AppColors.accent,
    onSecondary: const Color(0xFF04121A),
    surface: surface,
    onSurface: onSurface,
    error: AppColors.danger,
    outline: dark ? const Color(0x1FFFFFFF) : const Color(0x14000000),
  );

  final TextTheme textTheme = TextTheme(
    displaySmall: TextStyle(fontFamily: 'CairoDisplay', fontSize: 31, fontWeight: FontWeight.w800, height: 1.22, letterSpacing: 0.1, color: onSurface),
    headlineMedium: TextStyle(fontFamily: 'CairoDisplay', fontSize: 24, fontWeight: FontWeight.w700, height: 1.28, color: onSurface),
    headlineSmall: TextStyle(fontFamily: 'CairoDisplay', fontSize: 20, fontWeight: FontWeight.w700, height: 1.3, color: onSurface),
    titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: onSurface),
    titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: onSurface),
    titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: onSurface),
    bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, height: 1.5, color: onSurface),
    bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, height: 1.5, color: onSurface),
    bodySmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, height: 1.4, color: muted),
    labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: onSurface),
    labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: muted),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.bgDark : AppColors.bgLight,
    fontFamily: 'PlexArabic',
    textTheme: textTheme,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: onSurface,
      titleTextStyle: textTheme.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: dark ? const Color(0x1FFFFFFF) : const Color(0x0F000000)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? AppColors.surfaceDarkAlt : AppColors.surfaceLightAlt,
      hintStyle: TextStyle(color: muted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: dark ? const Color(0x14FFFFFF) : const Color(0x0F000000)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.field)),
        textStyle: const TextStyle(fontFamily: 'PlexArabic', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        textStyle: const TextStyle(fontFamily: 'PlexArabic', fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? AppColors.surfaceDarkAlt : const Color(0xFF1B2333),
      contentTextStyle: const TextStyle(fontFamily: 'PlexArabic', color: Colors.white, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dividerTheme: DividerThemeData(color: dark ? const Color(0x14FFFFFF) : const Color(0x0F000000), thickness: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark
          ? const Color(0xCC0D1421)
          : const Color(0xE6FFFFFF),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: AppColors.primary.withValues(alpha: 0.28),
      labelTextStyle: WidgetStatePropertyAll<TextStyle>(
        TextStyle(fontFamily: 'PlexArabic', fontSize: 12, fontWeight: FontWeight.w600, color: onSurface),
      ),
      iconTheme: WidgetStatePropertyAll<IconThemeData>(IconThemeData(color: onSurface, size: 23)),
    ),
  );
}
