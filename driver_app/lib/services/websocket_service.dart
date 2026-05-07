import 'dart:async';
import 'dart:convert';
import 'package:stomp_dart_client/stomp.dart';
import 'package:stomp_dart_client/stomp_config.dart';
import 'package:stomp_dart_client/stomp_frame.dart';
import 'package:stomp_dart_client/stomp_handler.dart';
import '../config/api_config.dart';

/// STOMP WebSocket service for broadcasting driver location in real-time.
class WebSocketService {
  StompClient? _client;
  bool _isConnected = false;

  // Track active STOMP subscriptions so we can unsubscribe on reconnect
  final Map<String, StompUnsubscribe> _subscriptions = {};

  /// Whether the WebSocket is currently connected.
  bool get isConnected => _isConnected;

  /// Connect to the WebSocket endpoint.
  void connect({
    void Function()? onConnected,
    void Function()? onDisconnected,
  }) {
    _client = StompClient(
      config: StompConfig.sockJS(
        url: ApiConfig.wsUrl,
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

  /// Disconnect and clean up.
  void disconnect() {
    _subscriptions.clear();
    _client?.deactivate();
    _client = null;
    _isConnected = false;
  }

  void dispose() => disconnect();
}
