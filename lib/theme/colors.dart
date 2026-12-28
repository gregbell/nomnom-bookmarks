import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ThemeExtension, Theme;

/// Brand colors. The same in light and dark.
abstract final class Brand {
  static const ink = Color(0xFF24122E);
  static const mango = Color(0xFFFFB627);
  static const tongue = Color(0xFFFF6F7D);
  static const focus = Color(0xFF8F86FF);
}

/// In order. The order is part of the design: it decides every tag's color.
const tagPalette = [
  Color(0xFFFFBE3D),
  Color(0xFF8FCBFF),
  Color(0xFFB9A5FF),
  Color(0xFFFF9088),
  Color(0xFF7EDDB8),
  Color(0xFFFFB3DC),
  Color(0xFFC3E261),
];

/// A tag's color comes from its name, so it is the same on every device and
/// there is nothing to store. Text on it is always [Brand.ink].
Color tagColor(String tag) =>
    tagPalette[tag.codeUnits.fold(0, (sum, unit) => sum + unit) %
        tagPalette.length];

/// The colors that change between light and dark. See docs/DESIGN.md.
@immutable
class NomColors extends ThemeExtension<NomColors> {
  const NomColors({
    required this.background,
    required this.well,
    required this.text,
    required this.quiet,
    required this.line,
    required this.sheet,
    required this.link,
    required this.button,
    required this.onButton,
    required this.tabBar,
  });

  static const light = NomColors(
    background: Color(0xFFFFFFFF),
    well: Color(0xFFF4F2F8),
    text: Brand.ink,
    quiet: Color(0xFF6A5D75),
    line: Color(0xFFE9E5EF),
    sheet: Color(0xFFFFFFFF),
    link: Color(0xFF3D3BDB),
    button: Brand.ink,
    onButton: Color(0xFFFFFFFF),
    tabBar: Color.from(alpha: .86, red: 1, green: 1, blue: 1),
  );

  static const dark = NomColors(
    background: Color(0xFF17101C),
    well: Color(0xFF2A2032),
    text: Color(0xFFF8F3FB),
    quiet: Color(0xFFB9ADC3),
    line: Color(0xFF35293D),
    sheet: Color(0xFF211827),
    link: Color(0xFFA9B4FF),
    button: Brand.mango,
    onButton: Brand.ink,
    tabBar: Color.from(
      alpha: .88,
      red: 0x34 / 255,
      green: 0x29 / 255,
      blue: 0x3C / 255,
    ),
  );

  final Color background;

  /// Chips and fields.
  final Color well;
  final Color text;
  final Color quiet;
  final Color line;
  final Color sheet;

  /// Links inside text.
  final Color link;

  /// The main button, not the mango save button.
  final Color button;
  final Color onButton;

  /// See-through: put a blur behind it.
  final Color tabBar;

  static NomColors of(BuildContext context) =>
      Theme.of(context).extension<NomColors>()!;

  @override
  NomColors copyWith() => this;

  @override
  NomColors lerp(NomColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return NomColors(
      background: mix(background, other.background),
      well: mix(well, other.well),
      text: mix(text, other.text),
      quiet: mix(quiet, other.quiet),
      line: mix(line, other.line),
      sheet: mix(sheet, other.sheet),
      link: mix(link, other.link),
      button: mix(button, other.button),
      onButton: mix(onButton, other.onButton),
      tabBar: mix(tabBar, other.tabBar),
    );
  }
}
