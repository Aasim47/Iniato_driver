import 'package:flutter/material.dart';
import '../widgets/iniato_components.dart';
import 'earnings_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'ride_history_screen.dart';

/// Main driver navigation wrapper: Home, Routes, Earnings, Profile (Concept C).
class MainNavScreen extends StatefulWidget {
  const MainNavScreen({super.key});

  @override
  State<MainNavScreen> createState() => _MainNavScreenState();
}

class _MainNavScreenState extends State<MainNavScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    HomeScreen(),
    RideHistoryScreen(),
    EarningsScreen(),
    ProfileScreen(),
  ];

  final List<IniatoNavItem> _items = const [
    IniatoNavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    IniatoNavItem(
      icon: Icons.route_outlined,
      activeIcon: Icons.route_rounded,
      label: 'Routes',
    ),
    IniatoNavItem(
      icon: Icons.monetization_on_outlined,
      activeIcon: Icons.monetization_on_rounded,
      label: 'Earnings',
    ),
    IniatoNavItem(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: 'Profile',
    ),
  ];

  void _onTap(int i) {
    if (i == _currentIndex) return;
    setState(() => _currentIndex = i);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: IniatoBottomNavigation(
        currentIndex: _currentIndex,
        items: _items,
        onTap: _onTap,
      ),
    );
  }
}
