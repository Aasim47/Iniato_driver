import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as gl;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import '../config/theme.dart';
import '../models/route_model.dart';
import '../models/ride.dart';
import '../services/location_service.dart';
import '../services/route_service.dart';
import '../services/websocket_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/passenger_card.dart';

/// Live route tracking — shows map, passenger list, and route controls.
class ActiveRouteScreen extends StatefulWidget {
  final RouteModel route;
  final int? driverId;

  const ActiveRouteScreen({super.key, required this.route, this.driverId});

  @override
  State<ActiveRouteScreen> createState() => _ActiveRouteScreenState();
}

class _ActiveRouteScreenState extends State<ActiveRouteScreen> {
  MapboxMap? _mapController;
  final LocationService _locationService = LocationService();
  final WebSocketService _wsService = WebSocketService();
  gl.Position? _currentPosition;
  late RouteModel _route;
  Timer? _locationUpdateTimer;
  Timer? _wsReconnectTimer;
  List<RidePassenger> _passengers = [];
  bool _isStarting = false;
  bool _isCompleting = false;
  bool _rideStarted = false;
  final Set<int> _droppingPassengers = {};

  Map<String, dynamic>? _pendingRequest;
  String? _pendingPickupAddress;
  String? _pendingDropAddress;

  // Drop-off requests from riders
  final List<String> _dropOffRequests = [];

  // Passenger who has requested drop-off (shown as actionable banner)
  RidePassenger? _pendingDropOffPassenger;

  @override
  void initState() {
    super.initState();
    _route = widget.route;
    _initTracking();
    _connectWebSocket();
    _loadPassengers();
  }

  Future<void> _loadPassengers() async {
    if (_route.rideId == null) return;
    final passengers = await RouteService.getRidePassengers(_route.rideId!);
    if (mounted) setState(() => _passengers = passengers);
  }

  Future<void> _initTracking() async {
    final position = await _locationService.getCurrentPosition();
    if (position != null && mounted) setState(() => _currentPosition = position);

    _locationService.startTracking(
      distanceFilter: 20,
      onPosition: (pos) {
        if (mounted) {
          setState(() => _currentPosition = pos);
          _sendLocationUpdate(pos);
        }
      },
    );

    _locationUpdateTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_currentPosition != null) {
        _sendLocationUpdate(_currentPosition!);
        RouteService.updateLocation(
            _route.routeId, _currentPosition!.latitude, _currentPosition!.longitude);
      }
    });
  }

  void _connectWebSocket() {
    _wsService.connect(onConnected: () {
      _wsReconnectTimer?.cancel();
      if (widget.driverId != null) {
        _wsService.subscribeToDriverRequests(widget.driverId!, (data) async {
          if (!mounted) return;
          final type = data['type'] as String?;
          // Handle drop-off requests
          if (type == 'DROP_OFF_REQUESTED') {
            final riderPhone = data['passengerPhone']?.toString()
                ?? data['riderPhone']?.toString();
            final riderId = data['riderId']?.toString()
                ?? data['passengerId']?.toString();

            // Refresh passenger list to get latest data
            await _loadPassengers();

            RidePassenger? match;
            // Match by phone (primary key)
            if (riderPhone != null) {
              match = _passengers.cast<RidePassenger?>().firstWhere(
                (p) => p?.phone == riderPhone,
                orElse: () => null,
              );
            }
            // Fallback: match by user ID
            if (match == null && riderId != null) {
              match = _passengers.cast<RidePassenger?>().firstWhere(
                (p) => p?.passengerId?.toString() == riderId,
                orElse: () => null,
              );
            }
            // Last resort: create a minimal passenger so the banner still shows
            // and the driver can still drop them via the passenger list
            match ??= RidePassenger(
              passengerId: int.tryParse(riderId ?? ''),
              phone: riderPhone,
              name: riderPhone ?? 'Passenger',
              status: 'CONFIRMED',
            );
            setState(() => _pendingDropOffPassenger = match);
          } else {
            _resolveAddressesAndShow(data);
          }
        });

        // Only pop when the ENTIRE ride is cancelled (all passengers left before
        // the ride started). Do NOT pop when a single passenger drops mid-ride.
        _wsService.subscribeToRideCancelled(widget.driverId!, (data) {
          if (!mounted) return;
          // If there are still active passengers this was a single-passenger
          // leave, not a full cancellation — just refresh the list.
          final hasActivePassengers = _passengers.any(
            (p) => p.status != 'DROPPED' && p.status != 'DROPPED_OFF',
          );
          if (hasActivePassengers) {
            _loadPassengers();
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('⚠️ Ride cancelled — all passengers left'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 5),
            ),
          );
          Navigator.pop(context);
        });
      }

      if (_route.rideId != null) {
        _wsService.subscribeToRide(_route.rideId!, (data) {
          if (!mounted) return;
          final type = data['type'] as String?;
          switch (type) {
            case 'PASSENGER_ADDED':
              _loadPassengers();
              break;
            case 'PASSENGER_DROPPED':
              // One passenger dropped off mid-ride — refresh list, stay on screen
              _loadPassengers();
              break;
            case 'RIDE_COMPLETED':
              // All done — pop back to home
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Route completed!')),
              );
              Navigator.pop(context);
              break;
          }
        });
      }
    }, onDisconnected: () {
      // Reconnect with exponential backoff
      _scheduleReconnect();
    });
  }

  void _scheduleReconnect([int delaySeconds = 3]) {
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (mounted) {
        _connectWebSocket();
      }
    });
  }

  Future<void> _resolveAddressesAndShow(Map<String, dynamic> data) async {
    final pickupLat = (data['pickupLat'] as num?)?.toDouble();
    final pickupLng = (data['pickupLng'] as num?)?.toDouble();
    final dropLat = (data['dropLat'] as num?)?.toDouble();
    final dropLng = (data['dropLng'] as num?)?.toDouble();

    String pickupAddr = '${pickupLat?.toStringAsFixed(4)}, ${pickupLng?.toStringAsFixed(4)}';
    String dropAddr = '${dropLat?.toStringAsFixed(4)}, ${dropLng?.toStringAsFixed(4)}';

    if (pickupLat != null && pickupLng != null) {
      pickupAddr = await RouteService.reverseGeocode(pickupLat, pickupLng);
    }
    if (dropLat != null && dropLng != null) {
      dropAddr = await RouteService.reverseGeocode(dropLat, dropLng);
    }

    if (mounted) {
      setState(() {
        _pendingRequest = data;
        _pendingPickupAddress = pickupAddr;
        _pendingDropAddress = dropAddr;
      });
    }
  }

  Future<void> _acceptRiderRequest(Map<String, dynamic> request) async {
    final rideId = int.tryParse(request['rideId']?.toString() ?? '');
    final requestId = int.tryParse(request['requestId']?.toString() ?? '');
    if (rideId == null || requestId == null) return;
    setState(() { _pendingRequest = null; _pendingPickupAddress = null; _pendingDropAddress = null; });
    final success = await RouteService.acceptPassengerRequest(rideId, requestId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success ? 'Rider accepted!' : 'Failed to accept rider')),
      );
      if (success) _loadPassengers();
    }
  }

  Future<void> _startRide() async {
    if (_route.rideId == null) return;
    setState(() => _isStarting = true);
    final success = await RouteService.startRide(_route.rideId!);
    if (mounted) {
      setState(() { _isStarting = false; if (success) _rideStarted = true; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success ? '🚀 Ride started!' : 'Failed to start ride')),
      );
    }
  }

  Future<void> _dropPassenger(RidePassenger passenger) async {
    if (passenger.passengerId == null || _route.rideId == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Drop Off Passenger?'),
        content: Text('Confirm drop off for ${passenger.name ?? "this passenger"}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: DriverTheme.accent),
            child: const Text('Drop Off', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _droppingPassengers.add(passenger.passengerId!));
    final success = await RouteService.dropPassenger(_route.rideId!, passenger.passengerId!);
    if (mounted) {
      setState(() => _droppingPassengers.remove(passenger.passengerId!));
      if (success) _loadPassengers();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success
            ? '${passenger.name ?? "Passenger"} dropped off'
            : 'Failed to drop passenger')),
      );
    }
  }

  void _sendLocationUpdate(gl.Position pos) {
    if (_wsService.isConnected && widget.driverId != null && _route.rideId != null) {
      _wsService.sendLocationUpdate(
        driverId: widget.driverId!,
        latitude: pos.latitude,
        longitude: pos.longitude,
        rideId: _route.rideId!,
      );
    }
  }

  /// Handles the back button.
  /// - Before ride starts: asks to cancel the route (broadcasts ROUTE_CANCELLED to waiting riders).
  /// - After ride starts: pops without cancelling (ride is in progress).
  Future<void> _onBackPressed() async {
    if (_rideStarted) {
      Navigator.pop(context);
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Route?'),
        content: const Text(
          'Leaving now will cancel this route. '
          'Riders waiting to join will be notified.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Stay'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Cancel Route',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      await RouteService.cancelRoute(_route.routeId);
    } catch (_) {
      // Even if the API call fails, let the driver go back
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _completeRoute() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Complete Route?'),
        content: const Text('All passengers should have been dropped off.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: DriverTheme.accent),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _isCompleting = true);
    try {
      final updated = await RouteService.completeRoute(_route.routeId);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (updated != null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Route completed successfully!')),
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error completing route')),
      );
    } finally {
      if (mounted) setState(() => _isCompleting = false);
    }
  }

  Future<void> _confirmCashPayment(RidePassenger passenger) async {
    if (passenger.passengerId == null || _route.rideId == null) return;
    try {
      final success = await RouteService.confirmCashPayment(_route.rideId!, passenger.passengerId!);
      if (mounted && success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cash confirmed for ${passenger.name ?? "passenger"}')),
        );
      }
    } catch (_) {}
  }

  void _onMapCreated(MapboxMap controller) {
    _mapController = controller;
    _mapController?.location.updateSettings(
      LocationComponentSettings(enabled: true, pulsingEnabled: true),
    );
  }

  @override
  void dispose() {
    _locationUpdateTimer?.cancel();
    _wsReconnectTimer?.cancel();
    _locationService.dispose();
    _wsService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBackPressed();
      },
      child: Scaffold(
        body: Stack(
        children: [
          MapWidget(onMapCreated: _onMapCreated),

          // Top bar
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(DriverTheme.radiusMd),
                boxShadow: DriverTheme.cardShadow,
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _onBackPressed,
                    child: const Icon(Icons.arrow_back, color: DriverTheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Route #${_route.routeId}',
                            style: DriverTheme.body.copyWith(fontWeight: FontWeight.w600)),
                        Text('${_route.occupiedSeats}/${_route.totalSeats} passengers',
                            style: DriverTheme.caption.copyWith(fontSize: 12)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (_rideStarted ? DriverTheme.accent : DriverTheme.online)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8, height: 8,
                          decoration: BoxDecoration(
                            color: _rideStarted ? DriverTheme.accent : DriverTheme.online,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(_rideStarted ? 'IN RIDE' : 'LIVE',
                            style: TextStyle(
                              color: _rideStarted ? DriverTheme.accent : DriverTheme.online,
                              fontWeight: FontWeight.w700, fontSize: 12,
                            )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Incoming rider request banner
          if (_pendingRequest != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 80,
              left: 16, right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: DriverTheme.cardShadow,
                  border: Border.all(color: DriverTheme.accent, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      Icon(Icons.person_add, color: DriverTheme.accent, size: 20),
                      const SizedBox(width: 8),
                      Text('New Rider Request',
                          style: DriverTheme.body.copyWith(
                              fontWeight: FontWeight.w700, color: DriverTheme.accent)),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Icon(Icons.trip_origin, size: 14, color: DriverTheme.online),
                      const SizedBox(width: 6),
                      Expanded(child: Text(_pendingPickupAddress ?? '...',
                          style: DriverTheme.caption, maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      Icon(Icons.location_on, size: 14, color: DriverTheme.offline),
                      const SizedBox(width: 6),
                      Expanded(child: Text(_pendingDropAddress ?? '...',
                          style: DriverTheme.caption, maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(() {
                            _pendingRequest = null;
                            _pendingPickupAddress = null;
                            _pendingDropAddress = null;
                          }),
                          style: OutlinedButton.styleFrom(
                              foregroundColor: DriverTheme.textSecondary,
                              side: BorderSide(color: Colors.grey.shade300)),
                          child: const Text('Dismiss'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _acceptRiderRequest(_pendingRequest!),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: DriverTheme.accent,
                              foregroundColor: Colors.white),
                          child: const Text('Accept'),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),

          // Drop-off request banner
          if (_pendingDropOffPassenger != null)
            Positioned(
              top: MediaQuery.of(context).padding.top +
                  (_pendingRequest != null ? 240 : 80),
              left: 16, right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: DriverTheme.cardShadow,
                  border: Border.all(color: DriverTheme.online, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      Icon(Icons.where_to_vote, color: DriverTheme.online, size: 20),
                      const SizedBox(width: 8),
                      Text('Drop-off Requested',
                          style: DriverTheme.body.copyWith(
                              fontWeight: FontWeight.w700,
                              color: DriverTheme.online)),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Icon(Icons.person, size: 14, color: DriverTheme.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        _pendingDropOffPassenger!.name ?? 'Passenger',
                        style: DriverTheme.body.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ]),
                    if (_pendingDropOffPassenger!.dropLocation != null) ...[
                      const SizedBox(height: 4),
                      Row(children: [
                        Icon(Icons.location_on, size: 14, color: DriverTheme.offline),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _pendingDropOffPassenger!.dropLocation!,
                            style: DriverTheme.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ]),
                    ],
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(
                              () => _pendingDropOffPassenger = null),
                          style: OutlinedButton.styleFrom(
                              foregroundColor: DriverTheme.textSecondary,
                              side: BorderSide(color: Colors.grey.shade300)),
                          child: const Text('Later'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            final p = _pendingDropOffPassenger!;
                            setState(() => _pendingDropOffPassenger = null);
                            _dropPassenger(p);
                          },
                          icon: const Icon(Icons.where_to_vote, size: 18),
                          label: const Text('Drop Off'),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: DriverTheme.online,
                              foregroundColor: Colors.white),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),

          // Bottom panel
          DraggableScrollableSheet(
            initialChildSize: 0.30,
            minChildSize: 0.15,
            maxChildSize: 0.70,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 20, offset: const Offset(0, -4)),
                  ],
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  children: [
                    Center(
                      child: Container(
                        width: 40, height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(children: [
                      Icon(Icons.route, color: DriverTheme.accent, size: 20),
                      const SizedBox(width: 8),
                      Text('Active Route',
                          style: DriverTheme.subheading.copyWith(fontSize: 16)),
                      const Spacer(),
                      Text('${_route.availableSeats} seats left',
                          style: DriverTheme.caption),
                    ]),
                    const SizedBox(height: 16),

                    if (_passengers.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: DriverTheme.accent.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(children: [
                          Icon(Icons.people_outline,
                              color: DriverTheme.textSecondary, size: 36),
                          const SizedBox(height: 8),
                          Text('No passengers yet', style: DriverTheme.caption),
                          const SizedBox(height: 4),
                          Text('Riders nearby will be matched to your route',
                              style: DriverTheme.caption.copyWith(fontSize: 12),
                              textAlign: TextAlign.center),
                        ]),
                      )
                    else
                      ..._passengers.map((p) => PassengerCard(
                            name: p.name,
                            phone: p.phone,
                            pickupLocation: p.pickupLocation,
                            dropLocation: p.dropLocation,
                            status: p.status,
                            onDropPassenger: p.status == 'CONFIRMED'
                                ? () => _dropPassenger(p) : null,
                            onConfirmCash: p.status != 'DROPPED'
                                ? () => _confirmCashPayment(p) : null,
                          )),
                    const SizedBox(height: 20),

                    // Start Ride button (shown before ride starts)
                    if (!_rideStarted) ...[
                      IniatoButton(
                        label: 'Start Ride',
                        onPressed: _passengers.isEmpty ? null : _startRide,
                        isLoading: _isStarting,
                        icon: Icons.play_arrow,
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Complete Route button (shown after ride starts)
                    if (_rideStarted)
                      IniatoButton(
                        label: 'Complete Route',
                        onPressed: _completeRoute,
                        isLoading: _isCompleting,
                        icon: Icons.check_circle,
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    ), // Scaffold
    ); // PopScope
  }
}
