import 'package:material_ui/material_ui.dart';

const catalogSurface = Color(0xfffffbf7);
const catalogPrimary = Color(0xff671c32);
const catalogTint = Color(0xfff2d7d6);
const catalogBorder = Color(0xffd9cabe);
const catalogText = Color(0xff2c1d1c);
const catalogMuted = Color(0xff6d5d56);
const catalogNeutral = Color(0xffefe1d6);
const catalogPaper = Color(0xfffaf5ef);

const adminInk = Color(0xff161212);
const adminBorder = Color(0xffb9aba0);
const adminStockBackground = Color(0xfff4ebe1);
const adminEditorPaper = Color(0xfffaf5f1);
const adminEditorSurface = Color(0xfffdf9f8);
const adminEditorLine = Color(0xffd2c3c0);
const adminEditorTint = Color(0xfff6e8ea);
const adminEditorBurgundy = Color(0xff741b3b);
const adminEditorMuted = Color(0xff806f70);
const adminInactiveSwitchTrack = Color(0xffd4ccc5);
const adminProductNote = Color(0xff766b64);

const orderStatusAccent = Color(0xff23643d);
const orderStatusBackground = Color(0xffd4ead8);

ButtonStyle adminButtonStyle({Size minimumSize = const Size(0, 48)}) =>
    FilledButton.styleFrom(
      backgroundColor: catalogPrimary,
      foregroundColor: Colors.white,
      minimumSize: minimumSize,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontSize: ShopFontSize.body,
        fontWeight: FontWeight.w700,
      ),
    );

abstract final class ShopFontSize {
  static const pageTitle = 28.0;
  static const sectionTitle = 20.0;
  static const body = 16.0;
  static const caption = 13.0;
}

const shopTextTheme = TextTheme(
  displayLarge: TextStyle(fontSize: ShopFontSize.pageTitle),
  displayMedium: TextStyle(fontSize: ShopFontSize.pageTitle),
  displaySmall: TextStyle(fontSize: ShopFontSize.pageTitle),
  headlineLarge: TextStyle(fontSize: ShopFontSize.pageTitle),
  headlineMedium: TextStyle(fontSize: ShopFontSize.pageTitle),
  headlineSmall: TextStyle(fontSize: ShopFontSize.pageTitle),
  titleLarge: TextStyle(fontSize: ShopFontSize.sectionTitle),
  titleMedium: TextStyle(fontSize: ShopFontSize.body),
  titleSmall: TextStyle(fontSize: ShopFontSize.body),
  bodyLarge: TextStyle(fontSize: ShopFontSize.body),
  bodyMedium: TextStyle(fontSize: ShopFontSize.body),
  bodySmall: TextStyle(fontSize: ShopFontSize.caption),
  labelLarge: TextStyle(fontSize: ShopFontSize.body),
  labelMedium: TextStyle(fontSize: ShopFontSize.caption),
  labelSmall: TextStyle(fontSize: ShopFontSize.caption),
);

RoundedRectangleBorder catalogShape(double radius) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(radius),
  side: const BorderSide(color: catalogBorder),
);

const catalogPriceStyle = TextStyle(
  color: catalogPrimary,
  fontWeight: FontWeight.bold,
  fontSize: ShopFontSize.body,
);

ThemeData buildShopTheme(Locale locale) => ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: catalogPrimary).copyWith(
    primary: catalogPrimary,
    onPrimary: catalogSurface,
    primaryContainer: catalogTint,
    onPrimaryContainer: catalogPrimary,
    secondaryContainer: catalogTint,
    onSecondaryContainer: catalogPrimary,
    surface: catalogSurface,
    surfaceContainerLow: catalogSurface,
    surfaceContainer: catalogSurface,
    surfaceContainerHighest: catalogNeutral,
    onSurface: catalogText,
    onSurfaceVariant: catalogMuted,
    outline: catalogMuted,
    outlineVariant: catalogBorder,
  ),
  fontFamily: locale.languageCode == 'ar' ? 'Cairo' : 'Inter',
  fontFamilyFallback: const ['Cairo', 'Inter'],
  textTheme: shopTextTheme,
  scaffoldBackgroundColor: catalogPaper,
  iconTheme: const IconThemeData(color: catalogPrimary),
  iconButtonTheme: IconButtonThemeData(
    style: IconButton.styleFrom(foregroundColor: catalogPrimary),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: catalogPaper,
    surfaceTintColor: Colors.transparent,
    foregroundColor: catalogText,
    iconTheme: IconThemeData(color: catalogPrimary),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      side: const BorderSide(color: catalogBorder),
    ),
  ),
  textSelectionTheme: const TextSelectionThemeData(
    cursorColor: catalogPrimary,
    selectionColor: catalogTint,
    selectionHandleColor: catalogPrimary,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    modalBackgroundColor: catalogSurface,
    dragHandleColor: catalogMuted,
  ),
  dialogTheme: const DialogThemeData(
    backgroundColor: catalogSurface,
    surfaceTintColor: Colors.transparent,
    titleTextStyle: TextStyle(
      color: catalogText,
      fontSize: ShopFontSize.sectionTitle,
      fontWeight: FontWeight.bold,
    ),
    contentTextStyle: TextStyle(
      color: catalogText,
      fontSize: ShopFontSize.body,
    ),
  ),
  snackBarTheme: const SnackBarThemeData(
    backgroundColor: catalogPrimary,
    contentTextStyle: TextStyle(
      color: catalogSurface,
      fontSize: ShopFontSize.body,
    ),
    actionTextColor: catalogTint,
    closeIconColor: catalogSurface,
  ),
  inputDecorationTheme: InputDecorationTheme(
    hintStyle: const TextStyle(color: catalogMuted),
    filled: true,
    fillColor: catalogSurface,
    prefixIconColor: catalogPrimary,
    suffixIconColor: catalogPrimary,
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: const BorderSide(color: catalogBorder),
    ),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 50),
      textStyle: const TextStyle(
        fontSize: ShopFontSize.body,
        fontWeight: FontWeight.bold,
      ),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      textStyle: const TextStyle(
        fontSize: ShopFontSize.body,
        fontWeight: FontWeight.bold,
      ),
    ),
  ),
);
