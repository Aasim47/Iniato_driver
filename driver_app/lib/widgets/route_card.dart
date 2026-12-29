import 'package:flutter/material.dart';
import '../config/design_system.dart';
import '../models/route_model.dart';

/// Route summary card — Concept C.
class RouteCard extends StatelessWidget {
  final RouteModel route;
  final VoidCallback? onTap;

  const RouteCard({super.key, required this.route, this.onTap});

  Color get _statusBg {
    switch (route.status) {
      case 'ACTIVE':
      case 'COMPLETED':
        return IniatoColors.softMint;
      case 'CANCELLED':
        return IniatoColors.softError;
      default:
        return IniatoColors.background;
    }
  }

  Color get _statusFg {
    switch (route.status) {
      case 'ACTIVE':
      case 'COMPLETED':
        return IniatoColors.primaryGreen;
      case 'CANCELLED':
        return IniatoColors.error;
      default:
        return IniatoColors.textSecondary;
    }
  }

  IconData get _statusIcon {
    switch (route.status) {
      case 'ACTIVE':
        return Icons.play_circle_outline_rounded;
      case 'COMPLETED':
        return Icons.check_circle_outline_rounded;
      case 'CANCELLED':
        return Icons.cancel_outlined;
      default:
        return Icons.info_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(IniatoRadius.card),
          border: Border.all(color: IniatoColors.border),
          boxShadow: IniatoShadows.card,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: IniatoColors.softMint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.route_outlined,
                color: IniatoColors.primaryGreen,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    route.destinationAddress ?? 'Route #${route.routeId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: IniatoTypography.cardHeading,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${route.occupiedSeats}/${route.totalSeats} passengers',
                    style: IniatoTypography.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _statusBg,
                borderRadius: BorderRadius.circular(IniatoRadius.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_statusIcon, size: 14, color: _statusFg),
                  const SizedBox(width: 4),
                  Text(
                    route.statusLabel,
                    style: IniatoTypography.caption.copyWith(
                      color: _statusFg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
