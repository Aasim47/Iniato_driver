import 'package:flutter/material.dart';
import '../config/design_system.dart';
import '../models/direct_ride.dart';
import '../models/route_model.dart';
import '../services/direct_ride_service.dart';
import '../services/route_service.dart';
import '../widgets/iniato_components.dart';

/// Earnings dashboard — Concept C.
class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  bool _isLoading = true;
  List<RouteModel> _completedRoutes = [];
  List<DirectRide> _completedDirectRides = [];

  double get _todayEarnings => _earningsFor(DateTime.now());
  double get _weekEarnings {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    final routeSum = _completedRoutes
        .where(
          (r) =>
              r.completedAt != null &&
              r.completedAt!.isAfter(weekAgo) &&
              r.completedAt!.isBefore(now),
        )
        .fold(0.0, (sum, r) => sum + r.earnings);
    final directSum = _completedDirectRides
        .where((d) {
          final dt = d.endTime ?? d.requestedTime;
          return dt != null && dt.isAfter(weekAgo) && dt.isBefore(now);
        })
        .fold(0.0, (sum, d) => sum + (d.estimatedFare ?? 0.0));
    return routeSum + directSum;
  }

  double get _monthEarnings {
    final now = DateTime.now();
    final monthAgo = DateTime(now.year, now.month - 1, now.day);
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
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        RouteService.getMyRoutes(),
        DirectRideService.getMyRides(),
      ]);
      final routes = results[0] as List<RouteModel>;
      final directRides = results[1] as List<DirectRide>;
      if (mounted) {
        setState(() {
          _completedRoutes =
              routes.where((r) => r.status == 'COMPLETED').toList();
          _completedDirectRides =
              directRides.where((d) => d.status == 'COMPLETED').toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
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
                                    "Today's gross earnings",
                                    style: IniatoTypography.secondary.copyWith(
                                      color: IniatoColors.primaryGreen,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '₹${_todayEarnings.toStringAsFixed(0)}',
                                    style: IniatoTypography.fareLarge.copyWith(
                                      fontSize: 40,
                                    ),
                                  ),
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
