import 'package:flutter/services.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';

/// Tactile feedback service providing distinct multi-pulse vibration cues so
/// visually impaired users can recognize directions even in noisy streets:
/// - `STOP`: triple urgent heavy pulse
/// - `LEFT`: double medium pulse
/// - `RIGHT`: single firm medium pulse
/// - `FORWARD`: soft single confirmation tick
/// - `alert`: double heavy pulse (errors / connection loss)
class HapticService {
  const HapticService({
    this._delay = _defaultDelay,
    this._trigger = _defaultTrigger,
  });

  final Future<void> Function(Duration) _delay;
  final Future<void> Function(HapticCue) _trigger;

  static Future<void> _defaultDelay(Duration duration) =>
      Future<void>.delayed(duration);

  static Future<void> _defaultTrigger(HapticCue cue) => switch (cue) {
        HapticCue.heavy => HapticFeedback.heavyImpact(),
        HapticCue.medium => HapticFeedback.mediumImpact(),
        HapticCue.light => HapticFeedback.selectionClick(),
      };

  Future<void> playForDirection(NavigationDirection direction) async {
    switch (direction) {
      case NavigationDirection.stop:
        await _trigger(HapticCue.heavy);
        await _delay(const Duration(milliseconds: 90));
        await _trigger(HapticCue.heavy);
        await _delay(const Duration(milliseconds: 90));
        await _trigger(HapticCue.heavy);
      case NavigationDirection.left:
        await _trigger(HapticCue.medium);
        await _delay(const Duration(milliseconds: 110));
        await _trigger(HapticCue.medium);
      case NavigationDirection.right:
        await _trigger(HapticCue.medium);
      case NavigationDirection.forward:
        await _trigger(HapticCue.light);
    }
  }

  Future<void> playAlert() async {
    await _trigger(HapticCue.heavy);
    await _delay(const Duration(milliseconds: 160));
    await _trigger(HapticCue.heavy);
  }
}

enum HapticCue { light, medium, heavy }
