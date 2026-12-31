import 'package:flutter/material.dart';
import '../config/design_system.dart';
import '../models/direct_ride.dart';
import '../models/dues.dart';
import '../models/route_model.dart';
import '../services/direct_ride_service.dart';
import '../services/dues_service.dart';
import '../services/route_service.dart';
import '../widgets/iniato_components.dart';
import '../widgets/payment_collect_sheet.dart' show formatInr;
import 'dues_screen.dart';

/// Earnings dashboard — Concept C.
class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  bool _isLoading = true;
  bool _hasError = false;
  List<RouteModel> _completedRoutes = [];
  List<DirectRide> _completedDirectRides = [];
  EarningsSummary? _todaySummary;
  EarningsSummary? _weekSummary;
  EarningsSummary? _monthSummary;
  DuesStatus? _dues;

  double get _todayEarnings => _todaySummary?.net ?? _earningsFor(DateTime.now());
  double get _todayGross =>
      _todaySummary?.gross ?? _earningsFor(DateTime.now());
  double get _todayFee => _todaySummary?.platformFee ?? 0.0;
  double get _weekEarnings => _weekSummary?.net ?? _fallbackWeekEarnings();
  double get _monthEarnings => _monthSummary?.net ?? _fallbackMonthEarnings();

  double _fallbackWeekEarnings() {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    final routeSum = _completedRoutes
        .where(
          (r) => r.completedAt != null && r.completedAt!.isAfter(weekAgo),
        )
        .fold(0.0, (sum, r) => sum + r.earnings);
    final directSum = _completedDirectRides
        .where((d) {
          final dt = d.endTime ?? d.requestedTime;
          return dt != null && dt.isAfter(weekAgo);
        })
        .fold(0.0, (sum, d) => sum + (d.estimatedFare ?? 0.0));
    return routeSum + directSum;
  }

  double _fallbackMonthEarnings() {
    final now = DateTime.now();
    final monthAgo = now.subtract(const Duration(days: 30));
    final routeSum = _completedRoutes
        .where((r) => r.completedAt != null && r.completedAt!.isAfter(monthAgo))
        .fold(0.0, (sum, r) => sum + r.earnings);
    final directSum = _completedDirectRides
        .where((d) {
          final dt = d.endTime ?? d.requestedTime;
          return dt != null && dt.isAfter(monthAgo);
        })
        .fold(0.0, (sum, d) => sum + (d.estimatedFare ?? 0.0));
    return routeSum + directSum;
  }

  int get _todayTrips {
    if (_todaySummary != null) return _todaySummary!.rideCount;
    final now = DateTime.now();
    final routeCount = _completedRoutes
        .where((r) => r.completedAt != null && _isSameDay(r.completedAt!, now))
        .length;
    final directCount = _completedDirectRides
        .where((d) {
          final dt = d.endTime ?? d.requestedTime;
          return dt != null && _isSameDay(dt, now);
        })
        .length;
    return routeCount + directCount;
  }

  double _earningsFor(DateTime day) {
    final routeSum = _completedRoutes
        .where((r) => r.completedAt != null && _isSameDay(r.completedAt!, day))
        .fold(0.0, (sum, r) => sum + r.earnings);
    final directSum = _completedDirectRides
        .where((d) {
          final dt = d.endTime ?? d.requestedTime;
          return dt != null && _isSameDay(dt, day);
        })
        .fold(0.0, (sum, d) => sum + (d.estimatedFare ?? 0.0));
    return routeSum + directSum;
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  Future<void> _loadRoutes() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final now = DateTime.now();
      final results = await Future.wait([
        RouteService.getMyRoutes(),
        DirectRideService.getMyRides(),
        DuesService.getEarningsSummary(from: now, to: now),
        DuesService.getEarningsSummary(
          from: now.subtract(const Duration(days: 6)),
          to: now,
        ),
        DuesService.getEarningsSummary(
          from: now.subtract(const Duration(days: 29)),
          to: now,
        ),
        DuesService.getStatus(),
      ]);
      final routes = results[0] as List<RouteModel>;
      final directRides = results[1] as List<DirectRide>;
      if (mounted) {
        setState(() {
          _completedRoutes =
              routes.where((r) => r.status == 'COMPLETED').toList();
          _completedDirectRides =
              directRides.where((d) => d.status == 'COMPLETED').toList();
          _todaySummary = results[2] as EarningsSummary?;
          _weekSummary = results[3] as EarningsSummary?;
          _monthSummary = results[4] as EarningsSummary?;
          _dues = results[5] as DuesStatus?;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _openDues() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DuesScreen()),
    );
    if (mounted) _loadRoutes();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: IniatoColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Earnings',
                      style: IniatoTypography.screenHeading,
                    ),
                  ),
                  IconButton(
                    onPressed: _loadRoutes,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: IniatoColors.primaryGreen,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: IniatoColors.border),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: IniatoLoadingIndicator(
                        message: 'Loading earnings...',
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadRoutes,
                      color: IniatoColors.primaryGreen,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_hasError)
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: IniatoColors.softError,
                                  borderRadius: BorderRadius.circular(
                                    IniatoRadius.sm,
                                  ),
                                ),
                                child: Text(
                                  'Could not refresh earnings. Pull down to retry.',
                                  style: IniatoTypography.caption.copyWith(
                                    color: IniatoColors.error,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),

                            // Platform Dues Card
                            if (_dues != null) ...[
                              GestureDetector(
                                onTap: _openDues,
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: _dues!.blocked
                                        ? IniatoColors.softError
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(
                                      IniatoRadius.card,
                                    ),
                                    border: Border.all(
                                      color: _dues!.blocked
                                          ? IniatoColors.error
                                          : IniatoColors.border,
                                      width: _dues!.blocked ? 1.5 : 1,
                                    ),
                                    boxShadow: IniatoShadows.card,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                _dues!.blocked
                                                    ? Icons.block_rounded
                                                    : Icons
                                                          .account_balance_wallet_outlined,
                                                size: 20,
                                                color: _dues!.blocked
                                                    ? IniatoColors.error
                                                    : IniatoColors.primaryGreen,
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                _dues!.blocked
                                                    ? 'Dues limit reached'
                                                    : 'Platform dues',
                                                style: IniatoTypography
                                                    .cardHeading
                                                    .copyWith(
                                                      color: _dues!.blocked
                                                          ? IniatoColors.error
                                                          : IniatoColors
                                                                .textPrimary,
                                                    ),
                                              ),
                                            ],
                                          ),
                                          Text(
                                            '${formatInr(_dues!.balance)} / ${formatInr(_dues!.threshold)}',
                                            style: IniatoTypography.body
                                                .copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color: _dues!.blocked
                                                      ? IniatoColors.error
                                                      : IniatoColors
                                                            .primaryGreen,
                                                ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: LinearProgressIndicator(
                                          value: _dues!.progress,
                                          minHeight: 8,
                                          backgroundColor:
                                              IniatoColors.lightMint,
                                          valueColor: AlwaysStoppedAnimation(
                                            _dues!.blocked
                                                ? IniatoColors.error
                                                : _dues!.progress >= 0.75
                                                ? IniatoColors.brandOrange
                                                : IniatoColors.primaryGreen,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              _dues!.blocked
                                                  ? 'Clear dues to go online again'
                                                  : 'Tap to view ledger or pay early',
                                              style: IniatoTypography.caption,
                                            ),
                                          ),
                                          Text(
                                            _dues!.blocked
                                                ? 'Pay now →'
                                                : 'Details →',
                                            style: IniatoTypography.caption
                                                .copyWith(
                                                  color: _dues!.blocked
                                                      ? IniatoColors.error
                                                      : IniatoColors
                                                            .primaryGreen,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],

                            // Today's summary card
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(
                                color: IniatoColors.softMint,
                                borderRadius: BorderRadius.circular(
                                  IniatoRadius.cardLg,
                                ),
                                border: Border.all(
                                  color: IniatoColors.brandGreen.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    "Today's net earnings",
                                    style: IniatoTypography.secondary.copyWith(
                                      color: IniatoColors.primaryGreen,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    formatInr(_todayEarnings),
                                    style: IniatoTypography.fareLarge.copyWith(
                                      fontSize: 40,
                                    ),
                                  ),
                                  if (_todaySummary != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Collected ${formatInr(_todayGross)} · Fee ${formatInr(_todayFee)}',
                                      style: IniatoTypography.caption.copyWith(
                                        color: IniatoColors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  const Divider(
                                    height: 1,
                                    color: IniatoColors.border,
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      _buildMiniStat(
                                        Icons.route_outlined,
                                        '$_todayTrips',
                                        'Today routes',
                                      ),
                                      Container(
                                        width: 1,
                                        height: 32,
                                        color: IniatoColors.border,
                                      ),
                                      _buildMiniStat(
                                        Icons.check_circle_outline_rounded,
                                        '${_completedRoutes.length + _completedDirectRides.length}',
                                        'Total completed',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),

                            const Text(
                              'Overview',
                              style: IniatoTypography.sectionHeading,
                            ),
                            const SizedBox(height: 12),
                            _buildEarningsPeriod(
                              'This week',
                              _weekEarnings,
                              Icons.calendar_view_week_rounded,
                              IniatoColors.primaryGreen,
                              IniatoColors.softMint,
                            ),
                            _buildEarningsPeriod(
                              'This month',
                              _monthEarnings,
                              Icons.calendar_month_rounded,
                              IniatoColors.brandOrange,
                              IniatoColors.softOrange,
                            ),
                            const SizedBox(height: 20),

                            const Text(
                              'Completed rides & routes',
                              style: IniatoTypography.sectionHeading,
                            ),
                            const SizedBox(height: 12),

                            if (_completedRoutes.isEmpty &&
                                _completedDirectRides.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(28),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(
                                    IniatoRadius.card,
                                  ),
                                  border: Border.all(
                                    color: IniatoColors.border,
                                  ),
                                ),
                                child: const Column(
                                  children: [
                                    Icon(
                                      Icons.receipt_long_outlined,
                                      size: 40,
                                      color: IniatoColors.textHint,
                                    ),
                                    SizedBox(height: 10),
                                    Text(
                                      'No completed rides yet',
                                      style: IniatoTypography.secondary,
                                    ),
                                  ],
                                ),
                              )
                            else ...[
                              ..._completedDirectRides
                                  .take(20)
                                  .map(_buildDirectRideRow),
                              ..._completedRoutes.take(20).map(_buildRouteRow),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDirectRideRow(DirectRide d) {
    final dt = d.endTime ?? d.requestedTime;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(color: IniatoColors.border),
        boxShadow: IniatoShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: IniatoColors.softOrange,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.electric_rickshaw_outlined,
              color: IniatoColors.brandOrange,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.destinationName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: IniatoTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  dt != null
                      ? 'Point-to-point • ${dt.day}/${dt.month}/${dt.year}'
                      : 'Point-to-point',
                  style: IniatoTypography.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '₹${(d.estimatedFare ?? 0).toStringAsFixed(0)}',
            style: IniatoTypography.fare.copyWith(fontSize: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteRow(RouteModel r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(color: IniatoColors.border),
        boxShadow: IniatoShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: IniatoColors.softMint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.route_outlined,
              color: IniatoColors.primaryGreen,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.destinationAddress ?? 'Route #${r.routeId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: IniatoTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  r.completedAt != null
                      ? '${r.completedAt!.day}/${r.completedAt!.month}/${r.completedAt!.year}'
                      : 'Completed',
                  style: IniatoTypography.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '₹${r.earnings.toStringAsFixed(0)}',
            style: IniatoTypography.fare.copyWith(fontSize: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: IniatoColors.primaryGreen, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: IniatoTypography.sectionHeading.copyWith(
            color: IniatoColors.primaryGreen,
          ),
        ),
        Text(label, style: IniatoTypography.caption),
      ],
    );
  }

  Widget _buildEarningsPeriod(
    String label,
    double amount,
    IconData icon,
    Color fg,
    Color bg,
  ) {
    return Container(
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
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: fg, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: IniatoTypography.cardHeading)),
          Text(
            '₹${amount.toStringAsFixed(0)}',
            style: IniatoTypography.fare.copyWith(color: fg, fontSize: 22),
          ),
        ],
      ),
    );
  }
}
