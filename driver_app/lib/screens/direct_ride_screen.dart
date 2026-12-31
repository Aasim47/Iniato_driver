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
import '../models/direct_ride.dart';
import '../services/direct_ride_service.dart';
import '../services/location_service.dart';
import '../services/websocket_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import '../widgets/payment_collect_sheet.dart';

/// Driver Point-to-Point (Direct) Ride execution screen.
class DriverDirectRideScreen extends StatefulWidget {
  final DirectRide ride;

  const DriverDirectRideScreen({super.key, required this.ride});

  @override
  State<DriverDirectRideScreen> createState() => _DriverDirectRideScreenState();
}

class _DriverDirectRideScreenState extends State<DriverDirectRideScreen> {
  late DirectRide _ride;
  GoogleMapController? _mapController;
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
  final LocationService _locationService = LocationService();
  final WebSocketService _wsService = WebSocketService();
  gl.Position? _currentPosition;
  Timer? _locationTimer;
  Timer? _wsReconnectTimer;
  bool _isBusy = false;
  bool _markedArrived = false;

  Future<void> _openNavigation(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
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
    final ok = await DirectRideService.markArrived(_ride.id);
    if (!mounted) return;
    if (ok) {
      setState(() => _markedArrived = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rider notified that you have arrived'),
          backgroundColor: IniatoColors.primaryGreen,
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _ride = widget.ride;
    _markers
      ..add(
        Marker(
          markerId: const MarkerId('pickup'),
          position: LatLng(_ride.pickupLat, _ride.pickupLng),
          infoWindow: InfoWindow(title: _ride.pickupLocationName),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
        ),
      )
      ..add(
        Marker(
          markerId: const MarkerId('destination'),
          position: LatLng(_ride.destinationLat, _ride.destinationLng),
          infoWindow: InfoWindow(title: _ride.destinationName),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
        ),
      );
    _initLiveTracking();
    _connectWebSocket();
  }

  Future<void> _initLiveTracking() async {
    final pos = await _locationService.getCurrentPosition();
    if (pos != null && mounted) {
      _currentPosition = pos;
      _sendDirectLocation(pos);
    }

    _locationService.startTracking(
      distanceFilter: 10,
      onPosition: (p) {
        if (!mounted) return;
        _currentPosition = p;
        _sendDirectLocation(p);
      },
    );

    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_currentPosition != null) {
        _sendDirectLocation(_currentPosition!);
      }
    });
  }

  void _connectWebSocket() {
    _wsService.connect(
      onConnected: () {
        _wsReconnectTimer?.cancel();
        if (_currentPosition != null) {
          _sendDirectLocation(_currentPosition!);
        }
        _wsService.subscribeToDirectRide(
          _ride.id,
          onPassengerLocation: (data) {
            if (!mounted) return;
            final lat = (data['latitude'] as num?)?.toDouble();
            final lng = (data['longitude'] as num?)?.toDouble();
            if (lat == null || lng == null || (lat == 0 && lng == 0)) return;
            final markerId = const MarkerId('rider_live');
            setState(() {
              _markers.removeWhere((m) => m.markerId == markerId);
              _markers.add(
                Marker(
                  markerId: markerId,
                  position: LatLng(lat, lng),
                  infoWindow: InfoWindow(
                    title: _ride.passengerName ?? 'Rider (live)',
                  ),
                  icon: BitmapDescriptor.defaultMarkerWithHue(
                    BitmapDescriptor.hueViolet,
                  ),
                ),
              );
            });
          },
          onCancelled: (_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Ride was cancelled by the rider'),
                backgroundColor: Colors.red,
              ),
            );
            Navigator.pop(context, false);
          },
        );
      },
      onDisconnected: () {
        _wsReconnectTimer?.cancel();
        _wsReconnectTimer = Timer(const Duration(seconds: 4), () {
          if (mounted) _connectWebSocket();
        });
      },
    );
  }

  void _sendDirectLocation(gl.Position pos) {
    if (_wsService.isConnected) {
      _wsService.sendDirectRideLocationUpdate(
        driverId: _ride.driverId,
        latitude: pos.latitude,
        longitude: pos.longitude,
        rideId: _ride.id,
      );
    }
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _wsReconnectTimer?.cancel();
    _locationService.dispose();
    _wsService.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    _drawRoutePolyline();
  }

  Future<void> _drawRoutePolyline() async {
    List<LatLng> points = [];
    try {
      final url = Uri.parse(
        '${ApiConfig.googleDirectionsBase}'
        '?origin=${_ride.pickupLat},${_ride.pickupLng}'
        '&destination=${_ride.destinationLat},${_ride.destinationLng}'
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
        LatLng(_ride.pickupLat, _ride.pickupLng),
        LatLng(_ride.destinationLat, _ride.destinationLng),
      ];
    }

    if (!mounted) return;
    setState(() {
      _polylines
        ..clear()
        ..add(
          Polyline(
            polylineId: const PolylineId('direct_route'),
            points: points,
            color: IniatoColors.primaryGreen,
            width: 5,
          ),
        );
    });

    if (_mapController != null && points.isNotEmpty) {
      final lats = points.map((p) => p.latitude).toList();
      final lngs = points.map((p) => p.longitude).toList();
      await _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(lats.reduce(min), lngs.reduce(min)),
            northeast: LatLng(lats.reduce(max), lngs.reduce(max)),
          ),
          70,
        ),
      );
    }
  }

  Future<void> _startRide() async {
    setState(() => _isBusy = true);
    try {
      final updated = await DirectRideService.start(_ride.id);
      if (mounted && updated != null) {
        setState(() => _ride = updated);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to start ride')));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _completeRide() async {
    setState(() => _isBusy = true);
    try {
      final updated = await DirectRideService.complete(_ride.id);
      if (!mounted) return;
      if (updated != null) {
        setState(() => _ride = updated);
        final fare = updated.estimatedFare ?? 0.0;
        if (fare > 0) {
          await PaymentCollectSheet.show(
            context,
            amount: fare,
            convenienceFee: updated.convenienceFee,
            title: 'Collect payment',
            subtitle: updated.passengerName ?? 'Point-to-point ride',
            note: 'Iniato Direct Ride #${updated.id}',
            driverName: updated.driverName,
            upiId: updated.driverUpiId,
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Point-to-point ride completed!'),
              backgroundColor: IniatoColors.primaryGreen,
            ),
          );
        }
        if (mounted) Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to complete ride')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to complete ride')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _cancelRide() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Ride?'),
        content: const Text(
          'Are you sure you want to cancel this direct ride?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Ride'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Cancel Ride',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isBusy = true);
    final ok = await DirectRideService.cancel(_ride.id);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (ok) {
      Navigator.pop(context, false);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not cancel ride')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isStarted = _ride.status == 'STARTED';

    return Scaffold(
      backgroundColor: IniatoColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: kIsWeb
                ? const IniatoOrganicMapFallback(
                    showUserMarker: false,
                    showRouteLine: true,
                    autoCount: 1,
                  )
                : GoogleMap(
                    style: iniatoGoogleMapStyle,
                    initialCameraPosition: CameraPosition(
                      target: LatLng(_ride.pickupLat, _ride.pickupLng),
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
          ),

          Positioned(
            top: MediaQuery.paddingOf(context).top + 10,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(IniatoRadius.card),
                boxShadow: IniatoShadows.floating,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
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
                  const Expanded(
                    child: Text(
                      'Point-to-point ride',
                      style: IniatoTypography.cardHeading,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: IniatoColors.softMint,
                      borderRadius: BorderRadius.circular(IniatoRadius.pill),
                    ),
                    child: Text(
                      isStarted ? 'IN RIDE' : 'ACCEPTED',
                      style: IniatoTypography.caption.copyWith(
                        color: IniatoColors.primaryGreen,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          Align(
            alignment: Alignment.bottomCenter,
            child: IniatoBottomSheet(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                MediaQuery.paddingOf(context).bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _ride.passengerName ?? 'Passenger',
                    style: IniatoTypography.screenHeading,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: IniatoColors.lightMint,
                      borderRadius: BorderRadius.circular(IniatoRadius.button),
                    ),
                    child: Row(
                      children: [
                        const IniatoRouteIndicator(
                          lineHeight: 22,
                          nodeSize: 12,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _ride.pickupLocationName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: IniatoTypography.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _ride.destinationName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: IniatoTypography.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_ride.estimatedFare != null) ...[
                    const SizedBox(height: 12),
                    IniatoFareCard(
                      label: 'Collect fare (UPI QR / Cash)',
                      amountText: formatInr(_ride.estimatedFare!),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => isStarted
                              ? _openNavigation(
                                  _ride.destinationLat,
                                  _ride.destinationLng,
                                )
                              : _openNavigation(
                                  _ride.pickupLat,
                                  _ride.pickupLng,
                                ),
                          icon: const Icon(Icons.navigation_rounded, size: 18),
                          label: Text(
                            isStarted ? 'Nav to drop' : 'Nav to pickup',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: IniatoColors.primaryGreen,
                            side: const BorderSide(
                              color: IniatoColors.primaryGreen,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                        ),
                      ),
                      if (!isStarted) ...[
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
                              padding: const EdgeInsets.symmetric(vertical: 11),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!isStarted) ...[
                    Row(
                      children: [
                        Expanded(
                          child: IniatoButton(
                            label: 'Cancel',
                            outlined: true,
                            color: IniatoColors.error,
                            onPressed: _isBusy ? null : _cancelRide,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: IniatoButton(
                            label: 'Start ride',
                            icon: Icons.play_arrow_rounded,
                            isLoading: _isBusy,
                            onPressed: _startRide,
                          ),
                        ),
                      ],
                    ),
                  ] else
                    IniatoButton(
                      label: 'Complete ride',
                      icon: Icons.check_circle_outline_rounded,
                      isLoading: _isBusy,
                      onPressed: _completeRide,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
