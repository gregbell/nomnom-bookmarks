import 'package:material_ui/material_ui.dart';

import 'theme/theme.dart';

/// Stands in for the app until milestone 3, so the fonts, colors and icon can
/// be checked on every platform. Delete it when the real screens exist.
class ThemePage extends StatelessWidget {
  const ThemePage({super.key, required this.mode, required this.onMode});

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onMode;

  static const _tags = [
    'architecture',
    'book',
    'compilers',
    'essay',
    'format',
    'lisp',
    'sync',
  ];

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Image.asset(
                        'assets/icon/icon-rounded-1024.png',
                        width: 56,
                        height: 56,
                        filterQuality: FilterQuality.medium,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text('NomNom', style: text.headlineMedium),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Semantics(
                    header: true,
                    child: Text(
                      'Save the good links',
                      style: text.displaySmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Fonts and colors for milestone 1. The real screens come '
                    'later.',
                    style: text.bodyLarge!.copyWith(color: c.quiet),
                  ),
                  const SizedBox(height: 24),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                      ),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                    ],
                    selected: {mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (picked) => onMode(picked.single),
                  ),
                  _Section('Type', [
                    Text('Gabarito 700, 26', style: text.headlineSmall),
                    Text('Onest 600, list title', style: text.titleMedium),
                    Text('Onest 400, body text', style: text.bodyLarge),
                    Text('Onest 400, small and quiet', style: text.bodySmall),
                    Text(
                      'nand2tetris.org',
                      style: text.bodyMedium!.copyWith(
                        color: c.link,
                        decoration: TextDecoration.underline,
                        decorationColor: c.link,
                      ),
                    ),
                  ]),
                  _Section('Weights', [
                    for (final font in const [headingFont, bodyFont])
                      Text.rich(
                        TextSpan(
                          style: TextStyle(fontFamily: font, fontSize: 24),
                          children: [
                            for (final w in const [400, 500, 600, 700, 800])
                              TextSpan(
                                text: 'Nom$w ',
                                style: TextStyle(fontWeight: FontWeight(w)),
                              ),
                          ],
                        ),
                      ),
                  ]),
                  _Section('Tag colors', [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in _tags)
                          _Pill(tag, color: tagColor(tag), ink: Brand.ink),
                      ],
                    ),
                  ]),
                  _Section('Colors', [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _Pill('Well', color: c.well, ink: c.text),
                        _Pill('Line', color: c.line, ink: c.text),
                        _Pill('Sheet', color: c.sheet, ink: c.text),
                        _Pill('Mango', color: Brand.mango, ink: Brand.ink),
                        _Pill('Tongue', color: Brand.tongue, ink: Brand.ink),
                      ],
                    ),
                  ]),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {},
                      child: const Text('Main button'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.name, this.children);

  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Semantics(
          header: true,
          child: Text(name, style: Theme.of(context).textTheme.titleLarge),
        ),
        ...children,
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, {required this.color, required this.ink});

  final String label;
  final Color color;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 9),
    decoration: ShapeDecoration(
      color: color,
      shape: StadiumBorder(side: BorderSide(color: NomColors.of(context).line)),
    ),
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium!.copyWith(color: ink),
      ),
    ),
  );
}
