import 'package:flutter/material.dart';
import '../config/design_system.dart';

/// Animated Online / Offline pill toggle matching Concept-C/03-rides-and-driver.png.
class StatusToggle extends StatelessWidget {
  final bool isOnline;
  final bool isLoading;
  final ValueChanged<bool> onChanged;

  const StatusToggle({
    super.key,
    required this.isOnline,
    this.isLoading = false,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : () => onChanged(!isOnline),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(
          color: isOnline ? IniatoColors.softMint : IniatoColors.background,
          borderRadius: BorderRadius.circular(IniatoRadius.pill),
          border: Border.all(
            color: isOnline ? IniatoColors.brandGreen : IniatoColors.border,
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isOnline ? 'Online' : 'Offline',
              style: IniatoTypography.body.copyWith(
                color: isOnline
                    ? IniatoColors.primaryGreen
                    : IniatoColors.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 10),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 44,
              height: 26,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isOnline
                    ? IniatoColors.primaryGreen
                    : IniatoColors.textHint,
                borderRadius: BorderRadius.circular(IniatoRadius.pill),
              ),
              child: isLoading
                  ? const Center(
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    )
                  : AnimatedAlign(
                      duration: const Duration(milliseconds: 200),
                      alignment: isOnline
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
