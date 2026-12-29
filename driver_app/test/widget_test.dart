import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:driver_app/config/theme.dart';
import 'package:driver_app/screens/login_screen.dart';
import 'package:driver_app/widgets/iniato_button.dart';
import 'package:driver_app/widgets/iniato_components.dart';
import 'package:driver_app/widgets/status_toggle.dart';

void main() {
  testWidgets('StatusToggle switches between Online and Offline', (
    tester,
  ) async {
    var current = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: DriverTheme.themeData,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return StatusToggle(
                isOnline: current,
                onChanged: (v) => setState(() => current = v),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('Offline'), findsOneWidget);
    await tester.tap(find.byType(StatusToggle));
    await tester.pumpAndSettle();
    expect(find.text('Online'), findsOneWidget);
  });

  testWidgets('IniatoButton and IniatoSeatIndicator render in driver app', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: DriverTheme.themeData,
        home: Scaffold(
          body: Column(
            children: [
              IniatoButton(label: 'Start new route', onPressed: () {}),
              const IniatoSeatIndicator(availableSeats: 1, totalSeats: 3),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Start new route'), findsOneWidget);
    expect(find.text('1 seat left'), findsOneWidget);
  });

  testWidgets('Driver LoginScreen renders cleanly on compact viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: DriverTheme.themeData, home: const LoginScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome, Driver'), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);
  });
}
