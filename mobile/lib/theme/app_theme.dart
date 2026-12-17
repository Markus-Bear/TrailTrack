import 'package:flutter/material.dart';

/// The app's colours, text styles and shapes.
abstract final class AppTheme {
  static const green = Color(0xFF1F5B33);
  static const paleGreen = Color(0xFFCFE8CB);
  static const onPaleGreen = Color(0xFF123D20);
  static const background = Color(0xFFEDF4E9);
  static const ink = Color(0xFF17211A);
  static const softInk = Color(0xFF3D4A40);
  static const edge = Color(0xFF7C9280);

  static final ThemeData light = _build();

  static ThemeData _build() {
    final colours = ColorScheme.fromSeed(seedColor: green).copyWith(
      primary: green,
      onPrimary: Colors.white,
      primaryContainer: paleGreen,
      onPrimaryContainer: onPaleGreen,
      secondaryContainer: paleGreen,
      onSecondaryContainer: onPaleGreen,
      surface: background,
      onSurface: ink,
      onSurfaceVariant: softInk,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: Colors.white,
      surfaceContainerHigh: Colors.white,
      surfaceContainerHighest: const Color(0xFFDDE2DC),
      outline: edge,
      outlineVariant: const Color(0xFFD5DED3),
      error: const Color(0xFFBA1A1A),
      errorContainer: const Color(0xFFFFCFC9),
      onErrorContainer: const Color(0xFF7D1010),
      inverseSurface: ink,
      onInverseSurface: Colors.white,
    );
    const font = 'Roboto';
    const button = TextStyle(
      fontFamily: font,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    const bold = FontWeight.w700;
    final text = Typography.material2021(colorScheme: colours).black.merge(
      const TextTheme(
        titleLarge: TextStyle(fontSize: 26, height: 1.2, fontWeight: bold),
        titleMedium: TextStyle(fontSize: 18, height: 1.3, fontWeight: bold),
        titleSmall: TextStyle(
          fontSize: 18,
          height: 1.3,
          fontWeight: bold,
          color: green,
        ),
      ),
    );
    OutlineInputBorder field(Color colour, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: colour, width: width),
    );
    return ThemeData(
      colorScheme: colours,
      textTheme: text,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: green,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 20,
          fontWeight: bold,
          color: green,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          textStyle: button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          backgroundColor: Colors.white,
          foregroundColor: green,
          side: const BorderSide(color: green, width: 1.5),
          textStyle: button.copyWith(fontSize: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: green,
          textStyle: button,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          // A segmented button ignores minimumSize, so padding sets its height.
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
          backgroundColor: Colors.white,
          foregroundColor: green,
          selectedBackgroundColor: green,
          selectedForegroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFE9EEE7),
          side: const BorderSide(color: green, width: 1.5),
          textStyle: button,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: green,
        checkmarkColor: Colors.white,
        side: const BorderSide(color: edge, width: 1.5),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          fontFamily: font,
          fontSize: 14,
          fontWeight: bold,
          color: WidgetStateColor.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : ink,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: Colors.white,
        prefixIconColor: green,
        suffixIconColor: green,
        hintStyle: const TextStyle(color: Color(0xFF55645A)),
        helperStyle: const TextStyle(fontSize: 13, color: softInk),
        border: field(edge, 1.5),
        enabledBorder: field(edge, 1.5),
        focusedBorder: field(green, 2.5),
        errorBorder: field(colours.error, 1.5),
        focusedErrorBorder: field(colours.error, 2.5),
      ),
      listTileTheme: const ListTileThemeData(iconColor: green),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: paleGreen,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? green : softInk,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontFamily: font,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: s.contains(WidgetState.selected) ? green : softInk,
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: green,
        foregroundColor: Colors.white,
        shape: StadiumBorder(),
        extendedTextStyle: button,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        dragHandleColor: edge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        titleTextStyle: text.titleMedium?.copyWith(fontSize: 21),
        contentTextStyle: text.bodyLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: const TextStyle(
          fontFamily: font,
          fontSize: 14,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
