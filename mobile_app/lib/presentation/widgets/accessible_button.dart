import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';

enum AccessibleButtonVariant { primary, tonal, secondary, danger }

/// High-contrast, large-target, TalkBack-friendly Material 3 button.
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
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: variant == AccessibleButtonVariant.primary
                  ? NavAstraTokens.onBrand
                  : NavAstraTokens.brandPrimary,
            ),
          )
        else if (icon != null)
          Icon(icon, size: 22),
        if (isBusy || icon != null) const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
          ),
        ),
      ],
    );

    final Widget button = switch (variant) {
      AccessibleButtonVariant.primary => ElevatedButton(
          onPressed: effectiveOnPressed,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(
              double.infinity,
              NavAstraTokens.buttonPrimaryHeight,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
            ),
          ),
          child: content,
        ),
      AccessibleButtonVariant.tonal => ElevatedButton(
          onPressed: effectiveOnPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: NavAstraTokens.brandPrimarySoft,
            foregroundColor: NavAstraTokens.textPrimary,
            minimumSize: const Size(
              double.infinity,
              NavAstraTokens.buttonSecondaryHeight,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
              side: BorderSide(
                color: NavAstraTokens.brandPrimary.withValues(alpha: 0.45),
                width: 1,
              ),
            ),
          ),
          child: content,
        ),
      AccessibleButtonVariant.danger => ElevatedButton(
          onPressed: effectiveOnPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: NavAstraTokens.critical,
            foregroundColor: Colors.white,
            minimumSize: const Size(
              double.infinity,
              NavAstraTokens.buttonPrimaryHeight,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
            ),
          ),
          child: content,
        ),
      AccessibleButtonVariant.secondary => OutlinedButton(
          onPressed: effectiveOnPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(
              double.infinity,
              NavAstraTokens.buttonSecondaryHeight,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
            ),
          ),
          child: content,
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
