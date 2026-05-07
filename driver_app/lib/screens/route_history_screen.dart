import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/route_model.dart';
import '../services/route_service.dart';
import '../services/driver_service.dart';
import 'active_route_screen.dart';

/// Driver's full route history — all statuses with cancel for stuck routes.
class RouteHistoryScreen extends StatefulWidget {
  const RouteHistoryScreen({super.key});

  @override
  State<RouteHistoryScreen> createState() => _RouteHistoryScreenState();
}

class _RouteHistoryScreenState extends State<RouteHistoryScreen> {
  List<RouteModel> _routes = [];
  bool _isLoading = true;
  String _filter = 'ALL';
  int? _driverId;

  // Cache of reverse-geocoded place names: key = "lat,lng"
  final Map<String, String> _placeCache = {};

  @override
  void initState() {
    super.initState();
    _loadDriverId();
    _loadRoutes();
  }

  Future<void> _loadDriverId() async {
    try {
      final profile = await DriverService.getProfile();
      if (mounted && profile != null) setState(() => _driverId = profile.userId);
    } catch (_) {}
  }

  Future<void> _loadRoutes() async {
    setState(() => _isLoading = true);
    try {
      final routes = await RouteService.getMyRoutes();
      if (mounted) {
        setState(() {
          _routes = routes;
          _routes.sort((a, b) {
            final at = a.completedAt ?? DateTime(2000);
            final bt = b.completedAt ?? DateTime(2000);
            return bt.compareTo(at);
          });
        });
        // Kick off geocoding for any route missing address strings
        _geocodeMissingAddresses();
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  /// For routes that have no stored address, reverse-geocode lazily and
  /// store in the cache so the UI can rebuild with proper names.
  Future<void> _geocodeMissingAddresses() async {
    for (final r in _routes) {
      if (r.originAddress == null) {
        _geocodePoint(r.originLat, r.originLng);
      }
      if (r.destinationAddress == null) {
        _geocodePoint(r.destinationLat, r.destinationLng);
      }
    }
  }

  Future<void> _geocodePoint(double lat, double lng) async {
    final key = '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
    if (_placeCache.containsKey(key)) return;
    try {
      final name = await RouteService.reverseGeocode(lat, lng);
      if (mounted) setState(() => _placeCache[key] = name);
    } catch (_) {}
  }

  String _placeName(double lat, double lng, String? stored) {
    if (stored != null && stored.isNotEmpty) return stored;
    final key = '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
    return _placeCache[key] ?? '${lat.toStringAsFixed(4)}°, ${lng.toStringAsFixed(4)}°';
  }

  List<RouteModel> get _filteredRoutes {
    switch (_filter) {
      case 'ACTIVE':    return _routes.where((r) => r.isActive).toList();
      case 'COMPLETED': return _routes.where((r) => r.status == 'COMPLETED').toList();
      case 'CANCELLED': return _routes.where((r) => r.status == 'CANCELLED').toList();
      default:          return _routes;
    }
  }

  // ── Cancel a stuck ACTIVE route ──────────────────────────────────────────
  Future<void> _cancelRoute(RouteModel route) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Route?'),
        content: const Text(
            'This route is stuck as Active. Cancelling will notify any waiting riders.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Cancel Route', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final ok = await RouteService.cancelRoute(route.routeId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? 'Route cancelled' : 'Could not cancel — try again'),
      backgroundColor: ok ? DriverTheme.online : Colors.red,
    ));
    if (ok) _loadRoutes();
  }

  // ── Re-open an active route (navigate to ActiveRouteScreen) ─────────────
  void _resumeRoute(RouteModel route) {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ActiveRouteScreen(route: route, driverId: _driverId)),
    ).then((_) => _loadRoutes());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DriverTheme.surface,
      appBar: AppBar(
        title: const Text('Route History'),
        backgroundColor: DriverTheme.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: Column(
        children: [
          // ─── Filter Chips ───
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            color: DriverTheme.primary,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['ALL', 'ACTIVE', 'COMPLETED', 'CANCELLED'].map((f) {
                  final selected = _filter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _filter = f),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                        decoration: BoxDecoration(
                          color: selected ? Colors.white : Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          f[0] + f.substring(1).toLowerCase(),
                          style: TextStyle(
                            color: selected ? DriverTheme.primary : Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // ─── Summary Bar ───
          if (!_isLoading && _routes.isNotEmpty) _buildSummaryBar(),

          // ─── Route List ───
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredRoutes.isEmpty
                    ? _buildEmpty()
                    : RefreshIndicator(
                        onRefresh: _loadRoutes,
                        color: DriverTheme.accent,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _filteredRoutes.length,
                          itemBuilder: (_, i) => _buildRouteCard(_filteredRoutes[i]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryBar() {
    final completed = _routes.where((r) => r.status == 'COMPLETED').length;
    final totalEarnings = _routes.fold<double>(0, (s, r) => s + r.earnings);
    final totalPassengers = _routes.fold<int>(0, (s, r) => s + r.occupiedSeats);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: DriverTheme.cardShadow,
      ),
      child: Row(
        children: [
          _summaryTile(Icons.route, '$completed', 'Routes', DriverTheme.accent),
          _divider(),
          _summaryTile(Icons.people, '$totalPassengers', 'Riders', DriverTheme.online),
          _divider(),
          _summaryTile(Icons.currency_rupee,
              '₹${totalEarnings.toStringAsFixed(0)}', 'Earned', DriverTheme.earnings),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 36, color: Colors.grey.shade200);

  Widget _summaryTile(IconData icon, String value, String label, Color color) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: color)),
          Text(label, style: const TextStyle(fontSize: 11, color: DriverTheme.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.route, size: 56, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            _filter == 'ALL' ? 'No routes yet' : 'No ${_filter.toLowerCase()} routes',
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w600, color: DriverTheme.textSecondary),
          ),
          const SizedBox(height: 6),
          const Text('Your route history will appear here',
              style: TextStyle(color: DriverTheme.textSecondary, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildRouteCard(RouteModel route) {
    final isActive = route.isActive;
    final isCancelled = route.status == 'CANCELLED';

    Color statusColor;
    Color statusBg;
    if (isActive) {
      statusColor = DriverTheme.online;
      statusBg = DriverTheme.online.withValues(alpha: 0.1);
    } else if (isCancelled) {
      statusColor = DriverTheme.textSecondary;
      statusBg = Colors.grey.withValues(alpha: 0.1);
    } else {
      statusColor = DriverTheme.accent;
      statusBg = DriverTheme.accent.withValues(alpha: 0.1);
    }

    final origin = _placeName(route.originLat, route.originLng, route.originAddress);
    final dest = _placeName(route.destinationLat, route.destinationLng, route.destinationAddress);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(DriverTheme.radiusMd),
        boxShadow: DriverTheme.cardShadow,
        border: isActive
            ? Border.all(color: DriverTheme.online.withValues(alpha: 0.35), width: 1.5)
            : null,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header: status + date ──
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: statusBg, borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isActive) ...[
                            Container(
                              width: 7, height: 7,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                  color: DriverTheme.online, shape: BoxShape.circle),
                            ),
                          ],
                          Text(route.statusLabel,
                              style: TextStyle(
                                  color: statusColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12)),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (route.completedAt != null)
                      Text(
                        DateFormat('dd MMM, hh:mm a').format(route.completedAt!),
                        style: const TextStyle(
                            fontSize: 11, color: DriverTheme.textSecondary),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Route corridor ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(
                        children: [
                          const Icon(Icons.trip_origin, size: 12, color: DriverTheme.online),
                          Container(
                              width: 2, height: 22,
                              color: DriverTheme.online.withValues(alpha: 0.25)),
                          const Icon(Icons.location_on, size: 14, color: DriverTheme.offline),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(origin,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: DriverTheme.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 14),
                          Text(dest,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: DriverTheme.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    if (route.earnings > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: DriverTheme.earnings.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          children: [
                            Text('₹${route.earnings.toStringAsFixed(0)}',
                                style: const TextStyle(
                                    color: DriverTheme.earnings,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15)),
                            const Text('earned',
                                style: TextStyle(
                                    color: DriverTheme.earnings, fontSize: 10)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),

                // ── Passengers ──
                Row(
                  children: [
                    const Icon(Icons.people, size: 14, color: DriverTheme.textSecondary),
                    const SizedBox(width: 5),
                    Text('${route.occupiedSeats} / ${route.totalSeats} passengers',
                        style: const TextStyle(
                            fontSize: 12, color: DriverTheme.textSecondary)),
                    const SizedBox(width: 12),
                    const Icon(Icons.event_seat, size: 14, color: DriverTheme.textSecondary),
                    const SizedBox(width: 5),
                    Text('${route.availableSeats} seats left',
                        style: const TextStyle(
                            fontSize: 12, color: DriverTheme.textSecondary)),
                  ],
                ),
              ],
            ),
          ),

          // ── Actions for ACTIVE routes ──
          if (isActive) ...[
            Container(height: 1, color: Colors.grey.shade100),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _resumeRoute(route),
                    borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(DriverTheme.radiusMd)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.play_circle_outline,
                              size: 16, color: DriverTheme.accent),
                          const SizedBox(width: 6),
                          Text('Resume',
                              style: TextStyle(
                                  color: DriverTheme.accent,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 40, color: Colors.grey.shade100),
                Expanded(
                  child: InkWell(
                    onTap: () => _cancelRoute(route),
                    borderRadius: const BorderRadius.only(
                        bottomRight: Radius.circular(DriverTheme.radiusMd)),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.cancel_outlined, size: 16, color: Colors.red),
                          SizedBox(width: 6),
                          Text('Cancel Route',
                              style: TextStyle(
                                  color: Colors.red,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13)),
                        ],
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

