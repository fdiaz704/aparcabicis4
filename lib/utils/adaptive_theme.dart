import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'constants.dart';
import 'app_platform.dart';

/// Adaptive theme system that provides native theming for both iOS and Android
class AdaptiveTheme {
  
  /// Get the appropriate theme data for the current platform
  static ThemeData getMaterialTheme({bool isDark = false}) {
    final colorScheme = isDark 
        ? ColorScheme.fromSeed(
            seedColor: AppColors.primary,
            brightness: Brightness.dark,
          )
        : ColorScheme.fromSeed(
            seedColor: AppColors.primary,
          );

    return ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,

      // Sin `pageTransitionsTheme` propio: el de Flutter ya da en iOS la
      // transición lateral con deslizar desde el borde para volver, y no se
      // toca la de Android (test/ios_root_test.dart lo vigila).
      // Los widgets Cupertino de las ramas de iOS (botones, interruptores,
      // diálogos) toman de aquí sus colores y tipografía.
      cupertinoOverrideTheme: getCupertinoTheme(
        brightness: isDark ? Brightness.dark : Brightness.light,
      ),
      
      // App Bar Theme
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? colorScheme.surface : AppColors.primary,
        foregroundColor: isDark ? colorScheme.onSurface : Colors.white,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: isDark 
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      
      // Card Theme
      cardTheme: CardThemeData(
        elevation: AppDimensions.cardElevation,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
        ),
        color: isDark ? colorScheme.surfaceContainerHighest : Colors.white,
      ),
      
      // Button Themes
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, AppDimensions.buttonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
          ),
          elevation: 2,
        ),
      ),
      
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, AppDimensions.buttonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
          ),
          side: const BorderSide(color: AppColors.primary),
        ),
      ),
      
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(double.infinity, AppDimensions.buttonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
          ),
        ),
      ),
      
      // Input Decoration Theme
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        filled: true,
        fillColor: isDark ? colorScheme.surfaceContainerHighest : Colors.grey[50],
      ),
      
      // Bottom Navigation Bar Theme
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: isDark ? Colors.grey[400] : Colors.grey[600],
        backgroundColor: isDark ? colorScheme.surface : Colors.white,
        elevation: 8,
        selectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        unselectedLabelStyle: const TextStyle(fontSize: 12),
      ),
      
      // Floating Action Button Theme
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      
      // Switch Theme
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return null;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary.withValues(alpha: 0.5);
          }
          return null;
        }),
      ),
      
      // Checkbox Theme
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return null;
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      
      // Radio Theme
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return null;
        }),
      ),
      
      // Snackbar Theme
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
        ),
        actionTextColor: AppColors.primary,
      ),
      
      // Dialog Theme
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
        ),
        elevation: 8,
      ),
      
      // Divider Theme
      dividerTheme: DividerThemeData(
        color: isDark ? Colors.grey[700] : Colors.grey[300],
        thickness: 1,
        space: 1,
      ),
    );
  }

  /// Tema de los widgets Cupertino, que la raíz Material les pasa con
  /// `cupertinoOverrideTheme`. Los colores se dejan **dinámicos**
  /// (`CupertinoDynamicColor`, sin `.color`/`.darkColor`): se resuelven contra
  /// el [brightness] del tema en el que caen.
  static CupertinoThemeData getCupertinoTheme({Brightness? brightness}) {
    return CupertinoThemeData(
      brightness: brightness,
      primaryColor: AppColors.primary,
      primaryContrastingColor: Colors.white,
      scaffoldBackgroundColor: CupertinoColors.systemBackground,

      textTheme: const CupertinoTextThemeData(
        primaryColor: AppColors.primary,
        textStyle: TextStyle(
          color: CupertinoColors.label,
          fontSize: 16,
        ),
        actionTextStyle: TextStyle(
          color: AppColors.primary,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        tabLabelTextStyle: TextStyle(
          color: CupertinoColors.label,
          fontSize: 12,
        ),
        navTitleTextStyle: TextStyle(
          color: CupertinoColors.label,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        navLargeTitleTextStyle: TextStyle(
          color: CupertinoColors.label,
          fontSize: 34,
          fontWeight: FontWeight.bold,
        ),
      ),

      barBackgroundColor: CupertinoColors.systemBackground,
    );
  }

  /// Get system overlay style for status bar
  static SystemUiOverlayStyle getSystemOverlayStyle({bool isDark = false}) {
    if (AppPlatform.isIOS) {
      return isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    } else {
      return SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: isDark ? Colors.black : Colors.white,
        systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      );
    }
  }

  /// Apply platform-specific system UI overlay
  static void applySystemOverlay({bool isDark = false}) {
    SystemChrome.setSystemUIOverlayStyle(getSystemOverlayStyle(isDark: isDark));
  }

  /// Get adaptive colors that work on both platforms
  static AdaptiveColors getAdaptiveColors(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    if (AppPlatform.isIOS) {
      return AdaptiveColors(
        primary: AppColors.primary,
        background: isDark 
            ? CupertinoColors.systemBackground.darkColor
            : CupertinoColors.systemBackground.color,
        surface: isDark 
            ? CupertinoColors.secondarySystemBackground.darkColor
            : CupertinoColors.secondarySystemBackground.color,
        onPrimary: Colors.white,
        onBackground: isDark 
            ? CupertinoColors.label.darkColor
            : CupertinoColors.label.color,
        onSurface: isDark 
            ? CupertinoColors.label.darkColor
            : CupertinoColors.label.color,
        secondary: isDark 
            ? CupertinoColors.secondaryLabel.darkColor
            : CupertinoColors.secondaryLabel.color,
        tertiary: isDark 
            ? CupertinoColors.tertiaryLabel.darkColor
            : CupertinoColors.tertiaryLabel.color,
        separator: isDark 
            ? CupertinoColors.separator.darkColor
            : CupertinoColors.separator.color,
      );
    } else {
      final colorScheme = Theme.of(context).colorScheme;
      return AdaptiveColors(
        primary: colorScheme.primary,
        background: colorScheme.surface,
        surface: colorScheme.surface,
        onPrimary: colorScheme.onPrimary,
        onBackground: colorScheme.onSurface,
        onSurface: colorScheme.onSurface,
        secondary: colorScheme.secondary,
        tertiary: colorScheme.tertiary,
        separator: isDark ? Colors.grey[700]! : Colors.grey[300]!,
      );
    }
  }
}

/// Adaptive color scheme that works on both platforms
class AdaptiveColors {
  final Color primary;
  final Color background;
  final Color surface;
  final Color onPrimary;
  final Color onBackground;
  final Color onSurface;
  final Color secondary;
  final Color tertiary;
  final Color separator;

  const AdaptiveColors({
    required this.primary,
    required this.background,
    required this.surface,
    required this.onPrimary,
    required this.onBackground,
    required this.onSurface,
    required this.secondary,
    required this.tertiary,
    required this.separator,
  });
}
