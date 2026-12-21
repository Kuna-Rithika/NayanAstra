import 'package:flutter/material.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/theme/accessible_theme.dart';
import 'package:navastra_app/presentation/screens/home_screen.dart';

/// Root MaterialApp configured with NavAstra's high-contrast accessible theme.
class NavAstraApp extends StatelessWidget {
  const NavAstraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AccessibleTheme.buildDarkTheme(),
      home: const HomeScreen(),
    );
  }
}
