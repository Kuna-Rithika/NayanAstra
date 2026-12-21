import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/accessible_theme.dart';

enum AccessibleButtonVariant { primary, secondary, danger }

/// Large, high-contrast, TalkBack-friendly button for visually impaired users.
class AccessibleButton extends StatelessWidget {
  const AccessibleButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.semanticHint,
    this.variant = AccessibleButtonVariant.primary,
    this.isBusy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? semanticHint;
  final AccessibleButtonVariant variant;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = isBusy ? null : onPressed;

    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isBusy)
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        else if (icon != null)
          Icon(icon, size: 26),
        if (isBusy || icon != null) const SizedBox(width: 12),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );

    final Widget button = switch (variant) {
      AccessibleButtonVariant.primary => ElevatedButton(
          onPressed: effectiveOnPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: content,
          ),
        ),
      AccessibleButtonVariant.danger => ElevatedButton(
          onPressed: effectiveOnPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AccessibleTheme.danger,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 64),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: content,
          ),
        ),
      AccessibleButtonVariant.secondary => OutlinedButton(
          onPressed: effectiveOnPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: content,
          ),
        ),
    };

    return Semantics(
      button: true,
      enabled: effectiveOnPressed != null,
      label: label,
      hint: semanticHint,
      excludeSemantics: true,
      child: button,
    );
  }
}
