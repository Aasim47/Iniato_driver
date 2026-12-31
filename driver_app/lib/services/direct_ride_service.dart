import 'dart:convert';
import '../config/api_config.dart';
import '../models/direct_ride.dart';
import 'api_service.dart';

/// Driver-side API service for Point-to-Point (Direct) rides.
class DirectRideService {
  static Future<List<DirectRide>> getAvailable(
    double lat,
    double lng, {
    double radiusMeters = 5000,
  }) async {
    try {
      final resp = await ApiService.get(
        '${ApiConfig.directRidesAvailable}?lat=$lat&lng=$lng&radius=$radiusMeters',
      );
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        return list
            .map((e) => DirectRide.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<DirectRide?> accept(int rideId) async {
    final resp = await ApiService.post(ApiConfig.directRideAccept(rideId));
    if (resp.statusCode == 200) {
      return DirectRide.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    return null;
  }

  static Future<bool> decline(int rideId) async {
    try {
      final resp = await ApiService.post(ApiConfig.directRideDecline(rideId));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<DirectRide?> start(int rideId) async {
    final resp = await ApiService.post(ApiConfig.directRideStart(rideId));
    if (resp.statusCode == 200) {
      return DirectRide.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    return null;
  }

  static Future<bool> markArrived(int rideId) async {
    try {
      final resp = await ApiService.post(
        '/api/driver/direct-rides/$rideId/arrived',
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<DirectRide?> complete(int rideId) async {
    final resp = await ApiService.post(ApiConfig.directRideComplete(rideId));
    if (resp.statusCode == 200) {
      return DirectRide.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    return null;
  }

  static Future<bool> cancel(int rideId) async {
    try {
      final resp = await ApiService.post(ApiConfig.directRideCancel(rideId));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<List<DirectRide>> getMyRides() async {
    try {
      final resp = await ApiService.get(ApiConfig.directRidesMyRides);
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        return list
            .map((e) => DirectRide.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return [];
  }
}
