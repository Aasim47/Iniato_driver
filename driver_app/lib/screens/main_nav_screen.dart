import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'home_screen.dart';
import 'ride_history_screen.dart';
import 'earnings_screen.dart';
import 'profile_screen.dart';

/// Main navigation wrapper with bottom nav: Home, Routes, Earnings, Profile.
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

  final List<({IconData icon, IconData activeIcon, String label})> _items = const [
    (icon: Icons.home_outlined,                  activeIcon: Icons.home_rounded,               label: 'Home'),
    (icon: Icons.route_outlined,                 activeIcon: Icons.route_rounded,              label: 'Routes'),
    (icon: Icons.account_balance_wallet_outlined,activeIcon: Icons.account_balance_wallet,     label: 'Earnings'),
    (icon: Icons.person_outline,                 activeIcon: Icons.person_rounded,             label: 'Profile'),
  ];

  void _onTap(int i) {
    if (i == _currentIndex) return;
    setState(() => _currentIndex = i);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 24,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: List.generate(_items.length, (i) {
                final selected = i == _currentIndex;
                final item = _items[i];
                return Expanded(
                  child: GestureDetector(
                    onTap: () => _onTap(i),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: Tween(begin: 0.65, end: 1.0).animate(
                              CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
                            ),
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: selected
                              ? Container(
                                  key: ValueKey('a$i'),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: DriverTheme.accentSurface,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(item.activeIcon,
                                      color: DriverTheme.accent, size: 22),
                                )
                              : Padding(
                                  key: ValueKey('in$i'),
                                  padding: const EdgeInsets.all(8),
                                  child: Icon(item.icon,
                                      color: DriverTheme.textHint, size: 22),
                                ),
                        ),
                        const SizedBox(height: 2),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? DriverTheme.accent : DriverTheme.textHint,
                          ),
                          child: Text(item.label),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
