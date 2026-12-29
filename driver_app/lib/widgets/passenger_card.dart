import 'package:flutter/material.dart';
import '../config/design_system.dart';
import 'iniato_components.dart';

/// Card showing passenger info during an active route — Concept C.
class PassengerCard extends StatelessWidget {
  final String? name;
  final String? phone;
  final String? pickupLocation;
  final String? dropLocation;
  final String status;
  final VoidCallback? onConfirmCash;
  final VoidCallback? onDropPassenger;

  const PassengerCard({
    super.key,
    this.name,
    this.phone,
    this.pickupLocation,
    this.dropLocation,
    required this.status,
    this.onConfirmCash,
    this.onDropPassenger,
  });

  Color get _statusBg {
    switch (status) {
      case 'CONFIRMED':
      case 'DROPPED':
        return IniatoColors.softMint;
      case 'PENDING':
        return IniatoColors.softOrange;
      default:
        return IniatoColors.background;
    }
  }

  Color get _statusFg {
    switch (status) {
      case 'CONFIRMED':
      case 'DROPPED':
        return IniatoColors.primaryGreen;
      case 'PENDING':
        return const Color(0xFFB4690E);
      default:
        return IniatoColors.textSecondary;
    }
  }

  String get _statusLabel {
    switch (status) {
      case 'CONFIRMED':
        return 'On board';
      case 'DROPPED':
        return 'Dropped off';
      case 'PENDING':
        return 'Pending';
      default:
        return status;
    }
  }

  bool get _isDroppable => status == 'CONFIRMED';

  @override
  Widget build(BuildContext context) {
    final displayName = name ?? 'Passenger';
    final initials = displayName.isNotEmpty
        ? displayName
              .trim()
              .split(' ')
              .map((e) => e[0])
              .take(2)
              .join()
              .toUpperCase()
        : 'P';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(color: IniatoColors.border),
        boxShadow: IniatoShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: IniatoColors.softMint,
                child: Text(
                  initials,
                  style: IniatoTypography.caption.copyWith(
                    color: IniatoColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName, style: IniatoTypography.cardHeading),
                    if (phone != null)
                      Text(phone!, style: IniatoTypography.caption),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _statusBg,
                  borderRadius: BorderRadius.circular(IniatoRadius.pill),
                ),
                child: Text(
                  _statusLabel,
                  style: IniatoTypography.caption.copyWith(
                    color: _statusFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (pickupLocation != null || dropLocation != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: IniatoColors.lightMint,
                borderRadius: BorderRadius.circular(IniatoRadius.sm),
              ),
              child: Row(
                children: [
                  const IniatoRouteIndicator(lineHeight: 18, nodeSize: 11),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (pickupLocation != null)
                          Text(
                            pickupLocation!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: IniatoTypography.body.copyWith(
                              fontSize: 13.5,
                            ),
                          ),
                        if (pickupLocation != null && dropLocation != null)
                          const SizedBox(height: 8),
                        if (dropLocation != null)
                          Text(
                            dropLocation!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: IniatoTypography.body.copyWith(
                              fontSize: 13.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_isDroppable ||
              (onConfirmCash != null && status != 'DROPPED')) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (_isDroppable && onDropPassenger != null)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onDropPassenger,
                      icon: const Icon(Icons.where_to_vote_outlined, size: 18),
                      label: const Text('Drop off'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: IniatoColors.primaryGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            IniatoRadius.button,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_isDroppable &&
                    onDropPassenger != null &&
                    onConfirmCash != null)
                  const SizedBox(width: 10),
                if (onConfirmCash != null && status != 'DROPPED')
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onConfirmCash,
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Cash'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: IniatoColors.primaryGreen,
                        minimumSize: const Size(0, 48),
                        side: const BorderSide(
                          color: IniatoColors.primaryGreen,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            IniatoRadius.button,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
