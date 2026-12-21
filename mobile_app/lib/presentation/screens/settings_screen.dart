import 'package:flutter/material.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/theme/accessible_theme.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/connection_status_card.dart';
import 'package:provider/provider.dart';

/// Configures backend server URL, voice language/speed, refresh interval, and haptics.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final controller = context.read<NavigationController>();
    _urlController = TextEditingController(text: controller.baseUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _applyPreset(String url) {
    _urlController.text = url;
    _formKey.currentState?.validate();
  }

  Future<void> _saveAndTest() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _isSaving = true);
    final controller = context.read<NavigationController>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      await controller.updateBaseUrl(_urlController.text);
      if (!mounted) {
        return;
      }
      final connected =
          controller.connectionStatus == ConnectionStateStatus.connected;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            connected
                ? 'Saved and connected to ${controller.baseUrl}.'
                : 'Saved URL, but could not reach server.',
          ),
        ),
      );
    } on ArgumentError catch (e) {
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(content: Text(e.message.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  String _speechRateLabel(double rate) {
    if (rate < 0.40) return 'Slow';
    if (rate > 0.62) return 'Fast';
    return 'Normal';
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NavigationController>();

    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          header: true,
          child: const Text('Server Settings'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConnectionStatusCard(controller: controller),
                const SizedBox(height: 24),
                Text(
                  'FastAPI Backend URL',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(fontSize: 17),
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'http://10.0.2.2:8000',
                    prefixIcon: Icon(Icons.dns_rounded),
                  ),
                  validator: (value) => AppConfig.validateBaseUrl(value ?? ''),
                ),
                const SizedBox(height: 12),
                Text(
                  'Quick presets:',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ActionChip(
                      label: const Text('Emulator (10.0.2.2:8000)'),
                      onPressed: () => _applyPreset(AppConfig.defaultBaseUrl),
                    ),
                    ActionChip(
                      label: const Text('Localhost (127.0.0.1:8000)'),
                      onPressed: () => _applyPreset(AppConfig.localhostBaseUrl),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Physical phone on Wi-Fi: run "ipconfig" on your PC and enter '
                  'http://<YOUR_IPV4>:8000.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                AccessibleButton(
                  label: _isSaving ? 'Saving...' : 'Save & Test Connection',
                  icon: Icons.save_rounded,
                  semanticHint:
                      'Saves the server URL and checks if the backend responds',
                  isBusy: _isSaving,
                  onPressed: _saveAndTest,
                ),
                const SizedBox(height: 28),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Voice & Language (TTS)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: AppLanguage.values.map((lang) {
                            final selected = controller.appLanguage == lang;
                            return ChoiceChip(
                              label: Text(
                                lang.displayLabel,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              selected: selected,
                              onSelected: (_) => controller.updateLanguage(lang),
                            );
                          }).toList(),
                        ),
                        if (controller.ttsWarning != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            controller.ttsWarning!,
                            style: const TextStyle(
                              color: AccessibleTheme.warning,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        const Divider(
                          height: 26,
                          color: AccessibleTheme.surfaceBorder,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Voice output',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Speak directions aloud automatically (STOP always interrupts)',
                          ),
                          value: controller.ttsEnabled,
                          onChanged: controller.updateTtsEnabled,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Speech Speed',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton.filledTonal(
                              iconSize: 28,
                              style: IconButton.styleFrom(
                                minimumSize: const Size(52, 52),
                              ),
                              tooltip: 'Slower speech',
                              onPressed: controller.speechRate >
                                      AppConfig.minSpeechRate
                                  ? () => controller.updateSpeechRate(
                                        controller.speechRate -
                                            AppConfig.speechRateStep,
                                      )
                                  : null,
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            Semantics(
                              liveRegion: true,
                              label:
                                  'Speech speed ${_speechRateLabel(controller.speechRate)}, ${controller.speechRate.toStringAsFixed(2)}',
                              child: Column(
                                children: [
                                  Text(
                                    _speechRateLabel(controller.speechRate),
                                    style:
                                        Theme.of(context).textTheme.titleLarge,
                                  ),
                                  Text(
                                    controller.speechRate.toStringAsFixed(2),
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filledTonal(
                              iconSize: 28,
                              style: IconButton.styleFrom(
                                minimumSize: const Size(52, 52),
                              ),
                              tooltip: 'Faster speech',
                              onPressed: controller.speechRate <
                                      AppConfig.maxSpeechRate
                                  ? () => controller.updateSpeechRate(
                                        controller.speechRate +
                                            AppConfig.speechRateStep,
                                      )
                                  : null,
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        AccessibleButton(
                          label: 'Test Voice',
                          icon: Icons.record_voice_over_rounded,
                          semanticHint:
                              'Plays a sample sentence in ${controller.appLanguage.displayLabel}',
                          variant: AccessibleButtonVariant.secondary,
                          onPressed: () => controller.speakTestPhrase(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Guidance Refresh Interval',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton.filledTonal(
                              iconSize: 28,
                              style: IconButton.styleFrom(
                                minimumSize: const Size(52, 52),
                              ),
                              tooltip: 'Decrease interval',
                              onPressed: controller.pollIntervalSeconds >
                                      AppConfig.minPollIntervalSeconds
                                  ? () => controller.updatePollIntervalSeconds(
                                        controller.pollIntervalSeconds - 1,
                                      )
                                  : null,
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            Semantics(
                              liveRegion: true,
                              label:
                                  'Every ${controller.pollIntervalSeconds} seconds',
                              child: Text(
                                '${controller.pollIntervalSeconds} s',
                                style:
                                    Theme.of(context).textTheme.headlineMedium,
                              ),
                            ),
                            IconButton.filledTonal(
                              iconSize: 28,
                              style: IconButton.styleFrom(
                                minimumSize: const Size(52, 52),
                              ),
                              tooltip: 'Increase interval',
                              onPressed: controller.pollIntervalSeconds <
                                      AppConfig.maxPollIntervalSeconds
                                  ? () => controller.updatePollIntervalSeconds(
                                        controller.pollIntervalSeconds + 1,
                                      )
                                  : null,
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                        const Divider(
                          height: 28,
                          color: AccessibleTheme.surfaceBorder,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Haptic feedback',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Distinct pulses (triple buzz for STOP)',
                          ),
                          value: controller.hapticsEnabled,
                          onChanged: controller.updateHapticsEnabled,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
