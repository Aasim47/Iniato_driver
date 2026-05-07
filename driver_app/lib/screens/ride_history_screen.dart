import 'package:flutter/material.dart';
import 'route_history_screen.dart';

export 'route_history_screen.dart' show RouteHistoryScreen;

/// Thin wrapper — delegates to RouteHistoryScreen.
/// Kept so the existing MainNavScreen import still compiles.
class RideHistoryScreen extends StatelessWidget {
  const RideHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) => const RouteHistoryScreen();
}
