import 'package:material_ui/material_ui.dart';

import 'colors.dart';

export 'colors.dart';

const headingFont = 'Gabarito';
const bodyFont = 'Onest';

ThemeData nomTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? NomColors.light : NomColors.dark;

  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.button,
      onPrimary: c.onButton,
      secondary: Brand.mango,
      onSecondary: Brand.ink,
      surface: c.background,
      onSurface: c.text,
      onSurfaceVariant: c.quiet,
      surfaceContainerHighest: c.well,
      outline: c.line,
      outlineVariant: c.line,
      error: Brand.tongue,
      onError: Brand.ink,
    ),
    scaffoldBackgroundColor: c.background,
    fontFamily: bodyFont,
    // Material shrinks controls on computers. Keep the drawn sizes everywhere.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    textTheme: _textTheme(c),
    filledButtonTheme: FilledButtonThemeData(style: _mainButton(c)),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    extensions: [c],
  );
}

/// Sizes are from docs/DESIGN.md and the prototype. They scale with the system
/// text size, so never put text in a box with a fixed height.
TextTheme _textTheme(NomColors c) {
  TextStyle heading(double size, {double height = 1.1}) => TextStyle(
    fontFamily: headingFont,
    fontWeight: FontWeight.w700,
    fontSize: size,
    height: height,
    letterSpacing: size * -.02,
    color: c.text,
  );
  TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w400,
    double height = 1.45,
    Color? color,
  }) => TextStyle(
    fontFamily: bodyFont,
    fontWeight: weight,
    fontSize: size,
    height: height,
    letterSpacing: 0, // Material adds some to body text otherwise
    color: color ?? c.text,
  );

  return TextTheme(
    // Screen title
    displaySmall: heading(40, height: 1.05),
    // Open link's title, then sheet titles
    headlineMedium: heading(28),
    headlineSmall: heading(26),
    // "Today", "Yesterday"
    titleLarge: heading(20, height: 1.35),
    // Title in a list
    titleMedium: body(
      17,
      weight: FontWeight.w600,
      height: 1.25,
    ).copyWith(letterSpacing: -.17),
    bodyLarge: body(17),
    bodyMedium: body(16),
    // Hosts, notes and other small quiet text
    bodySmall: body(14, height: 1.35, color: c.quiet),
    // Main button, then chips
    labelLarge: body(18, weight: FontWeight.w600, height: 1.35),
    labelMedium: body(15, weight: FontWeight.w500, height: 1.35),
  );
}

ButtonStyle _mainButton(NomColors c) =>
    FilledButton.styleFrom(
      backgroundColor: c.button,
      foregroundColor: c.onButton,
      minimumSize: const Size(44, 60),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        fontFamily: bodyFont,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      elevation: 0,
    ).copyWith(
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const BorderSide(color: Brand.focus, width: 3)
            : null,
      ),
    );
