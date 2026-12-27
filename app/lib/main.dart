import 'package:material_ui/material_ui.dart';

import 'ui/demo_result_screen.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

void main() {
  runApp(const FinRunApp());
}

class FinRunApp extends StatelessWidget {
  const FinRunApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ФинБег — финансовая грамотность',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: InkColors.bgDark,
        fontFamily: 'Rubik',
        colorScheme: const ColorScheme.light(
          primary: InkColors.red,
          onPrimary: Colors.white,
          secondary: InkColors.gold,
          onSecondary: InkColors.ink,
          surface: InkColors.paper,
          onSurface: InkColors.ink,
          error: InkColors.red2,
        ),
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        dialogTheme: const DialogThemeData(
          backgroundColor: InkColors.paper,
          surfaceTintColor: Colors.transparent,
        ),
        textSelectionTheme: const TextSelectionThemeData(cursorColor: InkColors.red),
      ),
      home: Uri.base.queryParameters['demo'] == 'result' ? const DemoResultScreen() : const HomePage(),
    );
  }
}
