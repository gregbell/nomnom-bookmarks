import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom/theme/theme.dart';

Future<void> loadFonts() async {
  for (final family in [headingFont, bodyFont]) {
    final bytes = File('assets/fonts/$family.ttf').readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

double widthOf(String family, FontWeight weight) {
  final painter = TextPainter(
    text: TextSpan(
      text: 'Save the good links',
      style: TextStyle(fontFamily: family, fontWeight: weight, fontSize: 40),
    ),
    textDirection: ui.TextDirection.ltr,
  )..layout();
  return painter.width;
}

double contrast(Color a, Color b) {
  final l = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (l[1] + .05) / (l[0] + .05);
}

void main() {
  setUpAll(loadFonts);

  test('a tag color is the sum of its UTF-16 code units, mod 7', () {
    expect(tagColor('a'), tagPalette[97 % 7]);
    expect(tagColor('essay'), const Color(0xFFFF9088));
    // Outside the basic plane, so two code units rather than one.
    expect(tagColor('🍪'), tagPalette[(0xD83C + 0xDF6A) % 7]);
  });

  test('both variable fonts change shape with FontWeight', () {
    for (final family in [headingFont, bodyFont]) {
      expect(
        widthOf(family, FontWeight.w400),
        isNot(widthOf(family, FontWeight.w700)),
        reason: family,
      );
    }
    expect(
      widthOf(headingFont, FontWeight.w700),
      isNot(widthOf(bodyFont, FontWeight.w700)),
    );
  });

  test('text is readable on everything it sits on', () {
    for (final c in [NomColors.light, NomColors.dark]) {
      for (final surface in [c.background, c.well, c.sheet]) {
        for (final ink in [c.text, c.quiet, c.link]) {
          expect(contrast(ink, surface), greaterThanOrEqualTo(4.5));
        }
      }
      expect(contrast(c.onButton, c.button), greaterThanOrEqualTo(4.5));
    }
    for (final color in [...tagPalette, Brand.mango]) {
      expect(contrast(Brand.ink, color), greaterThanOrEqualTo(4.5));
    }
  });

  for (final platform in TargetPlatform.values) {
    test('keeps the drawn sizes on ', () {
      final theme = nomTheme(Brightness.light).copyWith(platform: platform);
      for (final style in theme.textTheme.bodyStyles) {
        expect(style.letterSpacing, 0);
      }
    });
  }
}

extension on TextTheme {
  Iterable<TextStyle> get bodyStyles => [
    bodyLarge!,
    bodyMedium!,
    bodySmall!,
    labelLarge!,
    labelMedium!,
  ];
}
