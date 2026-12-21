import 'package:flutter/material.dart';

/// Allowed navigation commands returned by the FastAPI backend.
enum NavigationDirection {
  forward,
  left,
  right,
  stop;

  String get apiValue => name.toUpperCase();

  String get displayLabel => apiValue;

  String get spokenFallback => switch (this) {
        NavigationDirection.forward =>
          'Path appears clear. Move forward carefully.',
        NavigationDirection.left => 'Please turn left.',
        NavigationDirection.right => 'Please turn right.',
        NavigationDirection.stop => 'Stop. Obstacle detected ahead.',
      };

  IconData get icon => switch (this) {
        NavigationDirection.forward => Icons.arrow_upward_rounded,
        NavigationDirection.left => Icons.arrow_back_rounded,
        NavigationDirection.right => Icons.arrow_forward_rounded,
        NavigationDirection.stop => Icons.pan_tool_rounded,
      };

  /// Dark high-contrast card background for each command.
  Color get backgroundColor => switch (this) {
        NavigationDirection.forward => const Color(0xFF0E5A36),
        NavigationDirection.left => const Color(0xFF0C4A6E),
        NavigationDirection.right => const Color(0xFF6B3410),
        NavigationDirection.stop => const Color(0xFF7F1D1D),
      };

  /// Bright high-contrast border / icon accent color.
  Color get accentColor => switch (this) {
        NavigationDirection.forward => const Color(0xFF4ADE80),
        NavigationDirection.left => const Color(0xFF38BDF8),
        NavigationDirection.right => const Color(0xFFFBBF24),
        NavigationDirection.stop => const Color(0xFFFCA5A5),
      };

  /// Parses an API string strictly so unknown values never silently mean FORWARD.
  static NavigationDirection fromApiValue(String raw) {
    final normalized = raw.trim().toUpperCase();
    return switch (normalized) {
      'FORWARD' => NavigationDirection.forward,
      'LEFT' => NavigationDirection.left,
      'RIGHT' => NavigationDirection.right,
      'STOP' => NavigationDirection.stop,
      _ => throw FormatException(
          'Unknown navigation direction received from server: "$raw".',
        ),
    };
  }
}
