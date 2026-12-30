import 'dart:async';
import 'dart:convert';
import 'package:stomp_dart_client/stomp.dart';
import 'package:stomp_dart_client/stomp_config.dart';
import 'package:stomp_dart_client/stomp_frame.dart';
import 'package:stomp_dart_client/stomp_handler.dart';
import '../config/api_config.dart';
import 'api_service.dart';

/// STOMP WebSocket service for broadcasting driver location in real-time.
class WebSocketService {
  StompClient? _client;
  bool _isConnected = false;

  // Track active STOMP subscriptions so we can unsubscribe on reconnect
  final Map<String, StompUnsubscribe> _subscriptions = {};

  /// Whether the WebSocket is currently connected.
  bool get isConnected => _isConnected;

  /// Connect to the WebSocket endpoint with JWT auth header.
  Future<void> connect({
    void Function()? onConnected,
    void Function()? onDisconnected,
  }) async {
    // Clean up any previous client before creating a new one
    _client?.deactivate();
    _client = null;
    _isConnected = false;
    _subscriptions.clear();

    final token = await ApiService.getToken();
    final authHeaders = <String, String>{
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    _client = StompClient(
      config: StompConfig.sockJS(
        url: ApiConfig.wsUrl,
        stompConnectHeaders: authHeaders,
        webSocketConnectHeaders: authHeaders,
        onConnect: (StompFrame frame) {
          _isConnected = true;
          onConnected?.call();
        },
        onWebSocketError: (error) => _isConnected = false,
        onStompError: (frame) => _isConnected = false,
        onDisconnect: (frame) {
          _isConnected = false;
          _subscriptions.clear();
          onDisconnected?.call();
        },
      ),
    );
    _client!.activate();
  }

  /// Send driver location update to server.
  /// The server broadcasts this to passengers subscribed to the ride.
  void sendLocationUpdate({
    required int driverId,
    required double latitude,
    required double longitude,
    required int rideId,
  }) {
    if (_client == null || !_isConnected) return;

    _client!.send(
      destination: '/app/driver/updateLocation',
      body: jsonEncode({
        'driverId': driverId,
        'latitude': latitude,
        'longitude': longitude,
        'rideId': rideId,
      }),
    );
  }

  /// Subscribe to incoming rider join/drop-off requests for this driver.
  /// [onData] may be async — it is called fire-and-forget.
  void subscribeToDriverRequests(
    int driverId,
    Future<void> Function(Map<String, dynamic> data) onData,
  ) {
    final dest = '/topic/driver/$driverId/requests';
    _subscriptions[dest]?.call(); // unsubscribe stale
    _subscriptions.remove(dest);
    if (_client == null || !_isConnected) return;
    final unsub = _client!.subscribe(
      destination: dest,
      callback: (frame) {
        if (frame.body != null) {
          try {
            final data = jsonDecode(frame.body!) as Map<String, dynamic>;
            onData(data);
          } catch (_) {}
        }
      },
    );
    _subscriptions[dest] = unsub;
  }

  /// Subscribe to ride-cancelled events for this driver.
  void subscribeToRideCancelled(
    int driverId,
    void Function(Map<String, dynamic> data) onData,
  ) {
    final dest = '/topic/driver/$driverId/ride-cancelled';
    _subscriptions[dest]?.call();
    _subscriptions.remove(dest);
    if (_client == null || !_isConnected) return;
    final unsub = _client!.subscribe(
      destination: dest,
      callback: (frame) {
        if (frame.body != null) {
          try {
            final data = jsonDecode(frame.body!) as Map<String, dynamic>;
            onData(data);
          } catch (_) {}
        }
      },
    );
    _subscriptions[dest] = unsub;
  }

  /// Subscribe to ride updates (optional — for listening to ride status).
  void subscribeToRide(
    int rideId,
    void Function(Map<String, dynamic> data) onData,
  ) {
    final dest = '/topic/ride/$rideId';
    _subscriptions[dest]?.call();
    _subscriptions.remove(dest);
    if (_client == null || !_isConnected) return;
    final unsub = _client!.subscribe(
      destination: dest,
      callback: (frame) {
        if (frame.body != null) {
          try {
            final data = jsonDecode(frame.body!) as Map<String, dynamic>;
            onData(data);
          } catch (_) {}
        }
      },
    );
    _subscriptions[dest] = unsub;
  }

  /// Send driver location update for a direct (point-to-point) ride.
  void sendDirectRideLocationUpdate({
    int? driverId,
    required double latitude,
    required double longitude,
    required int rideId,
  }) {
    if (_client == null || !_isConnected) return;

    _client!.send(
      destination: '/app/direct-ride/driver/updateLocation',
      body: jsonEncode({
        if (driverId != null) 'driverId': driverId,
        'latitude': latitude,
        'longitude': longitude,
        'rideId': rideId,
      }),
    );
  }

  /// Subscribe to live rider GPS positions for a pooled ride.
  void subscribeToPassengerLocations(
    int rideId,
    void Function(Map<String, dynamic> data) onData,
  ) {
    final dest = '/topic/ride/$rideId/passenger-location';
    _subscriptions[dest]?.call();
    _subscriptions.remove(dest);
    if (_client == null || !_isConnected) return;
    final unsub = _client!.subscribe(
      destination: dest,
      callback: (frame) {
        if (frame.body != null) {
          try {
            final data = jsonDecode(frame.body!) as Map<String, dynamic>;
            onData(data);
          } catch (_) {}
        }
      },
    );
    _subscriptions[dest] = unsub;
  }

  /// Subscribe to live rider GPS and cancellation events for a direct ride.
  void subscribeToDirectRide(
    int rideId, {
    void Function(Map<String, dynamic> data)? onPassengerLocation,
    void Function(Map<String, dynamic> data)? onCancelled,
  }) {
    if (_client == null || !_isConnected) return;

    if (onPassengerLocation != null) {
      final locDest = '/topic/direct-rides/$rideId/passenger-location';
      _subscriptions[locDest]?.call();
      _subscriptions.remove(locDest);
      _subscriptions[locDest] = _client!.subscribe(
        destination: locDest,
        callback: (frame) {
          if (frame.body != null) {
            try {
              final data = jsonDecode(frame.body!) as Map<String, dynamic>;
              onPassengerLocation(data);
            } catch (_) {}
          }
        },
      );
    }

    if (onCancelled != null) {
      final cancelDest = '/topic/direct-rides/$rideId/cancelled';
      _subscriptions[cancelDest]?.call();
      _subscriptions.remove(cancelDest);
      _subscriptions[cancelDest] = _client!.subscribe(
        destination: cancelDest,
        callback: (frame) {
          if (frame.body != null) {
            try {
              final data = jsonDecode(frame.body!) as Map<String, dynamic>;
              onCancelled(data);
            } catch (_) {}
          }
        },
      );
    }
  }

  /// Disconnect and clean up.
  void disconnect() {
    _subscriptions.clear();
    _client?.deactivate();
    _client = null;
    _isConnected = false;
  }

  void dispose() => disconnect();
}
