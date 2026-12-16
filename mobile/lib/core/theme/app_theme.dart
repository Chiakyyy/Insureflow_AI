import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_radii.dart';
import 'app_spacing.dart';

// Builds the application material theme with typed design extensions.
class AppTheme {
  static ThemeData light() {
    const colors = AppColors.light;
    const radii = AppRadii.standard;

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: colors.canvas,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.primaryAccent,
        primary: colors.primary,
        secondary: colors.tealAccent,
        surface: colors.surface,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.md),
          side: BorderSide(color: colors.border),
        ),
      ),
      extensions: const [
        AppColors.light,
        AppSpacing.standard,
        AppRadii.standard,
      ],
    );
  }
}

// Exposes typed design token extensions directly on build context.
extension AppThemeContext on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
  AppSpacing get appSpacing =>
      Theme.of(this).extension<AppSpacing>() ?? AppSpacing.standard;
  AppRadii get appRadii =>
      Theme.of(this).extension<AppRadii>() ?? AppRadii.standard;
}
