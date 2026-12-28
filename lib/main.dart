import 'package:material_ui/material_ui.dart';

import 'theme/theme.dart';
import 'theme_page.dart';

void main() => runApp(const NomNomApp());

class NomNomApp extends StatefulWidget {
  const NomNomApp({super.key});

  @override
  State<NomNomApp> createState() => _NomNomAppState();
}

class _NomNomAppState extends State<NomNomApp> {
  ThemeMode _mode = ThemeMode.system;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NomNom Bookmarks',
    debugShowCheckedModeBanner: false,
    theme: nomTheme(Brightness.light),
    darkTheme: nomTheme(Brightness.dark),
    themeMode: _mode,
    home: ThemePage(
      mode: _mode,
      onMode: (mode) => setState(() => _mode = mode),
    ),
  );
}
