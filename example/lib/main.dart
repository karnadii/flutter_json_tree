import 'package:material_ui/material_ui.dart';

import 'showcase_page.dart';

void main() {
  runApp(const JsonTreeExampleApp());
}

/// Root widget for the interactive `flutter_json_tree` showcase app.
class JsonTreeExampleApp extends StatefulWidget {
  /// Creates the example application.
  const JsonTreeExampleApp({super.key});

  @override
  State<JsonTreeExampleApp> createState() => _JsonTreeExampleAppState();
}

class _JsonTreeExampleAppState extends State<JsonTreeExampleApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF4F46E5);
    return MaterialApp(
      title: 'JsonTree Example',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: JsonTreeShowcasePage(
        themeMode: _themeMode,
        onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
      ),
    );
  }
}
