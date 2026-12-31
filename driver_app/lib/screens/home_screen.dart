import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as gl;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../config/design_system.dart';
import '../config/map_style.dart';
import '../models/direct_ride.dart';
import '../models/driver_profile.dart';
import '../models/route_model.dart';
import '../services/direct_ride_service.dart';
import '../services/driver_service.dart';
import '../services/location_service.dart';
import '../services/route_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import '../widgets/payment_collect_sheet.dart' show formatInr;
import '../widgets/status_toggle.dart';
import 'active_route_screen.dart';
import 'create_route_screen.dart';
import 'direct_ride_screen.dart';
import 'dues_screen.dart';

/// Driver dashboard — Concept C (03-rides-and-driver.png right).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  GoogleMapController? _mapController;
  final LocationService _locationService = LocationService();
  gl.Position? _currentPosition;
  DriverProfile? _profile;
  bool _isOnline = false;
  bool _isTogglingStatus = false;
  bool _hasCenteredOnUser = false;

  // Real today's stats
  bool _statsLoaded = false;
  bool _statsUnavailable = false;
  double _todayEarnings = 0;
  int _todayRoutesCount = 0;
  int _todayPassengersCount = 0;

  // Point-to-Point (Direct) ride requests
  Timer? _directPollTimer;
  List<DirectRide> _availableDirectRides = [];
  bool _isActingOnDirect = false;
  RouteModel? _activeRoute;
  DirectRide? _activeDirectRide;

  @override
  void initState() {
    super.initState();
    _initLocation();
    _loadProfile();
    _loadTodayStats();
    _directPollTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _pollDirectRides(),
    );
  }

  Future<void> _pollDirectRides() async {
    if (!_isOnline || _currentPosition == null) {
      if (_availableDirectRides.isNotEmpty && mounted) {
        setState(() => _availableDirectRides = []);
      }
      return;
    }
    final rides = await DirectRideService.getAvailable(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );
    if (mounted) {
      setState(() => _availableDirectRides = rides);
    }
  }

  Future<void> _acceptDirectRide(DirectRide ride) async {
    setState(() => _isActingOnDirect = true);
    try {
      final accepted = await DirectRideService.accept(ride.id);
      if (!mounted) return;
      if (accepted != null) {
        setState(
          () => _availableDirectRides.removeWhere((r) => r.id == ride.id),
        );
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DriverDirectRideScreen(ride: accepted),
          ),
        );
        _loadTodayStats();
        _pollDirectRides();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ride is no longer available')),
        );
        _pollDirectRides();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not accept ride. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isActingOnDirect = false);
    }
  }

  Future<void> _declineDirectRide(DirectRide ride) async {
    await DirectRideService.decline(ride.id);
    if (mounted) {
      setState(() => _availableDirectRides.removeWhere((r) => r.id == ride.id));
    }
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await DriverService.getProfile();
      if (mounted && profile != null) {
        setState(() {
          _profile = profile;
          _isOnline = profile.isOnline;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadTodayStats() async {
    try {
      final results = await Future.wait([
        RouteService.getMyRoutes(),
        DirectRideService.getMyRides(),
      ]);
      final routes = results[0] as List<RouteModel>;
      final directRides = results[1] as List<DirectRide>;

      final now = DateTime.now();
      bool isSameDay(DateTime? d) =>
          d != null &&
          d.year == now.year &&
          d.month == now.month &&
          d.day == now.day;

      final todayRoutes = routes
          .where(
            (r) =>
                r.status == 'COMPLETED' &&
                isSameDay(r.completedAt ?? r.displayTime),
          )
          .toList();

      final todayDirect = directRides
          .where(
            (d) =>
                d.status == 'COMPLETED' &&
                isSameDay(d.endTime ?? d.requestedTime),
          )
          .toList();

      final routeEarnings =
          todayRoutes.fold<double>(0.0, (s, r) => s + r.earnings);
      final directEarnings = todayDirect.fold<double>(
        0.0,
        (s, d) => s + (d.estimatedFare ?? 0.0),
      );
      final routePassengers = todayRoutes.fold<int>(
        0,
        (s, r) => s + r.occupiedSeats.clamp(0, 10),
      );
      final directPassengers = todayDirect.fold<int>(
        0,
        (s, d) => s + d.passengerCount,
      );

      final activeRoutes =
          routes.where((r) => r.status == 'ACTIVE').toList();
      final activeDirects = directRides
          .where((d) => d.status == 'ACCEPTED' || d.status == 'STARTED')
          .toList();

      if (mounted) {
        setState(() {
          _activeRoute = activeRoutes.isNotEmpty ? activeRoutes.first : null;
          _activeDirectRide =
              activeDirects.isNotEmpty ? activeDirects.first : null;
          _todayEarnings = routeEarnings + directEarnings;
          _todayRoutesCount = todayRoutes.length + todayDirect.length;
          _todayPassengersCount = routePassengers + directPassengers;
          _statsLoaded = true;
          _statsUnavailable = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statsLoaded = true;
          _statsUnavailable = true;
        });
      }
    }
  }

  Future<void> _initLocation() async {
    final position = await _locationService.getCurrentPosition();
    if (position != null && mounted) {
      setState(() => _currentPosition = position);
      _flyToUser(position);
    }
    _locationService.startTracking(
      onPosition: (pos) {
        if (mounted) setState(() => _currentPosition = pos);
      },
    );
  }

  Future<void> _toggleStatus(bool online) async {
    setState(() => _isTogglingStatus = true);
    try {
      final updated = await DriverService.updateStatus(
        online ? 'ONLINE' : 'OFFLINE',
      );
      if (mounted && updated != null) {
        setState(() {
          _profile = updated;
          _isOnline = updated.isOnline;
        });
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        if (msg.toLowerCase().contains('dues')) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Clear platform dues'),
              content: Text(msg),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Later'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DuesScreen()),
                    ).then((_) => _loadProfile());
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: IniatoColors.primaryGreen,
                  ),
                  child: const Text(
                    'Pay Dues',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg.isNotEmpty ? msg : 'Failed to update status'),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isTogglingStatus = false);
    }
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    if (_currentPosition != null && !_hasCenteredOnUser) {
      _flyToUser(_currentPosition!);
    }
  }

  void _flyToUser(gl.Position position) {
    if (_mapController == null) return;
    _hasCenteredOnUser = true;
    _mapController!.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(position.latitude, position.longitude),
        15.0,
      ),
    );
  }

  Future<void> _centerOnUser() async {
    final pos = await _locationService.getCurrentPosition();
    if (pos != null) {
      if (mounted) setState(() => _currentPosition = pos);
      _flyToUser(pos);
    } else if (_currentPosition != null) {
      _flyToUser(_currentPosition!);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location unavailable. Please check permissions.'),
        ),
      );
    }
  }

  void _navigateToCreateRoute() {
    if (_currentPosition == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Waiting for location...')));
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateRouteScreen(
          currentLat: _currentPosition!.latitude,
          currentLng: _currentPosition!.longitude,
          driverId: _profile?.userId,
        ),
      ),
    ).then((_) => _loadTodayStats());
  }

  @override
  void dispose() {
    _directPollTimer?.cancel();
    _locationService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: IniatoColors.background,
      body: Column(
        children: [
          // ─── White Header (03-rides-and-driver.png right) ───
          Container(
            color: Colors.white,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 10,
              16,
              12,
            ),
            child: Row(
              children: [
                const IniatoLogo(height: 36),
                Container(
                  width: 1,
                  height: 22,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  color: IniatoColors.border,
                ),
                const Text('Driver', style: IniatoTypography.cardHeading),
                const Spacer(),
                StatusToggle(
                  isOnline: _isOnline,
                  isLoading: _isTogglingStatus,
                  onChanged: _toggleStatus,
                ),
              ],
            ),
          ),

          // ─── Map + Floating Earnings Card + Bottom Sheet ───
          Expanded(
            child: Stack(
              children: [
                // Map
                Positioned.fill(
                  child: kIsWeb
                      ? const IniatoOrganicMapFallback(
                          showUserMarker: true,
                          autoCount: 3,
                        )
                      : GoogleMap(
                          style: iniatoGoogleMapStyle,
                          initialCameraPosition: CameraPosition(
                            target: _currentPosition != null
                                ? LatLng(
                                    _currentPosition!.latitude,
                                    _currentPosition!.longitude,
                                  )
                                : const LatLng(12.3051, 76.6551),
                            zoom: _currentPosition != null ? 15.0 : 5.0,
                          ),
                          myLocationEnabled: true,
                          myLocationButtonEnabled: false,
                          zoomControlsEnabled: false,
                          mapToolbarEnabled: false,
                          onMapCreated: _onMapCreated,
                        ),
                ),

                // Stacked Floating Top Cards (prevents overlap on any screen size)
                Positioned(
                  top: 14,
                  left: 16,
                  right: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _IniatoEarningsSummaryCard(
                        loaded: _statsLoaded,
                        unavailable: _statsUnavailable,
                        earnings: _todayEarnings,
                        routesCount: _todayRoutesCount,
                        passengersCount: _todayPassengersCount,
                      ),
                      if (_profile?.duesBlocked == true) ...[
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const DuesScreen(),
                              ),
                            ).then((_) => _loadProfile());
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: IniatoColors.softError,
                              borderRadius: BorderRadius.circular(
                                IniatoRadius.card,
                              ),
                              border: Border.all(
                                color: IniatoColors.error,
                                width: 1.2,
                              ),
                              boxShadow: IniatoShadows.floating,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.block_rounded,
                                  color: IniatoColors.error,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Dues ${formatInr(_profile!.duesBalance)} reached limit. Tap to pay & go online.',
                                    style: IniatoTypography.caption.copyWith(
                                      color: IniatoColors.error,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: IniatoColors.error,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (_activeDirectRide != null ||
                          _activeRoute != null) ...[
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () async {
                            if (_activeDirectRide != null) {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DriverDirectRideScreen(
                                    ride: _activeDirectRide!,
                                  ),
                                ),
                              );
                            } else if (_activeRoute != null) {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ActiveRouteScreen(
                                    route: _activeRoute!,
                                    driverId: _profile?.userId,
                                  ),
                                ),
                              );
                            }
                            if (mounted) {
                              _loadTodayStats();
                              _pollDirectRides();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: IniatoColors.primaryGreen,
                              borderRadius: BorderRadius.circular(
                                IniatoRadius.card,
                              ),
                              boxShadow: IniatoShadows.floating,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.navigation_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _activeDirectRide != null
                                        ? 'Active Reserve ride — tap to resume'
                                        : 'Active Pool route — tap to resume',
                                    style: IniatoTypography.caption.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (_isOnline &&
                          _profile?.duesBlocked != true &&
                          _availableDirectRides.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _DirectRideRequestCard(
                          ride: _availableDirectRides.first,
                          isBusy: _isActingOnDirect,
                          onAccept: () =>
                              _acceptDirectRide(_availableDirectRides.first),
                          onDecline: () =>
                              _declineDirectRide(_availableDirectRides.first),
                        ),
                      ],
                    ],
                  ),
                ),

                // Recenter button
                Positioned(
                  right: 16,
                  bottom: 185,
                  child: IniatoMapRecenterButton(onPressed: _centerOnUser),
                ),

                // Bottom Rounded Action Sheet
                Align(
                  alignment: Alignment.bottomCenter,
                  child: IniatoBottomSheet(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ready for your next route?',
                          style: IniatoTypography.screenHeading,
                        ),
                        const SizedBox(height: 16),
                        IniatoButton(
                          label: 'Start new route',
                          icon: Icons.add_rounded,
                          onPressed: _navigateToCreateRoute,
                          height: 56,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IniatoEarningsSummaryCard extends StatelessWidget {
  final bool loaded;
  final bool unavailable;
  final double earnings;
  final int routesCount;
  final int passengersCount;

  const _IniatoEarningsSummaryCard({
    required this.loaded,
    required this.unavailable,
    required this.earnings,
    required this.routesCount,
    required this.passengersCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        boxShadow: IniatoShadows.floating,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.monetization_on_outlined,
                      size: 18,
                      color: IniatoColors.primaryGreen,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        "Today's earnings",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IniatoTypography.caption.copyWith(
                          color: IniatoColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  !loaded
                      ? 'Loading...'
                      : unavailable
                      ? 'Unavailable'
                      : '₹${earnings.toStringAsFixed(0)}',
                  style: unavailable
                      ? IniatoTypography.cardHeading.copyWith(
                          color: IniatoColors.textSecondary,
                        )
                      : IniatoTypography.fareLarge,
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 48,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: IniatoColors.border,
          ),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.route_outlined,
                      size: 17,
                      color: IniatoColors.primaryGreen,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        unavailable
                            ? '— routes'
                            : '$routesCount ${routesCount == 1 ? 'route' : 'routes'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IniatoTypography.body.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.groups_outlined,
                      size: 17,
                      color: IniatoColors.primaryGreen,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        unavailable
                            ? '— passengers'
                            : '$passengersCount ${passengersCount == 1 ? 'passenger' : 'passengers'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IniatoTypography.body.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class _DirectRideRequestCard extends StatelessWidget {
  final DirectRide ride;
  final bool isBusy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const _DirectRideRequestCard({
    required this.ride,
    required this.isBusy,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(color: IniatoColors.brandGreen, width: 1.5),
        boxShadow: IniatoShadows.floating,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: IniatoColors.softOrange,
                  borderRadius: BorderRadius.circular(IniatoRadius.pill),
                ),
                child: Text(
                  'Point-to-point request',
                  style: IniatoTypography.caption.copyWith(
                    color: const Color(0xFFB4690E),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              if (ride.estimatedFare != null)
                Text(
                  '₹${ride.estimatedFare!.toStringAsFixed(0)}',
                  style: IniatoTypography.fare.copyWith(fontSize: 22),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ride.passengerName ?? 'Passenger',
            style: IniatoTypography.cardHeading,
          ),
          const SizedBox(height: 10),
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
                      Text(
                        ride.pickupLocationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IniatoTypography.body.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ride.destinationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IniatoTypography.body.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: IniatoButton(
                  label: 'Decline',
                  outlined: true,
                  color: IniatoColors.textSecondary,
                  height: 46,
                  onPressed: isBusy ? null : onDecline,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: IniatoButton(
                  label: 'Accept',
                  height: 46,
                  isLoading: isBusy,
                  onPressed: onAccept,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
