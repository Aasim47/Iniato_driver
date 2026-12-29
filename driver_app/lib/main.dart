import 'package:flutter/material.dart';
import 'config/theme.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IniatoDriverApp());
}

class IniatoDriverApp extends StatelessWidget {
  const IniatoDriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Iniato Driver',
      debugShowCheckedModeBanner: false,
      theme: DriverTheme.themeData,
      home: const SplashScreen(),
    );
  }
}
