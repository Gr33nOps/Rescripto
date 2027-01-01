import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// App-wide theming: ink on paper, strictly black & white, light + dark.
///
/// Three rules hold the look together, and new screens should follow them:
///
/// * Text sits directly on the page. Rows are separated by hairlines, not
///   boxed in cards.
/// * Solid ink marks the one main action, or what is currently selected.
/// * Radii stay small: [radius] for controls, [chipRadius] for chips.
///
/// There is no bundled typeface on purpose. People write in many scripts, and
/// the system font is the one that covers all of them on their phone.
abstract final class AppTheme {
  /// Distance from the edge of the screen to the text.
  static const double margin = 20;
  static const double radius = 10;
  static const double chipRadius = 8;

  // Kept, so a settings change doesn't rebuild both themes.
  static final ThemeData _light = _base(_scheme(Brightness.light));
  static final ThemeData _dark = _base(_scheme(Brightness.dark));

  static ThemeData light() => _light;

  static ThemeData dark() => _dark;

  static ColorScheme _scheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    Color pick(int light, int dark) => Color(isDark ? dark : light);

    final paper = pick(0xFFFFFFFF, 0xFF0C0C0C);
    final ink = pick(0xFF000000, 0xFFFFFFFF);
    final onInk = pick(0xFFFFFFFF, 0xFF000000);
    final muted = pick(0xFF5C5C5C, 0xFFA8A8A8);
    final tint = pick(0xFFF2F2F2, 0xFF1C1C1C);
    final tintStrong = pick(0xFFE8E8E8, 0xFF2A2A2A);
    // Control borders keep 3:1 against the page; hairlines only separate.
    final border = pick(0xFF8A8A8A, 0xFF767676);
    final hairline = pick(0xFFE2E2E2, 0xFF2A2A2A);

    return ColorScheme.fromSeed(
      seedColor: const Color(0xFF616161),
      brightness: brightness,
    ).copyWith(
      primary: ink,
      onPrimary: onInk,
      primaryContainer: tintStrong,
      onPrimaryContainer: ink,
      secondary: ink,
      onSecondary: onInk,
      secondaryContainer: tintStrong,
      onSecondaryContainer: ink,
      tertiary: ink,
      onTertiary: onInk,
      tertiaryContainer: tint,
      onTertiaryContainer: ink,
      // No red: an icon and the wording mark an error, in full-strength ink
      // so it is never fainter than the text around it.
      error: ink,
      onError: onInk,
      errorContainer: tintStrong,
      onErrorContainer: ink,
      surface: paper,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceDim: tint,
      surfaceBright: paper,
      surfaceContainerLowest: paper,
      surfaceContainerLow: paper,
      surfaceContainer: paper,
      surfaceContainerHigh: tint,
      surfaceContainerHighest: tintStrong,
      outline: border,
      outlineVariant: hairline,
      inverseSurface: ink,
      onInverseSurface: onInk,
      inversePrimary: onInk,
      shadow: Colors.transparent,
      scrim: Colors.black,
    );
  }

  static ThemeData _base(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final chipShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(chipRadius),
    );

    Color onSelected(Set<WidgetState> states) =>
        states.contains(WidgetState.disabled)
        ? scheme.onSurfaceVariant
        : states.contains(WidgetState.selected)
        ? scheme.onPrimary
        : scheme.onSurface;

    UnderlineInputBorder line(Color color, [double width = 1]) =>
        UnderlineInputBorder(
          borderSide: BorderSide(color: color, width: width),
        );

    final base = ThemeData(colorScheme: scheme);
    final text = base.textTheme.copyWith(
      // Tab titles.
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontSize: 28,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
      // The draft and its rewrite: the largest running text in the app.
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontSize: 20,
        height: 1.45,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
      ),
      titleSmall: base.textTheme.titleSmall?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
      labelLarge: base.textTheme.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(letterSpacing: 0),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        fontSize: 15,
        letterSpacing: 0,
      ),
      bodySmall: base.textTheme.bodySmall?.copyWith(
        fontSize: 13,
        height: 1.4,
        letterSpacing: 0,
      ),
    );

    // No colour: a button picks its own, which changes when it is disabled.
    final plain = TextStyle(
      fontFamily: text.bodyLarge?.fontFamily,
      fontFamilyFallback: text.bodyLarge?.fontFamilyFallback,
      letterSpacing: 0,
    );
    final buttonText = plain.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
    );

    return ThemeData(
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      // Cheaper to draw than the default zoom, which snapshots both pages.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.android: FadeUpwardsPageTransitionsBuilder()},
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: margin,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        // The icon colour is otherwise guessed from the bar's background.
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: scheme.brightness,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: scheme.surface,
          // Otherwise Android puts a strip behind the gesture bar in the
          // phone's theme, which is wrong when the app is set to the other.
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: isDark
              ? Brightness.light
              : Brightness.dark,
        ),
        titleTextStyle: plain.copyWith(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: margin),
        minVerticalPadding: 12,
        horizontalTitleGap: 16,
        iconColor: scheme.onSurface,
        titleTextStyle: text.bodyLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: text.bodySmall?.copyWith(
          fontSize: 14,
          color: scheme.onSurfaceVariant,
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(),
        collapsedShape: Border(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: controlShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          shape: controlShape,
          side: BorderSide(color: scheme.outline),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: controlShape,
          textStyle: buttonText.copyWith(fontSize: 15),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: controlShape,
        extendedTextStyle: buttonText,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: line(scheme.outline),
        enabledBorder: line(scheme.outline),
        disabledBorder: line(scheme.outlineVariant),
        focusedBorder: line(scheme.primary, 2),
        errorBorder: line(scheme.error, 2),
        focusedErrorBorder: line(scheme.error, 2),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        helperStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
      chipTheme: ChipThemeData(
        shape: chipShape,
        showCheckmark: false,
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.outline,
          ),
        ),
        color: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surface,
        ),
        labelStyle: plain.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: WidgetStateColor.resolveWith(onSelected),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(chipShape),
          side: WidgetStatePropertyAll(BorderSide(color: scheme.outline)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.primary
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(onSelected),
          textStyle: WidgetStatePropertyAll(
            plain.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        elevation: 0,
        backgroundColor: scheme.surface,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return plain.copyWith(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: isDark
              ? BorderSide(color: scheme.outlineVariant)
              : BorderSide.none,
        ),
        titleTextStyle: text.titleMedium?.copyWith(
          fontSize: 20,
          color: scheme.onSurface,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        elevation: 0,
        backgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: plain.copyWith(
          fontSize: 15,
          color: scheme.onInverseSurface,
        ),
        shape: controlShape,
      ),
    );
  }
}
