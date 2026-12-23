import 'package:flutter/material.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/connection_status_card.dart';
import 'package:navastra_app/presentation/widgets/design_components.dart';
import 'package:navastra_app/presentation/widgets/navastra_logo.dart';
import 'package:provider/provider.dart';

/// Professional Android Material 3 settings organized into 7 logical groups.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlController;
  late final TextEditingController _homeController;
  late final TextEditingController _collegeController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final controller = context.read<NavigationController>();
    _urlController = TextEditingController(text: controller.baseUrl);
    _homeController =
        TextEditingController(text: controller.savedHomePlace ?? '');
    _collegeController =
        TextEditingController(text: controller.savedCollegePlace ?? '');
  }

  @override
  void dispose() {
    _urlController.dispose();
    _homeController.dispose();
    _collegeController.dispose();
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
          padding: const EdgeInsets.symmetric(
            horizontal: NavAstraTokens.space20,
            vertical: NavAstraTokens.space12,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Connection Settings
                const NavAstraSectionHeader(
                  title: 'CONNECTION SETTINGS',
                  subtitle: 'FastAPI backend address and quick presets',
                ),
                ConnectionStatusCard(controller: controller),
                const SizedBox(height: NavAstraTokens.space12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(NavAstraTokens.space16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _urlController,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          enableSuggestions: false,
                          style: const TextStyle(fontSize: 16),
                          decoration: const InputDecoration(
                            labelText: 'Server URL',
                            hintText: 'http://10.0.2.2:8000',
                            prefixIcon: Icon(Icons.dns_rounded),
                          ),
                          validator: (value) =>
                              AppConfig.validateBaseUrl(value ?? ''),
                        ),
                        const SizedBox(height: NavAstraTokens.space12),
                        Wrap(
                          spacing: NavAstraTokens.space8,
                          runSpacing: NavAstraTokens.space8,
                          children: [
                            ActionChip(
                              avatar: const Icon(
                                Icons.phone_android_rounded,
                                size: 16,
                              ),
                              label: const Text('Emulator (10.0.2.2:8000)'),
                              onPressed: () =>
                                  _applyPreset(AppConfig.defaultBaseUrl),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.usb_rounded, size: 16),
                              label: const Text('Localhost (127.0.0.1:8000)'),
                              onPressed: () =>
                                  _applyPreset(AppConfig.localhostBaseUrl),
                            ),
                          ],
                        ),
                        const SizedBox(height: NavAstraTokens.space8),
                        const Text(
                          'Physical phone on Wi-Fi: run "ipconfig" on your PC '
                          'and enter http://<YOUR_IPV4>:8000.',
                          style: TextStyle(
                            color: NavAstraTokens.textMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: NavAstraTokens.space16),
                        AccessibleButton(
                          label:
                              _isSaving ? 'Saving...' : 'Save & Test Connection',
                          icon: Icons.save_rounded,
                          semanticHint:
                              'Saves the server URL and checks if the backend responds',
                          isBusy: _isSaving,
                          onPressed: _saveAndTest,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space24),

                // 2. Voice & Language
                const NavAstraSectionHeader(
                  title: 'VOICE & LANGUAGE',
                  subtitle: 'Spoken guidance language and playback speed',
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(NavAstraTokens.space16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: NavAstraTokens.space8,
                          runSpacing: NavAstraTokens.space8,
                          children: AppLanguage.values.map((lang) {
                            final selected = controller.appLanguage == lang;
                            return ChoiceChip(
                              label: Text(lang.displayLabel),
                              selected: selected,
                              onSelected: (_) => controller.updateLanguage(lang),
                            );
                          }).toList(),
                        ),
                        if (controller.ttsWarning != null) ...[
                          const SizedBox(height: NavAstraTokens.space12),
                          StatusBanner(
                            icon: Icons.record_voice_over_rounded,
                            tone: StatusBannerTone.warning,
                            liveRegion: false,
                            message: controller.ttsWarning!,
                          ),
                        ],
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: NavAstraTokens.space12,
                          ),
                          child: Divider(),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const SettingsIconBadge(
                            icon: Icons.volume_up_rounded,
                            color: NavAstraTokens.brandSecondary,
                          ),
                          title: const Text(
                            'Voice output',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Speak directions aloud (STOP always interrupts)',
                          ),
                          value: controller.ttsEnabled,
                          onChanged: controller.updateTtsEnabled,
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: NavAstraTokens.space12,
                          ),
                          child: Divider(),
                        ),
                        const Text(
                          'Speech Speed',
                          style: TextStyle(
                            color: NavAstraTokens.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: NavAstraTokens.space8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton.filledTonal(
                              style: IconButton.styleFrom(
                                backgroundColor: NavAstraTokens.surfaceElevated,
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
                                    style: const TextStyle(
                                      color: NavAstraTokens.textMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filledTonal(
                              style: IconButton.styleFrom(
                                backgroundColor: NavAstraTokens.surfaceElevated,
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
                        const SizedBox(height: NavAstraTokens.space16),
                        AccessibleButton(
                          label: 'Test Voice',
                          icon: Icons.record_voice_over_rounded,
                          semanticHint:
                              'Plays a sample sentence in ${controller.appLanguage.displayLabel}',
                          variant: AccessibleButtonVariant.tonal,
                          onPressed: () => controller.speakTestPhrase(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space24),

                // 3. Navigation Preferences
                const NavAstraSectionHeader(
                  title: 'NAVIGATION PREFERENCES',
                  subtitle: 'Automatic direction update frequency',
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(NavAstraTokens.space16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: NavAstraTokens.surfaceElevated,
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
                          child: Column(
                            children: [
                              Text(
                                '${controller.pollIntervalSeconds} s',
                                style: Theme.of(context).textTheme.headlineMedium,
                              ),
                              const Text(
                                'Refresh Interval',
                                style: TextStyle(
                                  color: NavAstraTokens.textMuted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: NavAstraTokens.surfaceElevated,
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
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space24),

                // 4. Accessibility
                const NavAstraSectionHeader(
                  title: 'ACCESSIBILITY',
                  subtitle: 'Voice startup and screen reader coordination',
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NavAstraTokens.space16,
                      vertical: NavAstraTokens.space8,
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const SettingsIconBadge(
                            icon: Icons.record_voice_over_rounded,
                            color: NavAstraTokens.brandSecondary,
                          ),
                          title: const Text(
                            'Auto-start voice greeting',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Greet and listen for destination automatically on launch',
                          ),
                          value: controller.voiceAutoStart,
                          onChanged: controller.updateVoiceAutoStart,
                        ),
                        const Divider(height: 16),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const SettingsIconBadge(
                            icon: Icons.accessibility_new_rounded,
                            color: NavAstraTokens.brandPrimary,
                          ),
                          title: const Text(
                            'TalkBack-quiet mode',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Avoid double speech when TalkBack is ON (lets NavAstra TTS speak alone)',
                          ),
                          value: controller.talkBackQuietMode,
                          onChanged: controller.updateTalkBackQuietMode,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space24),

                // 4b. Saved Voice Places
                const NavAstraSectionHeader(
                  title: 'SAVED PLACES',
                  subtitle: 'Used when you say "go home" or "go to college"',
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(NavAstraTokens.space16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _homeController,
                          decoration: const InputDecoration(
                            labelText: 'Home place name / address',
                            hintText: 'e.g., MVP Colony, Visakhapatnam',
                            prefixIcon: Icon(Icons.home_rounded),
                          ),
                          onSubmitted: (val) =>
                              controller.updateSavedPlace('home', val),
                        ),
                        const SizedBox(height: NavAstraTokens.space12),
                        TextField(
                          controller: _collegeController,
                          decoration: const InputDecoration(
                            labelText: 'College place name / address',
                            hintText: 'e.g., GVP College of Engineering',
                            prefixIcon: Icon(Icons.school_rounded),
                          ),
                          onSubmitted: (val) =>
                              controller.updateSavedPlace('college', val),
                        ),
                        const SizedBox(height: NavAstraTokens.space12),
                        AccessibleButton(
                          label: 'Save Places',
                          icon: Icons.bookmark_added_rounded,
                          variant: AccessibleButtonVariant.tonal,
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            await controller.updateSavedPlace(
                              'home',
                              _homeController.text,
                            );
                            await controller.updateSavedPlace(
                              'college',
                              _collegeController.text,
                            );
                            if (mounted) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Saved voice places updated.'),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space24),

                // 5. Camera & Location
                const NavAstraSectionHeader(
                  title: 'CAMERA & LOCATION',
                  subtitle: 'Live sensors and OpenStreetMap routing',
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NavAstraTokens.space16,
                      vertical: NavAstraTokens.space8,
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const SettingsIconBadge(
                            icon: Icons.videocam_rounded,
                            color: NavAstraTokens.success,
                          ),
                          title: const Text(
                            'Camera frame streaming',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Send rear camera JPEG frames to /api/v1/navigate/frame',
                          ),
                          value: controller.cameraEnabled,
                          onChanged: controller.updateCameraEnabled,
                        ),
                        const Divider(height: 16),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const SettingsIconBadge(
                            icon: Icons.location_on_rounded,
                            color: NavAstraTokens.brandPrimary,
                          ),
                          title: const Text(
                            'GPS & walking navigation',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Live coordinates, free OpenStreetMap routes & "Where Am I"',
                          ),
                          value: controller.locationEnabled,
                          onChanged: controller.updateLocationEnabled,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space24),

                // 6. Haptic Feedback
                const NavAstraSectionHeader(
                  title: 'HAPTIC FEEDBACK',
                  subtitle: 'Tactile alerts for noisy streets',
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NavAstraTokens.space16,
                      vertical: NavAstraTokens.space8,
                    ),
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: const SettingsIconBadge(
                        icon: Icons.vibration_rounded,
                        color: NavAstraTokens.warning,
                      ),
                      title: const Text(
                        'Haptic feedback',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'STOP: 3 heavy • LEFT: 2 medium • RIGHT: 1 medium • FORWARD: light tick',
                      ),
                      value: controller.hapticsEnabled,
                      onChanged: controller.updateHapticsEnabled,
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space24),

                // 7. About NavAstra
                const NavAstraSectionHeader(title: 'ABOUT NAVASTRA'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(NavAstraTokens.space16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const NavAstraLogo(size: 48),
                        const SizedBox(width: NavAstraTokens.space16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'NavAstra v1.0.0',
                                style: TextStyle(
                                  color: NavAstraTokens.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Context-Aware Reinforcement Learning for Vision-Based '
                                'Navigation Assistance for Visually Impaired Users.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Walking routes & geocoding powered by OpenStreetMap '
                                '(Nominatim & OSRM).',
                                style: TextStyle(
                                  color: NavAstraTokens.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
