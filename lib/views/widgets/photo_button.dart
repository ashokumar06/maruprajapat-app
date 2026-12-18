import 'package:flutter/material.dart';

/// Paints the focus ring above opaque photo previews.
class PhotoButton extends StatelessWidget {
  const PhotoButton({
    super.key,
    required this.label,
    required this.radius,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final double radius;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final focusColor = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: label,
      child: OutlinedButton(
        onPressed: onPressed,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          ),
          side: WidgetStateProperty.resolveWith((states) {
            if (!states.contains(WidgetState.focused)) return BorderSide.none;
            return BorderSide(
              color: focusColor,
              width: 3,
              strokeAlign: BorderSide.strokeAlignInside,
            );
          }),
        ),
        child: child,
      ),
    );
  }
}
