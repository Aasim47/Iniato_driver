import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../config/design_system.dart';
import '../models/dues.dart';
import '../services/driver_service.dart';
import '../services/dues_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import '../widgets/payment_collect_sheet.dart' show formatInr;

/// Displays the driver's platform dues balance, ₹100 block status,
/// Razorpay settlement flow, and full accrual/payment transaction ledger.
class DuesScreen extends StatefulWidget {
  const DuesScreen({super.key});

  @override
  State<DuesScreen> createState() => _DuesScreenState();
}

class _DuesScreenState extends State<DuesScreen> {
  DuesStatus? _status;
  List<DuesLedgerEntry> _ledger = [];
  bool _isLoading = true;
  bool _isPaying = false;
  String? _error;

  Razorpay? _razorpay;
  String? _activeOrderId;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _razorpay = Razorpay()
        ..on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess)
        ..on(Razorpay.EVENT_PAYMENT_ERROR, _onPaymentError)
        ..on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
    }
    _load();
  }

  @override
  void dispose() {
    _razorpay?.clear();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        DuesService.getStatus(),
        DuesService.getTransactions(),
      ]);
      if (!mounted) return;
      setState(() {
        _status = results[0] as DuesStatus?;
        _ledger = results[1] as List<DuesLedgerEntry>;
        if (_status == null) {
          _error = 'Could not load dues status. Pull to retry.';
        }
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load dues right now. Please try again.';
        _isLoading = false;
      });
    }
  }

  Future<void> _startPayment() async {
    if (kIsWeb || _razorpay == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please pay dues from the Android or iOS driver app.'),
        ),
      );
      return;
    }
    final status = _status;
    if (status == null || status.balance <= 0) return;

    setState(() => _isPaying = true);
    try {
      final results = await Future.wait([
        DuesService.createPayOrder(),
        DriverService.getProfile(),
      ]);
      final order = results[0] as DuesOrder;
      final profile = results[1] as dynamic;
      _activeOrderId = order.orderId;

      final options = <String, Object>{
        'key': order.razorpayKeyId,
        'amount': order.amountPaise,
        'currency': order.currency,
        'order_id': order.orderId,
        'name': 'Iniato Platform Dues',
        'description': 'Clear pending platform fees',
        if (profile != null)
          'prefill': {
            if ((profile.phoneNumber as String).isNotEmpty)
              'contact': profile.phoneNumber,
            if ((profile.email as String).isNotEmpty) 'email': profile.email,
          },
        'theme': {'color': '#146C43'},
      };
      _razorpay!.open(options);
    } catch (e) {
      if (mounted) {
        setState(() => _isPaying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: IniatoColors.error,
          ),
        );
      }
    }
  }

  Future<void> _onPaymentSuccess(PaymentSuccessResponse response) async {
    final orderId = response.orderId ?? _activeOrderId ?? '';
    final paymentId = response.paymentId ?? '';
    final signature = response.signature ?? '';
    try {
      final updated = await DuesService.verifyPayment(
        orderId: orderId,
        paymentId: paymentId,
        signature: signature,
      );
      if (!mounted) return;
      setState(() {
        _status = updated;
        _isPaying = false;
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.blocked
                ? 'Payment received!'
                : 'Dues cleared! You can go online now.',
          ),
          backgroundColor: IniatoColors.primaryGreen,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isPaying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: IniatoColors.error,
          ),
        );
      }
    }
  }

  void _onPaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    setState(() => _isPaying = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          response.message?.isNotEmpty == true
              ? response.message!
              : 'Payment cancelled or failed',
        ),
      ),
    );
  }

  void _onExternalWallet(ExternalWalletResponse response) {
    if (!mounted) return;
    setState(() => _isPaying = false);
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final progressColor = status == null
        ? IniatoColors.primaryGreen
        : status.blocked
        ? IniatoColors.error
        : status.progress >= 0.75
        ? IniatoColors.brandOrange
        : IniatoColors.primaryGreen;

    return Scaffold(
      backgroundColor: IniatoColors.background,
      appBar: AppBar(
        title: const Text('Platform Dues'),
        backgroundColor: Colors.white,
        foregroundColor: IniatoColors.textPrimary,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(
              Icons.refresh_rounded,
              color: IniatoColors.primaryGreen,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: IniatoLoadingIndicator(message: 'Loading dues...'),
            )
          : RefreshIndicator(
              onRefresh: _load,
              color: IniatoColors.primaryGreen,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_error != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: IniatoColors.softError,
                          borderRadius: BorderRadius.circular(IniatoRadius.sm),
                        ),
                        child: Text(
                          _error!,
                          style: IniatoTypography.body.copyWith(
                            color: IniatoColors.error,
                          ),
                        ),
                      ),
                    if (status != null) ...[
                      // Blocked alert banner
                      if (status.blocked)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: IniatoColors.softError,
                            borderRadius: BorderRadius.circular(
                              IniatoRadius.card,
                            ),
                            border: Border.all(
                              color: IniatoColors.error.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.block_rounded,
                                color: IniatoColors.error,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Account paused — clear ${formatInr(status.amountToUnblock)} to go online and accept rides again.',
                                  style: IniatoTypography.body.copyWith(
                                    color: IniatoColors.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Main dues card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(
                            IniatoRadius.cardLg,
                          ),
                          border: Border.all(color: IniatoColors.border),
                          boxShadow: IniatoShadows.card,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Pending platform fees',
                                  style: IniatoTypography.secondary.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: status.blocked
                                        ? IniatoColors.softError
                                        : IniatoColors.softMint,
                                    borderRadius: BorderRadius.circular(
                                      IniatoRadius.pill,
                                    ),
                                  ),
                                  child: Text(
                                    status.blocked ? 'BLOCKED' : 'ACTIVE',
                                    style: IniatoTypography.caption.copyWith(
                                      color: status.blocked
                                          ? IniatoColors.error
                                          : IniatoColors.primaryGreen,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  formatInr(status.balance),
                                  style: IniatoTypography.fareLarge.copyWith(
                                    fontSize: 36,
                                    color: progressColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '/ ${formatInr(status.threshold)} limit',
                                  style: IniatoTypography.secondary,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: status.progress,
                                minHeight: 10,
                                backgroundColor: IniatoColors.lightMint,
                                valueColor: AlwaysStoppedAnimation(
                                  progressColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              status.blocked
                                  ? 'Limit reached. Pay now to unlock driving.'
                                  : '${formatInr(status.remainingBeforeBlock)} remaining before account pauses at ${formatInr(status.threshold)}.',
                              style: IniatoTypography.caption.copyWith(
                                color: IniatoColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 18),
                            if (status.balance > 0)
                              IniatoButton(
                                label:
                                    'Pay ${formatInr(status.balance)} via Razorpay',
                                icon: Icons.lock_outline_rounded,
                                isLoading: _isPaying,
                                onPressed: _startPayment,
                                height: 52,
                              )
                            else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: IniatoColors.softMint,
                                  borderRadius: BorderRadius.circular(
                                    IniatoRadius.sm,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: IniatoColors.primaryGreen,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'All dues cleared!',
                                      style: IniatoTypography.body.copyWith(
                                        color: IniatoColors.primaryGreen,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Lifetime summary row
                      Row(
                        children: [
                          Expanded(
                            child: _LifetimeTile(
                              label: 'Lifetime fees',
                              value: formatInr(status.lifetimeAccrued),
                              icon: Icons.receipt_long_outlined,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _LifetimeTile(
                              label: 'Lifetime paid',
                              value: formatInr(status.lifetimePaid),
                              icon: Icons.verified_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],

                    const Text(
                      'Transaction history',
                      style: IniatoTypography.sectionHeading,
                    ),
                    const SizedBox(height: 12),
                    if (_ledger.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(
                            IniatoRadius.card,
                          ),
                          border: Border.all(color: IniatoColors.border),
                        ),
                        child: const Center(
                          child: Text(
                            'No dues transactions yet',
                            style: IniatoTypography.secondary,
                          ),
                        ),
                      )
                    else
                      ..._ledger.map((entry) => _LedgerTile(entry: entry)),
                  ],
                ),
              ),
            ),
    );
  }
}

class _LifetimeTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _LifetimeTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(color: IniatoColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: IniatoColors.primaryGreen),
          const SizedBox(height: 8),
          Text(value, style: IniatoTypography.cardHeading),
          const SizedBox(height: 2),
          Text(label, style: IniatoTypography.caption),
        ],
      ),
    );
  }
}

class _LedgerTile extends StatelessWidget {
  final DuesLedgerEntry entry;

  const _LedgerTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final isPayment = entry.isPayment;
    final dateStr = entry.createdAt != null
        ? DateFormat('d MMM, h:mm a').format(entry.createdAt!)
        : '';
    final rideTag = entry.rideKind != null && entry.rideId != null
        ? '${entry.rideKind} #${entry.rideId}'
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(color: IniatoColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isPayment
                  ? IniatoColors.softMint
                  : IniatoColors.softOrange,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isPayment
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              color: isPayment
                  ? IniatoColors.primaryGreen
                  : IniatoColors.brandOrange,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.note.isNotEmpty
                      ? entry.note
                      : (isPayment ? 'Dues payment' : 'Platform fee'),
                  style: IniatoTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [if (rideTag.isNotEmpty) rideTag, if (dateStr.isNotEmpty) dateStr]
                      .join(' · '),
                  style: IniatoTypography.caption,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isPayment ? '-' : '+'}${formatInr(entry.amount.abs())}',
                style: IniatoTypography.body.copyWith(
                  color: isPayment
                      ? IniatoColors.primaryGreen
                      : IniatoColors.error,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Bal ${formatInr(entry.balanceAfter)}',
                style: IniatoTypography.caption,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
