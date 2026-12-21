import 'package:flutter/material.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/theme/accessible_theme.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/screens/navigation_screen.dart';
import 'package:navastra_app/presentation/screens/settings_screen.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/connection_status_card.dart';
import 'package:provider/provider.dart';

/// Simple, high-contrast home screen with large unmistakable actions.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NavigationController>();

    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          header: true,
          child: const Text(AppConfig.appName),
        ),
        actions: [
          IconButton(
            tooltip: 'Open Server Settings',
            iconSize: 28,
            icon: const Icon(Icons.settings_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'NavAstra Assistant',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppConfig.appSubtitle,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: AccessibleTheme.textSecondary,
                    ),
              ),
              const SizedBox(height: 22),
              ConnectionStatusCard(controller: controller),
              const SizedBox(height: 24),
              AccessibleButton(
                label: 'Start Navigation',
                icon: Icons.navigation_rounded,
                semanticHint:
                    'Opens the live guidance screen and connects to the backend',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NavigationScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              AccessibleButton(
                label: 'Server Settings',
                icon: Icons.tune_rounded,
                semanticHint:
                    'Configure the FastAPI server address, refresh interval, and haptics',
                variant: AccessibleButtonVariant.secondary,
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 28),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: AccessibleTheme.primary,
                            size: 24,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Day 3 Mode (Voice + Haptics Active)',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Speaks FORWARD, LEFT, RIGHT, and STOP directions aloud in '
                        'English or Telugu with urgent STOP interruption and distinct '
                        'vibration patterns. Voice commands, camera frames, and '
                        'OpenStreetMap walking navigation come next (Days 4–6).',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
