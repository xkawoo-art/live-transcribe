import 'package:material_ui/material_ui.dart';

import 'ui/home_page.dart';

void main() {
  runApp(const LiveTranscribeApp());
}

class LiveTranscribeApp extends StatelessWidget {
  const LiveTranscribeApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Colors.indigo;
    return MaterialApp(
      title: '即時逐字稿',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true),
      darkTheme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.dark, useMaterial3: true),
      home: const HomePage(),
    );
  }
}
