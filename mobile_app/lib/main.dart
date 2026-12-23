import 'package:flutter/material.dart';
import 'package:navastra_app/app.dart';
import 'package:navastra_app/data/repositories/navigation_repository_impl.dart';
import 'package:navastra_app/data/services/api_client.dart';
import 'package:navastra_app/data/services/settings_service.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:provider/provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    MultiProvider(
      providers: [
        Provider<SettingsService>(
          create: (_) => SettingsService(),
        ),
        Provider<ApiClient>(
          create: (_) => ApiClient(),
          dispose: (_, client) => client.dispose(),
        ),
        ChangeNotifierProvider<NavigationController>(
          create: (context) {
            final apiClient = context.read<ApiClient>();
            final settingsService = context.read<SettingsService>();
            late final NavigationController controller;
            final repository = NavigationRepositoryImpl(
              apiClient: apiClient,
              baseUrlProvider: () => controller.baseUrl,
            );
            controller = NavigationController(
              repository: repository,
              settingsService: settingsService,
            );
            controller.initialize().then((_) {
              if (controller.voiceAutoStart) {
                controller.startVoiceAssistantFlow();
              }
            });
            return controller;
          },
        ),
      ],
      child: const NavAstraApp(),
    ),
  );
}
