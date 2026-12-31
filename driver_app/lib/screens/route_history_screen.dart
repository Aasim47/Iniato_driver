import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/design_system.dart';
import '../models/direct_ride.dart';
import '../models/route_model.dart';
import '../services/direct_ride_service.dart';
import '../services/driver_service.dart';
import '../services/route_service.dart';
import '../widgets/iniato_components.dart';
import 'active_route_screen.dart';
import 'direct_ride_screen.dart';

/// Driver's full route history — Concept C.
class RouteHistoryScreen extends StatefulWidget {
  const RouteHistoryScreen({super.key});

  @override
  State<RouteHistoryScreen> createState() => _RouteHistoryScreenState();
}

class _RouteHistoryScreenState extends State<RouteHistoryScreen> {
  List<RouteModel> _routes = [];
  List<DirectRide> _directRides = [];
  bool _isLoading = true;
  String _filter = 'ALL';
  int? _driverId;

  final Map<String, String> _placeCache = {};
  final Set<String> _inFlightGeocodes = {};

  @override
  void initState() {
    super.initState();
    _loadDriverId();
    _loadRoutes();
  }

  Future<void> _loadDriverId() async {
    try {
      final profile = await DriverService.getProfile();
      if (mounted && profile != null) {
        setState(() => _driverId = profile.userId);
      }
    } catch (_) {}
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
          _routes = routes;
          _routes.sort((a, b) {
            final at = a.displayTime ?? DateTime(2000);
            final bt = b.displayTime ?? DateTime(2000);
            return bt.compareTo(at);
          });
          _directRides = directRides;
          _directRides.sort((a, b) {
            final at = a.endTime ?? a.requestedTime ?? DateTime(2000);
            final bt = b.endTime ?? b.requestedTime ?? DateTime(2000);
            return bt.compareTo(at);
          });
        });
        _geocodeMissingAddresses();
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  List<DirectRide> get _filteredDirectRides {
    switch (_filter) {
      case 'ACTIVE':
        return _directRides.where((d) => d.isActive).toList();
      case 'COMPLETED':
        return _directRides.where((d) => d.status == 'COMPLETED').toList();
      case 'CANCELLED':
        return _directRides.where((d) => d.status == 'CANCELLED').toList();
      default:
        return _directRides;
    }
  }

  Future<void> _geocodeMissingAddresses() async {
    final pending = <Future<void>>[];
    for (final r in _routes) {
      if (r.originAddress == null) {
        pending.add(_geocodePoint(r.originLat, r.originLng));
      }
      if (r.destinationAddress == null) {
        pending.add(_geocodePoint(r.destinationLat, r.destinationLng));
      }
    }
    if (pending.isNotEmpty) {
      // Wait for all unique addresses and trigger one setState instead of N.
      await Future.wait(pending);
      if (mounted) setState(() {});
    }
  }

  Future<void> _geocodePoint(double lat, double lng) async {
    final key = '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
    if (_placeCache.containsKey(key) || _inFlightGeocodes.contains(key)) return;
    _inFlightGeocodes.add(key);
    try {
      final name = await RouteService.reverseGeocode(lat, lng);
      _placeCache[key] = name;
    } catch (_) {
    } finally {
      _inFlightGeocodes.remove(key);
    }
  }

  String _placeName(double lat, double lng, String? stored) {
    if (stored != null && stored.isNotEmpty) return stored;
    final key = '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
    return _placeCache[key] ??
        '${lat.toStringAsFixed(4)}°, ${lng.toStringAsFixed(4)}°';
  }

  List<RouteModel> get _filteredRoutes {
    switch (_filter) {
      case 'ACTIVE':
        return _routes.where((r) => r.isActive).toList();
      case 'COMPLETED':
        return _routes.where((r) => r.status == 'COMPLETED').toList();
      case 'CANCELLED':
        return _routes.where((r) => r.status == 'CANCELLED').toList();
      default:
        return _routes;
    }
  }

  Future<void> _cancelRoute(RouteModel route) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(IniatoRadius.card),
        ),
        title: const Text(
          'Cancel route?',
          style: IniatoTypography.sectionHeading,
        ),
        content: const Text(
          'Cancelling an active route will notify any waiting riders.',
          style: IniatoTypography.secondary,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: IniatoColors.error,
              minimumSize: const Size(110, 42),
            ),
            child: const Text('Cancel route'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final ok = await RouteService.cancelRoute(route.routeId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Route cancelled' : 'Could not cancel — try again'),
        backgroundColor: ok ? IniatoColors.primaryGreen : IniatoColors.error,
      ),
    );
    if (ok) _loadRoutes();
  }

  void _resumeRoute(RouteModel route) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ActiveRouteScreen(route: route, driverId: _driverId),
      ),
    ).then((_) => _loadRoutes());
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Routes',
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
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['ALL', 'ACTIVE', 'COMPLETED', 'CANCELLED'].map(
                        (f) {
                          final selected = _filter == f;
                          final label = f[0] + f.substring(1).toLowerCase();
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () => setState(() => _filter = f),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? IniatoColors.primaryGreen
                                      : IniatoColors.lightMint,
                                  borderRadius: BorderRadius.circular(
                                    IniatoRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: IniatoTypography.caption.copyWith(
                                    color: selected
                                        ? Colors.white
                                        : IniatoColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ).toList(),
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
                        message: 'Loading your routes...',
                      ),
                    )
                  : (_filteredRoutes.isEmpty && _filteredDirectRides.isEmpty)
                  ? _buildEmpty()
                  : RefreshIndicator(
                      onRefresh: _loadRoutes,
                      color: IniatoColors.primaryGreen,
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          ..._filteredDirectRides.map(_buildDirectRideCard),
                          ..._filteredRoutes.map(_buildRouteCard),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: IniatoColors.softMint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.route_outlined,
                size: 38,
                color: IniatoColors.primaryGreen,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _filter == 'ALL'
                  ? 'No routes yet'
                  : 'No ${_filter.toLowerCase()} routes',
              style: IniatoTypography.sectionHeading,
            ),
            const SizedBox(height: 6),
            const Text(
              'Your route history will appear here.',
              style: IniatoTypography.secondary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDirectRideCard(DirectRide ride) {
    final isActive = ride.isActive;
    final isCancelled = ride.status == 'CANCELLED';
    final statusFg = isCancelled
        ? IniatoColors.error
        : IniatoColors.primaryGreen;
    final statusBg = isCancelled
        ? IniatoColors.softError
        : (isActive ? IniatoColors.softMint : IniatoColors.lightMint);
    final dt = ride.endTime ?? ride.requestedTime;

    return GestureDetector(
      onTap: isActive
          ? () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DriverDirectRideScreen(ride: ride),
                ),
              ).then((_) => _loadRoutes());
            }
          : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(IniatoRadius.card),
          border: Border.all(
            color: isActive ? IniatoColors.brandGreen : IniatoColors.border,
            width: isActive ? 1.5 : 1,
          ),
          boxShadow: IniatoShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(IniatoRadius.pill),
                  ),
                  child: Text(
                    ride.statusLabel,
                    style: IniatoTypography.caption.copyWith(
                      color: statusFg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: IniatoColors.softOrange,
                    borderRadius: BorderRadius.circular(IniatoRadius.pill),
                  ),
                  child: Text(
                    'Point-to-point',
                    style: IniatoTypography.caption.copyWith(
                      color: const Color(0xFFB4690E),
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
                const Spacer(),
                if (dt != null)
                  Text(
                    DateFormat('dd MMM, hh:mm a').format(dt.toLocal()),
                    style: IniatoTypography.caption,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const IniatoRouteIndicator(lineHeight: 22, nodeSize: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ride.pickupLocationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IniatoTypography.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        ride.destinationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IniatoTypography.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (ride.estimatedFare != null && ride.estimatedFare! > 0) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: IniatoColors.softMint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '₹${ride.estimatedFare!.toStringAsFixed(0)}',
                          style: IniatoTypography.cardHeading.copyWith(
                            color: IniatoColors.primaryGreen,
                          ),
                        ),
                        Text(
                          ride.status == 'COMPLETED' ? 'earned' : 'est. fare',
                          style: IniatoTypography.caption.copyWith(
                            fontSize: 10,
                            color: IniatoColors.primaryGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRouteCard(RouteModel route) {
    final isActive = route.isActive;
    final isCancelled = route.status == 'CANCELLED';

    final statusFg = isActive
        ? IniatoColors.primaryGreen
        : isCancelled
        ? IniatoColors.error
        : IniatoColors.primaryGreen;
    final statusBg = isActive
        ? IniatoColors.softMint
        : isCancelled
        ? IniatoColors.softError
        : IniatoColors.lightMint;

    final origin = _placeName(
      route.originLat,
      route.originLng,
      route.originAddress,
    );
    final dest = _placeName(
      route.destinationLat,
      route.destinationLng,
      route.destinationAddress,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(
          color: isActive ? IniatoColors.brandGreen : IniatoColors.border,
          width: isActive ? 1.5 : 1,
        ),
        boxShadow: IniatoShadows.card,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(IniatoRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isActive) ...[
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: const BoxDecoration(
                                color: IniatoColors.primaryGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                          Text(
                            route.statusLabel,
                            style: IniatoTypography.caption.copyWith(
                              color: statusFg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (route.displayTime != null)
                      Text(
                        DateFormat(
                          'dd MMM, hh:mm a',
                        ).format(route.displayTime!.toLocal()),
                        style: IniatoTypography.caption,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const IniatoRouteIndicator(lineHeight: 22, nodeSize: 12),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            origin,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: IniatoTypography.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            dest,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: IniatoTypography.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (route.earnings > 0) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: IniatoColors.softMint,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '₹${route.earnings.toStringAsFixed(0)}',
                              style: IniatoTypography.cardHeading.copyWith(
                                color: IniatoColors.primaryGreen,
                              ),
                            ),
                            Text(
                              'earned',
                              style: IniatoTypography.caption.copyWith(
                                fontSize: 10,
                                color: IniatoColors.primaryGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                IniatoSeatIndicator(
                  availableSeats: route.availableSeats,
                  totalSeats: route.totalSeats,
                ),
              ],
            ),
          ),
          if (isActive) ...[
            const Divider(height: 1, color: IniatoColors.border),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _resumeRoute(route),
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(IniatoRadius.card),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.play_circle_outline_rounded,
                            size: 18,
                            color: IniatoColors.primaryGreen,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Resume',
                            style: IniatoTypography.caption.copyWith(
                              color: IniatoColors.primaryGreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 42, color: IniatoColors.border),
                Expanded(
                  child: InkWell(
                    onTap: () => _cancelRoute(route),
                    borderRadius: const BorderRadius.only(
                      bottomRight: Radius.circular(IniatoRadius.card),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.cancel_outlined,
                            size: 18,
                            color: IniatoColors.error,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Cancel route',
                            style: IniatoTypography.caption.copyWith(
                              color: IniatoColors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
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
