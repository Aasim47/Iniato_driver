import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../config/design_system.dart';
import 'iniato_button.dart';

/// Format rupees cleanly: ₹80 for whole numbers, ₹80.50 when paise exist.
String formatInr(double amount) {
  final rounded = (amount * 100).round() / 100;
  return rounded == rounded.roundToDouble()
      ? '₹${rounded.toStringAsFixed(0)}'
      : '₹${rounded.toStringAsFixed(2)}';
}

/// Build an NPCI-compliant UPI payment URI scannable by GPay, PhonePe, Paytm, BHIM.
String buildUpiUri({
  required String upiId,
  required String payeeName,
  required double amount,
  required String note,
}) {
  return 'upi://pay'
      '?pa=${Uri.encodeQueryComponent(upiId.trim())}'
      '&pn=${Uri.encodeQueryComponent(payeeName.trim().isEmpty ? 'Iniato Driver' : payeeName.trim())}'
      '&am=${amount.toStringAsFixed(2)}'
      '&cu=INR'
      '&tn=${Uri.encodeQueryComponent(note)}';
}

/// Post-ride payment collection sheet for drivers.
/// Offers both a scannable UPI QR code and one-tap Cash confirmation.
class PaymentCollectSheet extends StatefulWidget {
  final double amount;
  final double? convenienceFee;
  final String title;
  final String subtitle;
  final String note;
  final String? driverName;
  final String? upiId;
  final Future<bool> Function()? onConfirmCash;

  const PaymentCollectSheet({
    super.key,
    required this.amount,
    this.convenienceFee,
    required this.title,
    required this.subtitle,
    required this.note,
    this.driverName,
    this.upiId,
    this.onConfirmCash,
  });

  /// Returns `true` when payment was marked collected (cash or UPI), `null`/`false` otherwise.
  static Future<bool?> show(
    BuildContext context, {
    required double amount,
    double? convenienceFee,
    required String title,
    required String subtitle,
    required String note,
    String? driverName,
    String? upiId,
    Future<bool> Function()? onConfirmCash,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PaymentCollectSheet(
        amount: amount,
        convenienceFee: convenienceFee,
        title: title,
        subtitle: subtitle,
        note: note,
        driverName: driverName,
        upiId: upiId,
        onConfirmCash: onConfirmCash,
      ),
    );
  }

  @override
  State<PaymentCollectSheet> createState() => _PaymentCollectSheetState();
}

class _PaymentCollectSheetState extends State<PaymentCollectSheet> {
  late bool _showQr;
  bool _isConfirming = false;

  bool get _hasUpi =>
      widget.upiId != null && widget.upiId!.trim().contains('@');

  @override
  void initState() {
    super.initState();
    _showQr = _hasUpi;
  }

  Future<void> _confirmPayment({required bool isCash}) async {
    setState(() => _isConfirming = true);
    try {
      if (isCash && widget.onConfirmCash != null) {
        final ok = await widget.onConfirmCash!();
        if (!mounted) return;
        if (!ok) {
          setState(() => _isConfirming = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not confirm cash payment')),
          );
          return;
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _isConfirming = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error confirming payment')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fee = widget.convenienceFee ?? 0.0;
    final hasFee = fee > 0;
    final upiUri = _hasUpi
        ? buildUpiUri(
            upiId: widget.upiId!,
            payeeName: widget.driverName ?? 'Iniato Driver',
            amount: widget.amount,
            note: widget.note,
          )
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        14,
        24,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: IniatoColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(widget.title, style: IniatoTypography.screenHeading),
            const SizedBox(height: 4),
            Text(widget.subtitle, style: IniatoTypography.secondary),
            const SizedBox(height: 16),

            // Exact Fare Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: IniatoColors.lightMint,
                borderRadius: BorderRadius.circular(IniatoRadius.card),
                border: Border.all(color: IniatoColors.border),
              ),
              child: Column(
                children: [
                  Text(
                    'Collect from rider',
                    style: IniatoTypography.caption.copyWith(
                      color: IniatoColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatInr(widget.amount),
                    style: IniatoTypography.fare.copyWith(fontSize: 32),
                  ),
                  if (hasFee) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Includes ${formatInr(fee)} platform fee (added to dues, not extra for rider)',
                      textAlign: TextAlign.center,
                      style: IniatoTypography.caption.copyWith(
                        color: IniatoColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Payment mode switcher
            Row(
              children: [
                Expanded(
                  child: _ModeTab(
                    label: 'Show UPI QR',
                    icon: Icons.qr_code_2_rounded,
                    selected: _showQr,
                    onTap: () => setState(() => _showQr = true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ModeTab(
                    label: 'Cash',
                    icon: Icons.payments_outlined,
                    selected: !_showQr,
                    onTap: () => setState(() => _showQr = false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            if (_showQr) ...[
              if (_hasUpi && upiUri != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(IniatoRadius.card),
                    border: Border.all(color: IniatoColors.border, width: 1.5),
                    boxShadow: IniatoShadows.card,
                  ),
                  child: Column(
                    children: [
                      QrImageView(
                        data: upiUri,
                        version: QrVersions.auto,
                        size: 200,
                        backgroundColor: Colors.white,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: Colors.black,
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              widget.upiId!,
                              style: IniatoTypography.body.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: widget.upiId!),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('UPI ID copied')),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            color: IniatoColors.primaryGreen,
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.all(4),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Scan with GPay, PhonePe, Paytm or BHIM',
                        style: IniatoTypography.caption.copyWith(
                          color: IniatoColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                IniatoButton(
                  label: 'Payment received (UPI)',
                  icon: Icons.check_circle_outline_rounded,
                  isLoading: _isConfirming,
                  onPressed: () => _confirmPayment(isCash: false),
                ),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: IniatoColors.softOrange,
                    borderRadius: BorderRadius.circular(IniatoRadius.card),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.qr_code_rounded,
                        size: 40,
                        color: IniatoColors.brandOrange,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Add your UPI ID in Profile to show a scannable QR code',
                        textAlign: TextAlign.center,
                        style: IniatoTypography.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Collect this ride in cash below for now.',
                        style: IniatoTypography.secondary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                IniatoButton(
                  label: 'Collect cash (${formatInr(widget.amount)})',
                  icon: Icons.payments_outlined,
                  isLoading: _isConfirming,
                  onPressed: () => _confirmPayment(isCash: true),
                ),
              ],
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: IniatoColors.lightMint,
                  borderRadius: BorderRadius.circular(IniatoRadius.card),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.payments_rounded,
                      size: 42,
                      color: IniatoColors.primaryGreen,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Collect ${formatInr(widget.amount)} in cash',
                      style: IniatoTypography.sectionHeading,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap below once you have received the cash from the rider.',
                      textAlign: TextAlign.center,
                      style: IniatoTypography.secondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              IniatoButton(
                label: 'Confirm cash received',
                icon: Icons.check_rounded,
                isLoading: _isConfirming,
                onPressed: () => _confirmPayment(isCash: true),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? IniatoColors.primaryGreen : Colors.white,
          borderRadius: BorderRadius.circular(IniatoRadius.button),
          border: Border.all(
            color: selected ? IniatoColors.primaryGreen : IniatoColors.border,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? Colors.white : IniatoColors.textPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: IniatoTypography.body.copyWith(
                color: selected ? Colors.white : IniatoColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
