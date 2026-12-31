import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as gl;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../config/api_config.dart';
import '../config/design_system.dart';
import '../config/map_style.dart';
import '../config/theme.dart';
import '../models/route_model.dart';
import '../models/ride.dart';
import '../services/driver_service.dart';
import '../services/location_service.dart';
import '../services/route_service.dart';
import '../services/websocket_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import '../widgets/passenger_card.dart';
import '../widgets/payment_collect_sheet.dart';

/// Live route tracking — shows map, passenger list, and route controls.
class ActiveRouteScreen extends StatefulWidget {
  final RouteModel route;
  final int? driverId;

  const ActiveRouteScreen({super.key, required this.route, this.driverId});

  @override
  State<ActiveRouteScreen> createState() => _ActiveRouteScreenState();
}

class _ActiveRouteScreenState extends State<ActiveRouteScreen> {
  GoogleMapController? _mapController;
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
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
  bool _routeDrawn = false;
  bool _markedArrived = false;

  Future<void> _openNavigation() async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${_route.destinationLat},${_route.destinationLng}&travelmode=driving',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps')),
      );
    }
  }

  Future<void> _markArrived() async {
    if (_route.rideId == null) return;
    final ok = await RouteService.markArrived(_route.rideId!);
    if (!mounted) return;
    if (ok) {
      setState(() => _markedArrived = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Waiting riders notified of your arrival'),
          backgroundColor: IniatoColors.primaryGreen,
        ),
      );
    }
  }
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
    _rideStarted = _route.rideStatus == 'STARTED';
    _initTracking();
    _connectWebSocket();
    _loadPassengers();
    _drawRoutePolyline();
  }

  Future<void> _loadPassengers() async {
    if (_route.rideId == null) return;
    final passengers = await RouteService.getRidePassengers(_route.rideId!);
    if (mounted) setState(() => _passengers = passengers);
  }

  Future<void> _initTracking() async {
    final position = await _locationService.getCurrentPosition();
    if (position != null && mounted) {
      setState(() => _currentPosition = position);
      _sendLocationUpdate(position);
    }

    _locationService.startTracking(
      distanceFilter: 10,
      onPosition: (pos) {
        if (mounted) {
          setState(() => _currentPosition = pos);
          _sendLocationUpdate(pos);
        }
      },
    );

    _locationUpdateTimer?.cancel();
    _locationUpdateTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_currentPosition != null) {
        if (_wsService.isConnected) {
          _sendLocationUpdate(_currentPosition!);
        } else {
          // Only fall back to REST when the WebSocket is disconnected.
          RouteService.updateLocation(
            _route.routeId,
            _currentPosition!.latitude,
            _currentPosition!.longitude,
          );
        }
      }
    });
  }

  void _connectWebSocket() {
    _wsService.connect(
      onConnected: () {
        _wsReconnectTimer?.cancel();
        if (widget.driverId != null) {
          _wsService.subscribeToDriverRequests(widget.driverId!, (data) async {
            if (!mounted) return;
            final type = data['type'] as String?;
            // Handle drop-off requests
            if (type == 'DROP_OFF_REQUESTED') {
              final riderPhone =
                  data['passengerPhone']?.toString() ??
                  data['riderPhone']?.toString();
              final riderId =
                  data['riderId']?.toString() ??
                  data['passengerId']?.toString();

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
            } else if (type == 'REQUEST_CANCELLED') {
              final cancelledReqId = data['requestId']?.toString();
              if (cancelledReqId != null &&
                  _pendingRequest?['requestId']?.toString() ==
                      cancelledReqId) {
                setState(() {
                  _pendingRequest = null;
                  _pendingPickupAddress = null;
                  _pendingDropAddress = null;
                });
              }
              _loadPassengers();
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
          // Immediately push current position when socket connects so waiting
          // riders don't have to wait for the next GPS tick.
          if (_currentPosition != null) {
            _sendLocationUpdate(_currentPosition!);
          }
          _wsService.subscribeToPassengerLocations(_route.rideId!, (data) {
            if (!mounted) return;
            final pId = data['passengerId']?.toString() ?? 'rider';
            final lat = (data['latitude'] as num?)?.toDouble();
            final lng = (data['longitude'] as num?)?.toDouble();
            if (lat == null || lng == null || (lat == 0 && lng == 0)) return;
            final markerId = MarkerId('passenger_$pId');
            setState(() {
              _markers.removeWhere((m) => m.markerId == markerId);
              _markers.add(
                Marker(
                  markerId: markerId,
                  position: LatLng(lat, lng),
                  infoWindow: const InfoWindow(title: 'Rider (live)'),
                  icon: BitmapDescriptor.defaultMarkerWithHue(
                    BitmapDescriptor.hueViolet,
                  ),
                ),
              );
            });
          });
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
      },
      onDisconnected: () {
        // Reconnect with exponential backoff
        _scheduleReconnect();
      },
    );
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

    final pickupAddrText = (pickupLat != null && pickupLng != null)
        ? '${pickupLat.toStringAsFixed(4)}, ${pickupLng.toStringAsFixed(4)}'
        : 'Pickup location';
    final dropAddrText = (dropLat != null && dropLng != null)
        ? '${dropLat.toStringAsFixed(4)}, ${dropLng.toStringAsFixed(4)}'
        : 'Drop location';
    String pickupAddr = pickupAddrText;
    String dropAddr = dropAddrText;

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
    final success = await RouteService.acceptPassengerRequest(
      rideId,
      requestId,
    );
    if (mounted) {
      if (success) {
        setState(() {
          _pendingRequest = null;
          _pendingPickupAddress = null;
          _pendingDropAddress = null;
        });
        _loadPassengers();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'Rider accepted!' : 'Failed to accept rider'),
        ),
      );
    }
  }

  Future<void> _startRide() async {
    if (_route.rideId == null) return;
    setState(() => _isStarting = true);
    final success = await RouteService.startRide(_route.rideId!);
    if (mounted) {
      setState(() {
        _isStarting = false;
        if (success) _rideStarted = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? '🚀 Ride started!' : 'Failed to start ride'),
        ),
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
        content: Text(
          'Confirm drop off for ${passenger.name ?? "this passenger"}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: DriverTheme.accent,
            ),
            child: const Text(
              'Drop Off',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _droppingPassengers.add(passenger.passengerId!));
    final success = await RouteService.dropPassenger(
      _route.rideId!,
      passenger.passengerId!,
    );
    if (mounted) {
      setState(() => _droppingPassengers.remove(passenger.passengerId!));
      if (success) _loadPassengers();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? '${passenger.name ?? "Passenger"} dropped off'
                : 'Failed to drop passenger',
          ),
        ),
      );
    }
  }

  void _sendLocationUpdate(gl.Position pos) {
    if (_wsService.isConnected && _route.rideId != null) {
      _wsService.sendLocationUpdate(
        driverId: widget.driverId ?? 0,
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
            child: const Text(
              'Cancel Route',
              style: TextStyle(color: Colors.white),
            ),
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
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: DriverTheme.accent,
            ),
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Error completing route')));
    } finally {
      if (mounted) setState(() => _isCompleting = false);
    }
  }

  Future<void> _confirmCashPayment(RidePassenger passenger) async {
    if (passenger.passengerId == null || _route.rideId == null) return;
    final profile = await DriverService.getProfile();
    if (!mounted) return;
    final fare = passenger.fareShare ?? 0.0;
    final paid = await PaymentCollectSheet.show(
      context,
      amount: fare,
      title: 'Collect payment',
      subtitle: passenger.name ?? passenger.phone ?? 'Passenger',
      note: 'Iniato Ride #${_route.rideId}',
      driverName: profile?.fullName,
      upiId: profile?.upiId,
      onConfirmCash: () => RouteService.confirmCashPayment(
        _route.rideId!,
        passenger.passengerId!,
      ),
    );
    if (mounted && paid == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Payment confirmed for ${passenger.name ?? "passenger"}',
          ),
          backgroundColor: IniatoColors.primaryGreen,
        ),
      );
    }
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    setState(() {
      _markers
        ..clear()
        ..add(
          Marker(
            markerId: const MarkerId('origin'),
            position: LatLng(_route.originLat, _route.originLng),
            infoWindow: InfoWindow(title: _route.originAddress ?? 'Origin'),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueGreen,
            ),
          ),
        )
        ..add(
          Marker(
            markerId: const MarkerId('destination'),
            position: LatLng(_route.destinationLat, _route.destinationLng),
            infoWindow: InfoWindow(
              title: _route.destinationAddress ?? 'Destination',
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueOrange,
            ),
          ),
        );
    });
    _drawRoutePolyline();
  }

  Future<void> _drawRoutePolyline() async {
    if (_routeDrawn) return;
    _routeDrawn = true;
    List<LatLng> points = [];
    try {
      final url = Uri.parse(
        '${ApiConfig.googleDirectionsBase}'
        '?origin=${_route.originLat},${_route.originLng}'
        '&destination=${_route.destinationLat},${_route.destinationLng}'
        '&mode=driving&key=${ApiConfig.googleMapsApiKey}',
      );
      final resp = await http.get(url);
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final routes = json['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final encoded =
              routes[0]['overview_polyline']?['points'] as String? ?? '';
          if (encoded.isNotEmpty) {
            points = decodeGooglePolyline(encoded);
          }
        }
      }
    } catch (_) {}

    if (points.isEmpty) {
      points = [
        LatLng(_route.originLat, _route.originLng),
        LatLng(_route.destinationLat, _route.destinationLng),
      ];
    }

    if (!mounted) return;
    setState(() {
      _polylines
        ..clear()
        ..add(
          Polyline(
            polylineId: const PolylineId('route'),
            points: points,
            color: IniatoColors.brandGreen,
            width: 5,
          ),
        );
    });

    if (_mapController != null && points.isNotEmpty) {
      final lats = points.map((p) => p.latitude).toList();
      final lngs = points.map((p) => p.longitude).toList();
      final bounds = LatLngBounds(
        southwest: LatLng(lats.reduce(min), lngs.reduce(min)),
        northeast: LatLng(lats.reduce(max), lngs.reduce(max)),
      );
      await _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(bounds, 70),
      );
    }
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
        backgroundColor: IniatoColors.background,
        body: Stack(
          children: [
            kIsWeb
                ? const IniatoOrganicMapFallback(
                    showUserMarker: false,
                    showRouteLine: true,
                    autoCount: 1,
                  )
                : GoogleMap(
                    style: iniatoGoogleMapStyle,
                    initialCameraPosition: CameraPosition(
                      target: LatLng(_route.originLat, _route.originLng),
                      zoom: 14.0,
                    ),
                    myLocationEnabled: true,
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                    mapToolbarEnabled: false,
                    markers: _markers,
                    polylines: _polylines,
                    onMapCreated: _onMapCreated,
                  ),

            // Top bar
            Positioned(
              top: MediaQuery.paddingOf(context).top + 10,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(IniatoRadius.card),
                  boxShadow: IniatoShadows.floating,
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _onBackPressed,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: IniatoColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _route.destinationAddress ??
                                'Route #${_route.routeId}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: IniatoTypography.cardHeading,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_route.occupiedSeats}/${_route.totalSeats} seats occupied',
                            style: IniatoTypography.caption,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: IniatoColors.softMint,
                        borderRadius: BorderRadius.circular(IniatoRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: IniatoColors.primaryGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _rideStarted ? 'IN RIDE' : 'LIVE',
                            style: IniatoTypography.caption.copyWith(
                              color: IniatoColors.primaryGreen,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Incoming rider request card
            if (_pendingRequest != null)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 86,
                left: 16,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(IniatoRadius.card),
                    boxShadow: IniatoShadows.floating,
                    border: Border.all(
                      color: IniatoColors.brandGreen,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: IniatoColors.softMint,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.person_add_alt_1_rounded,
                              color: IniatoColors.primaryGreen,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'New passenger request',
                              style: IniatoTypography.cardHeading,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: IniatoColors.lightMint,
                          borderRadius: BorderRadius.circular(IniatoRadius.sm),
                        ),
                        child: Row(
                          children: [
                            const IniatoRouteIndicator(
                              lineHeight: 18,
                              nodeSize: 11,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _pendingPickupAddress ?? '...',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: IniatoTypography.body.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _pendingDropAddress ?? '...',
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
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: IniatoButton(
                              label: 'Decline',
                              outlined: true,
                              color: IniatoColors.textSecondary,
                              height: 46,
                              onPressed: () => setState(() {
                                _pendingRequest = null;
                                _pendingPickupAddress = null;
                                _pendingDropAddress = null;
                              }),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: IniatoButton(
                              label: 'Accept',
                              height: 46,
                              onPressed: () =>
                                  _acceptRiderRequest(_pendingRequest!),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // Drop-off request banner
            if (_pendingDropOffPassenger != null)
              Positioned(
                top:
                    MediaQuery.paddingOf(context).top +
                    (_pendingRequest != null ? 265 : 86),
                left: 16,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(IniatoRadius.card),
                    boxShadow: IniatoShadows.floating,
                    border: Border.all(
                      color: IniatoColors.brandOrange,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: IniatoColors.softOrange,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.where_to_vote_outlined,
                              color: IniatoColors.brandOrange,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Drop-off requested',
                                  style: IniatoTypography.cardHeading,
                                ),
                                Text(
                                  _pendingDropOffPassenger!.name ?? 'Passenger',
                                  style: IniatoTypography.secondary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (_pendingDropOffPassenger!.dropLocation != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _pendingDropOffPassenger!.dropLocation!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: IniatoTypography.caption,
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: IniatoButton(
                              label: 'Later',
                              outlined: true,
                              color: IniatoColors.textSecondary,
                              height: 46,
                              onPressed: () => setState(
                                () => _pendingDropOffPassenger = null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: IniatoButton(
                              label: 'Drop off',
                              height: 46,
                              onPressed: () {
                                final p = _pendingDropOffPassenger!;
                                setState(() => _pendingDropOffPassenger = null);
                                _dropPassenger(p);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // Bottom panel
            DraggableScrollableSheet(
              initialChildSize: 0.36,
              minChildSize: 0.22,
              maxChildSize: 0.75,
              builder: (context, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(IniatoRadius.sheet),
                    ),
                    boxShadow: IniatoShadows.sheet,
                  ),
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: IniatoColors.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Active route',
                              style: IniatoTypography.sectionHeading,
                            ),
                          ),
                          IniatoSeatIndicator(
                            availableSeats: _route.availableSeats,
                            totalSeats: _route.totalSeats,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      if (_passengers.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: IniatoColors.lightMint,
                            borderRadius: BorderRadius.circular(
                              IniatoRadius.card,
                            ),
                          ),
                          child: const Column(
                            children: [
                              Icon(
                                Icons.people_outline_rounded,
                                color: IniatoColors.primaryGreen,
                                size: 34,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'No passengers yet',
                                style: IniatoTypography.cardHeading,
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Riders along your route will appear here.',
                                style: IniatoTypography.secondary,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        )
                      else
                        ..._passengers.map(
                          (p) => PassengerCard(
                            name: p.name,
                            phone: p.phone,
                            pickupLocation: p.pickupLocation,
                            dropLocation: p.dropLocation,
                            status: p.status,
                            onDropPassenger: p.status == 'CONFIRMED'
                                ? () => _dropPassenger(p)
                                : null,
                            onConfirmCash: p.status != 'DROPPED'
                                ? () => _confirmCashPayment(p)
                                : null,
                          ),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openNavigation,
                              icon: const Icon(
                                Icons.navigation_rounded,
                                size: 18,
                              ),
                              label: const Text('Navigate'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: IniatoColors.primaryGreen,
                                side: const BorderSide(
                                  color: IniatoColors.primaryGreen,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                ),
                              ),
                            ),
                          ),
                          if (!_rideStarted && _route.rideId != null) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _markedArrived ? null : _markArrived,
                                icon: Icon(
                                  _markedArrived
                                      ? Icons.check_circle_rounded
                                      : Icons.where_to_vote_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  _markedArrived ? 'Notified' : "I've arrived",
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: IniatoColors.brandOrange,
                                  side: const BorderSide(
                                    color: IniatoColors.brandOrange,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (!_rideStarted) ...[
                        IniatoButton(
                          label: 'Start ride',
                          icon: Icons.play_arrow_rounded,
                          onPressed: _startRide,
                          isLoading: _isStarting,
                          height: 54,
                        ),
                      ] else
                        IniatoButton(
                          label: 'Complete route',
                          icon: Icons.check_circle_outline_rounded,
                          onPressed: _completeRoute,
                          isLoading: _isCompleting,
                          height: 54,
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
