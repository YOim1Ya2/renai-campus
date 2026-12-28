import 'package:flutter/material.dart';

import 'palette.dart';
import 'warm_fade_page_transitions.dart';

abstract final class AppTheme {
  static final _pageTransitions = _transitions(false);
  static final _instantTransitions = _transitions(true);

  static PageTransitionsTheme _transitions(bool disabled) =>
      PageTransitionsTheme(
    builders: {
      for (final platform in TargetPlatform.values)
            platform: WarmFadePageTransitionsBuilder(
              disableAnimations: disabled,
            ),
    },
  );

  static ThemeData light([String? palette, bool disableAnimations = false]) =>
      _build(Brightness.light, palette, disableAnimations);
  static ThemeData dark([String? palette, bool disableAnimations = false]) =>
      _build(Brightness.dark, palette, disableAnimations);

  static ColorScheme _scheme(Brightness brightness, AppPalette palette) {
    final dark = brightness == Brightness.dark;
    final tone = palette.colors(brightness);
    final isNeutral =
        palette == AppPalette.warmPaper || palette == AppPalette.mono;
    final outlineVariant = dark
        ? const Color(0x1AFFFFFF)
        : (palette == AppPalette.warmPaper
              ? WarmPaper.border
              : Color.lerp(tone.paper, tone.ink, 0.09)!);
    return ColorScheme.fromSeed(
      seedColor: tone.accent,
      brightness: brightness,
      dynamicSchemeVariant: isNeutral
          ? DynamicSchemeVariant.monochrome
          : DynamicSchemeVariant.tonalSpot,
    ).copyWith(
      primary: tone.accent,
      onPrimary: dark ? tone.paper : const Color(0xFFFFFFFF),
      primaryContainer: tone.header,
      onPrimaryContainer: tone.ink,
      secondary: tone.accent,
      onSecondary: dark ? tone.paper : const Color(0xFFFFFFFF),
      secondaryContainer: tone.header,
      onSecondaryContainer: tone.ink,
      surface: tone.paper,
      onSurface: tone.ink,
      onSurfaceVariant: tone.muted,
      surfaceContainerLowest: tone.card,
      surfaceContainerLow: tone.card,
      surfaceContainer: tone.card,
      surfaceContainerHigh: tone.header,
      surfaceContainerHighest: tone.header,
      surfaceTint: Colors.transparent,
      outline: tone.muted,
      outlineVariant: outlineVariant,
      error: tone.error,
      shadow: Colors.black,
    );
  }

  static ThemeData _build(
    Brightness brightness,
    String? palette,
    bool disableAnimations,
  ) {
    final selected = AppPalette.lookup(palette) ?? AppPalette.standard;
    final warm =
        selected == AppPalette.warmPaper && brightness == Brightness.light;
    final colors = _scheme(brightness, selected);
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final text = base.textTheme.apply(
      bodyColor: colors.onSurface,
      displayColor: colors.onSurface,
    );
    final type = text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(
        fontSize: 29,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: text.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: color, width: width),
        );
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    );
    return base.copyWith(
      pageTransitionsTheme: disableAnimations
          ? _instantTransitions
          : _pageTransitions,
      textTheme: type,
      scaffoldBackgroundColor: colors.surface,
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        color: colors.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: brightness == Brightness.dark
                ? const Color(0x1AFFFFFF)
                : (warm
                      ? WarmPaper.hairline
                      : colors.outlineVariant.withValues(alpha: 0.60)),
            width: brightness == Brightness.dark ? 0.8 : 0.5,
          ),
        ),
        shadowColor: Colors.transparent,
        elevation: 0,
      ),
      navigationBarTheme: warm
          ? NavigationBarThemeData(
              elevation: 0,
              backgroundColor: colors.surface,
              indicatorColor: colors.primaryContainer,
              surfaceTintColor: Colors.transparent,
              iconTheme: WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                color: states.contains(WidgetState.selected)
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
                ),
              ),
            )
          : null,
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      appBarTheme: AppBarTheme(
        titleTextStyle: type.titleLarge,
        surfaceTintColor: Colors.transparent,
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        labelStyle: type.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
        hintStyle: type.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        prefixIconColor: colors.onSurfaceVariant,
        enabledBorder: field(colors.outlineVariant),
        border: field(colors.outlineVariant),
        focusedBorder: field(colors.primary, 1.5),
        errorBorder: field(colors.error),
        focusedErrorBorder: field(colors.error, 1.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: rounded,
          textStyle: type.labelLarge,
          disabledBackgroundColor: colors.surfaceContainerHighest,
          disabledForegroundColor: colors.onSurfaceVariant,
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surfaceContainerLow,
        indicatorColor: colors.primaryContainer,
        selectedIconTheme: IconThemeData(color: colors.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: colors.onSurfaceVariant),
        selectedLabelTextStyle: type.labelLarge?.copyWith(
          color: colors.primary,
        ),
        unselectedLabelTextStyle: type.labelMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        modalBackgroundColor: colors.surfaceContainerLowest,
        backgroundColor: colors.surface,
        constraints: const BoxConstraints(maxWidth: 560),
        showDragHandle: true,
        dragHandleColor: colors.outlineVariant,
        elevation: 0,
        modalElevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerLowest,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.onSurface,
        contentTextStyle: type.bodyMedium?.copyWith(color: colors.surface),
        actionTextColor: colors.surface,
        shape: rounded,
      ),
    );
  }
}
