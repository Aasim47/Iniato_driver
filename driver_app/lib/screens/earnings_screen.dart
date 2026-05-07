import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../models/route_model.dart';
import '../services/route_service.dart';

/// Earnings dashboard — completed rides and earnings summary.
class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  bool _isLoading = true;
  List<RouteModel> _completedRoutes = [];

  double get _todayEarnings => _earningsFor(DateTime.now());
  double get _weekEarnings {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    return _completedRoutes
        .where((r) => r.completedAt != null &&
            r.completedAt!.isAfter(weekAgo) &&
            r.completedAt!.isBefore(now))
        .fold(0.0, (sum, r) => sum + r.earnings);
  }
  double get _monthEarnings {
    final now = DateTime.now();
    final monthAgo = DateTime(now.year, now.month - 1, now.day);
    return _completedRoutes
        .where((r) => r.completedAt != null && r.completedAt!.isAfter(monthAgo))
        .fold(0.0, (sum, r) => sum + r.earnings);
  }

  int get _todayTrips => _completedRoutes
      .where((r) => r.completedAt != null &&
          _isSameDay(r.completedAt!, DateTime.now()))
      .length;

  double _earningsFor(DateTime day) => _completedRoutes
      .where((r) => r.completedAt != null && _isSameDay(r.completedAt!, day))
      .fold(0.0, (sum, r) => sum + r.earnings);

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  Future<void> _loadRoutes() async {
    setState(() => _isLoading = true);
    final routes = await RouteService.getMyRoutes();
    if (mounted) {
      setState(() {
        _completedRoutes = routes.where((r) => r.status == 'COMPLETED').toList();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Earnings'),
        backgroundColor: DriverTheme.primary,
        automaticallyImplyLeading: false,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadRoutes,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ─── Today's Summary Card ───
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: DriverTheme.backgroundGradient,
                        borderRadius: BorderRadius.circular(DriverTheme.radiusLg),
                        boxShadow: DriverTheme.elevatedShadow,
                      ),
                      child: Column(
                        children: [
                          const Text("Today's Earnings",
                              style: TextStyle(color: Colors.white70, fontSize: 14,
                                  fontWeight: FontWeight.w500)),
                          const SizedBox(height: 8),
                          Text('₹${_todayEarnings.toStringAsFixed(0)}',
                              style: const TextStyle(color: Colors.white,
                                  fontSize: 42, fontWeight: FontWeight.w700,
                                  letterSpacing: 1)),
                          const SizedBox(height: 16),
                          Container(height: 1,
                              color: Colors.white.withValues(alpha: 0.15)),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildMiniStat(Icons.route, '$_todayTrips', 'Trips'),
                              Container(width: 1, height: 30,
                                  color: Colors.white.withValues(alpha: 0.2)),
                              _buildMiniStat(Icons.people,
                                  '${_completedRoutes.length}', 'Total Rides'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ─── Period Earnings ───
                    Text('Earnings Overview', style: DriverTheme.subheading),
                    const SizedBox(height: 16),
                    _buildEarningsPeriod('This Week', _weekEarnings,
                        Icons.calendar_view_week, DriverTheme.accent),
                    _buildEarningsPeriod('This Month', _monthEarnings,
                        Icons.calendar_month, DriverTheme.earnings),
                    const SizedBox(height: 24),

                    // ─── Recent Routes ───
                    Text('Recent Routes', style: DriverTheme.subheading),
                    const SizedBox(height: 16),

                    if (_completedRoutes.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: DriverTheme.accent.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(DriverTheme.radiusMd),
                          border: Border.all(
                              color: DriverTheme.accent.withValues(alpha: 0.1)),
                        ),
                        child: Column(children: [
                          Icon(Icons.receipt_long_outlined, size: 40,
                              color: DriverTheme.textSecondary
                                  .withValues(alpha: 0.4)),
                          const SizedBox(height: 12),
                          Text('No completed routes yet',
                              style: DriverTheme.caption.copyWith(fontSize: 14)),
                        ]),
                      )
                    else
                      ..._completedRoutes.take(20).map((r) => _buildRouteRow(r)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildRouteRow(RouteModel r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(DriverTheme.radiusMd),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
            color: DriverTheme.earnings.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.route, color: DriverTheme.earnings, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Route #${r.routeId}',
                style: DriverTheme.body.copyWith(fontWeight: FontWeight.w600)),
            Text(r.completedAt != null
                ? '${r.completedAt!.day}/${r.completedAt!.month}/${r.completedAt!.year}'
                : 'Completed',
                style: DriverTheme.caption.copyWith(fontSize: 12)),
          ]),
        ),
        Text('₹${r.earnings.toStringAsFixed(0)}',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                color: DriverTheme.earnings)),
      ]),
    );
  }

  Widget _buildMiniStat(IconData icon, String value, String label) {
    return Column(children: [
      Icon(icon, color: Colors.white70, size: 18),
      const SizedBox(height: 4),
      Text(value, style: const TextStyle(color: Colors.white, fontSize: 18,
          fontWeight: FontWeight.w700)),
      Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.6),
          fontSize: 12)),
    ]);
  }

  Widget _buildEarningsPeriod(String label, double amount, IconData icon, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(DriverTheme.radiusMd),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Row(children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 16),
        Expanded(child: Text(label, style: DriverTheme.body)),
        Text('₹${amount.toStringAsFixed(0)}',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}
