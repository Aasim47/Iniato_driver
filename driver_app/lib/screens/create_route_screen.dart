import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../config/design_system.dart';
import '../services/route_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import 'active_route_screen.dart';

/// Screen to declare a new route — origin, destination, seats (Concept C).
class CreateRouteScreen extends StatefulWidget {
  final double currentLat;
  final double currentLng;
  final int? driverId;

  const CreateRouteScreen({
    super.key,
    required this.currentLat,
    required this.currentLng,
    this.driverId,
  });

  @override
  State<CreateRouteScreen> createState() => _CreateRouteScreenState();
}

class _CreateRouteScreenState extends State<CreateRouteScreen> {
  final _destinationController = TextEditingController();

  int _totalSeats = 3;
  bool _isLoading = false;
  bool _isSearching = false;

  late final double _originLat = widget.currentLat;
  late final double _originLng = widget.currentLng;
  final String _originLabel = 'Current location';
  double? _destLat;
  double? _destLng;
  String _destLabel = '';

  List<Map<String, dynamic>> _searchResults = [];
  Timer? _debounceTimer;
  int _searchSeq = 0;
  final Map<String, List<Map<String, dynamic>>> _queryCache = {};

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _destinationController.dispose();
    super.dispose();
  }

  void _searchDestination(String query) {
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.length < 3) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    final cacheKey = trimmed.toLowerCase();
    final cached = _queryCache[cacheKey];
    if (cached != null) {
      setState(() {
        _searchResults = cached;
        _isSearching = false;
      });
      return;
    }

    final seq = ++_searchSeq;
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _executeSearchDestination(trimmed, cacheKey, seq);
    });
  }

  Future<void> _executeSearchDestination(
    String query,
    String cacheKey,
    int seq,
  ) async {
    if (!mounted) return;
    setState(() => _isSearching = true);
    try {
      final placesUrl = Uri.parse(
        '${ApiConfig.googlePlacesAutocompleteBase}'
        '?input=${Uri.encodeComponent(query)}'
        '&components=country:in'
        '&location=${widget.currentLat},${widget.currentLng}&radius=50000'
        '&key=${ApiConfig.googleMapsApiKey}',
      );
      final response = await http.get(placesUrl);
      List<Map<String, dynamic>> results = [];

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final predictions = data['predictions'] as List<dynamic>? ?? [];
        results = predictions.map<Map<String, dynamic>>((p) {
          return {'name': p['description'] ?? '', 'placeId': p['place_id']};
        }).toList();
      }

      if (results.isEmpty) {
        final geoUrl = Uri.parse(
          '${ApiConfig.googleGeocodingBase}'
          '?address=${Uri.encodeComponent(query)}'
          '&components=country:IN&key=${ApiConfig.googleMapsApiKey}',
        );
        final geoResp = await http.get(geoUrl);
        if (geoResp.statusCode == 200) {
          final geoData = jsonDecode(geoResp.body) as Map<String, dynamic>;
          final geoList = geoData['results'] as List<dynamic>? ?? [];
          results = geoList.take(5).map<Map<String, dynamic>>((r) {
            final loc = r['geometry']['location'] as Map<String, dynamic>;
            return {
              'name': r['formatted_address'] ?? '',
              'lat': loc['lat'],
              'lng': loc['lng'],
            };
          }).toList();
        }
      }

      if (!mounted || seq != _searchSeq) return;
      if (_queryCache.length > 30) _queryCache.clear();
      _queryCache[cacheKey] = results;
      setState(() => _searchResults = results);
    } catch (_) {}
    if (mounted && seq == _searchSeq) setState(() => _isSearching = false);
  }

  Future<void> _selectDestination(Map<String, dynamic> place) async {
    double? lat = (place['lat'] as num?)?.toDouble();
    double? lng = (place['lng'] as num?)?.toDouble();

    if ((lat == null || lng == null) && place['placeId'] != null) {
      setState(() => _isSearching = true);
      try {
        final detailsUrl = Uri.parse(
          '${ApiConfig.googlePlaceDetailsBase}?place_id=${place['placeId']}'
          '&fields=geometry&key=${ApiConfig.googleMapsApiKey}',
        );
        final resp = await http.get(detailsUrl);
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final loc =
              data['result']?['geometry']?['location'] as Map<String, dynamic>?;
          if (loc != null) {
            lat = (loc['lat'] as num).toDouble();
            lng = (loc['lng'] as num).toDouble();
          }
        }
      } catch (_) {}
      if (mounted) setState(() => _isSearching = false);
    }

    if (lat == null || lng == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not resolve destination coordinates'),
          ),
        );
      }
      return;
    }

    setState(() {
      _destLat = lat;
      _destLng = lng;
      _destLabel = place['name'] as String;
      _destinationController.text = _destLabel;
      _searchResults = [];
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _createRoute() async {
    if (_destLat == null || _destLng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a destination')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final route = await RouteService.createRoute(
        originLat: _originLat,
        originLng: _originLng,
        destinationLat: _destLat!,
        destinationLng: _destLng!,
        totalSeats: _totalSeats,
        originAddress: _originLabel,
        destinationAddress: _destLabel,
      );
      if (!mounted) return;
      if (route != null) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ActiveRouteScreen(route: route, driverId: widget.driverId),
          ),
        );
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to create route')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error connecting to server')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: IniatoColors.textPrimary,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Start new route',
                    style: IniatoTypography.screenHeading,
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Branded Origin -> Destination panel
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: IniatoColors.lightMint,
                        borderRadius: BorderRadius.circular(IniatoRadius.card),
                      ),
                      child: Row(
                        children: [
                          const IniatoRouteIndicator(
                            lineHeight: 34,
                            nodeSize: 13,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _originLabel,
                                        style: IniatoTypography.body.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.my_location_rounded,
                                      size: 18,
                                      color: IniatoColors.primaryGreen,
                                    ),
                                  ],
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: Divider(
                                    height: 1,
                                    color: IniatoColors.border,
                                  ),
                                ),
                                TextField(
                                  controller: _destinationController,
                                  style: IniatoTypography.body,
                                  onChanged: (value) {
                                    if (value != _destLabel &&
                                        (_destLat != null ||
                                            _destLng != null)) {
                                      setState(() {
                                        _destLat = null;
                                        _destLng = null;
                                        _destLabel = '';
                                      });
                                    } else {
                                      setState(() {});
                                    }
                                    _searchDestination(value);
                                  },
                                  decoration: InputDecoration(
                                    hintText: 'Enter route destination',
                                    hintStyle: IniatoTypography.secondary,
                                    isDense: true,
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                    suffixIcon:
                                        _destinationController.text.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 18,
                                              color: IniatoColors.textSecondary,
                                            ),
                                            onPressed: () {
                                              _destinationController.clear();
                                              setState(() {
                                                _destLat = null;
                                                _destLng = null;
                                                _destLabel = '';
                                                _searchResults = [];
                                              });
                                            },
                                          )
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Autocomplete results
                    if (_isSearching)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: IniatoLoadingIndicator(
                            message: 'Searching places...',
                          ),
                        ),
                      )
                    else if (_searchResults.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(
                            IniatoRadius.card,
                          ),
                          border: Border.all(color: IniatoColors.border),
                          boxShadow: IniatoShadows.card,
                        ),
                        child: Column(
                          children: _searchResults.map((place) {
                            return ListTile(
                              leading: const Icon(
                                Icons.location_on_outlined,
                                color: IniatoColors.primaryGreen,
                                size: 20,
                              ),
                              title: Text(
                                place['name'] as String,
                                style: IniatoTypography.body.copyWith(
                                  fontSize: 14,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => _selectDestination(place),
                            );
                          }).toList(),
                        ),
                      ),

                    const SizedBox(height: 28),

                    // Seat capacity selector
                    const Text(
                      'Available seats',
                      style: IniatoTypography.sectionHeading,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Select how many passengers you can carry on this route',
                      style: IniatoTypography.secondary,
                    ),
                    const SizedBox(height: 16),

                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: IniatoColors.lightMint,
                        borderRadius: BorderRadius.circular(IniatoRadius.card),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildSeatButton(Icons.remove_rounded, () {
                                if (_totalSeats > 1) {
                                  setState(() => _totalSeats--);
                                }
                              }),
                              const SizedBox(width: 24),
                              Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: IniatoColors.brandGreen,
                                    width: 1.5,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    '$_totalSeats',
                                    style: IniatoTypography.fareLarge,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 24),
                              _buildSeatButton(Icons.add_rounded, () {
                                if (_totalSeats < 6) {
                                  setState(() => _totalSeats++);
                                }
                              }),
                            ],
                          ),
                          const SizedBox(height: 14),
                          IniatoSeatIndicator(
                            availableSeats: _totalSeats,
                            totalSeats: _totalSeats,
                            showLabel: true,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 32),

                    IniatoButton(
                      label: 'Publish route',
                      trailingIcon: Icons.arrow_forward_rounded,
                      onPressed: _createRoute,
                      isLoading: _isLoading,
                      height: 56,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeatButton(IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: IniatoColors.border, width: 1.5),
          ),
          child: Icon(icon, color: IniatoColors.primaryGreen),
        ),
      ),
    );
  }
}
