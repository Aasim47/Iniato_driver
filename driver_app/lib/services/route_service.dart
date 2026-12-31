import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/ride.dart';
import '../models/route_model.dart';
import 'api_service.dart';

/// Manages route CRUD and payment confirmations for the driver.
class RouteService {
  /// Declare a new route.
  static Future<RouteModel?> createRoute({
    required double originLat,
    required double originLng,
    required double destinationLat,
    required double destinationLng,
    required int totalSeats,
    String originAddress = '',
    String destinationAddress = '',
  }) async {
    final response = await ApiService.post(
      ApiConfig.createRoute,
      body: {
        'originLat': originLat,
        'originLng': originLng,
        'destinationLat': destinationLat,
        'destinationLng': destinationLng,
        'totalSeats': totalSeats,
        'originAddress': originAddress,
        'destinationAddress': destinationAddress,
      },
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return RouteModel.fromJson(jsonDecode(response.body));
    }
    return null;
  }

  /// Fetch all routes for the current driver.
  static Future<List<RouteModel>> getMyRoutes() async {
    try {
      final response = await ApiService.get(ApiConfig.myRoutes);
      if (response.statusCode == 200) {
        final List data = jsonDecode(response.body);
        return data.map((e) => RouteModel.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Cancel a route (before ride starts).
  static Future<bool> cancelRoute(int routeId) async {
    try {
      final response = await ApiService.delete('/api/routes/$routeId/cancel');
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  /// Complete a route.
  static Future<RouteModel?> completeRoute(int routeId) async {
    try {
      final response = await ApiService.patch('/api/routes/$routeId/complete');
      if (response.statusCode == 200) {
        return RouteModel.fromJson(jsonDecode(response.body));
      }
    } catch (_) {}
    return null;
  }

  /// Get passengers for an active ride.
  static Future<List<RidePassenger>> getRidePassengers(int rideId) async {
    try {
      final response = await ApiService.get('/api/rides/$rideId/passengers');
      if (response.statusCode == 200) {
        final List data = jsonDecode(response.body);
        return data.map((e) => RidePassenger.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Accept a passenger's ride request.
  static Future<bool> acceptPassengerRequest(int rideId, int requestId) async {
    try {
      final response = await ApiService.post(
        '/api/rides/$rideId/requests/$requestId/accept',
        body: {},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Start the ride (signals all confirmed passengers).
  static Future<bool> startRide(int rideId) async {
    try {
      final response = await ApiService.post(
        '/api/rides/$rideId/start',
        body: {},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Drop off a specific passenger.
  static Future<bool> dropPassenger(int rideId, int passengerId) async {
    try {
      final response = await ApiService.post(
        '/api/rides/$rideId/passengers/$passengerId/drop',
        body: {},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Confirm cash payment for a passenger.
  static Future<bool> confirmCashPayment(int rideId, int passengerId) async {
    try {
      final response = await ApiService.post(
        '/api/rides/$rideId/passengers/$passengerId/confirm-cash',
        body: {},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Notify waiting riders that the driver has arrived at pickup.
  static Future<bool> markArrived(int rideId) async {
    try {
      final response = await ApiService.post(
        '/api/rides/$rideId/arrived',
        body: {},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Push a live location update to the backend.
  static Future<void> updateLocation(
    int routeId,
    double lat,
    double lng,
  ) async {
    try {
      await ApiService.patch(
        '/api/routes/$routeId/update-location',
        body: {'routeId': routeId.toString(), 'lat': lat, 'lng': lng},
      );
    } catch (_) {}
  }

  /// Reverse geocode a lat/lng to a human-readable address using Google Geocoding.
  static Future<String> reverseGeocode(double lat, double lng) async {
    try {
      final url = Uri.parse(
        '${ApiConfig.googleGeocodingBase}?latlng=$lat,$lng'
        '&key=${ApiConfig.googleMapsApiKey}',
      );
      final resp = await http.get(url);
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final results = data['results'] as List?;
        if (results != null && results.isNotEmpty) {
          return results[0]['formatted_address'] as String? ??
              '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
        }
      }
    } catch (_) {}
    return '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
  }
}
