import 'package:flutter/material.dart';
import '../config/design_system.dart';
import '../services/auth_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import '../widgets/iniato_text_field.dart';
import 'main_nav_screen.dart';
import 'otp_screen.dart';

/// Multi-step driver registration: Phone -> OTP -> Driver details (Concept C).
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final phoneController = TextEditingController();
  final nameController = TextEditingController();
  final licenseController = TextEditingController();
  final vehicleController = TextEditingController();

  int _step = 0;
  bool isLoading = false;

  @override
  void dispose() {
    phoneController.dispose();
    nameController.dispose();
    licenseController.dispose();
    vehicleController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    final phone = phoneController.text.trim();
    if (phone.isEmpty) {
      _showSnackBar('Please enter a phone number');
      return;
    }

    setState(() => isLoading = true);
    try {
      final success = await AuthService.sendOtp(phone, isLogin: false);
      if (!mounted) return;
      if (success) {
        final result = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => OtpScreen(phoneNumber: phone, isLogin: false),
          ),
        );
        if (result == true && mounted) {
          setState(() => _step = 1);
        }
      } else {
        _showSnackBar('Failed to send OTP');
      }
    } catch (e) {
      _showSnackBar('Error connecting to server');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _completeRegistration() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => isLoading = true);
    try {
      final success = await AuthService.registerDriver(
        phone: phoneController.text.trim(),
        name: nameController.text.trim(),
        licenseNumber: licenseController.text.trim(),
        vehicleDetails: vehicleController.text.trim(),
      );
      if (!mounted) return;
      if (success) {
        _showSnackBar('Registration successful!');
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const MainNavScreen()),
          (route) => false,
        );
      } else {
        _showSnackBar('Registration failed. Please try again.');
      }
    } catch (e) {
      _showSnackBar('Error connecting to server');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _showSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: IniatoSpacing.xxl,
            vertical: IniatoSpacing.lg,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: IniatoColors.textPrimary,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: IniatoColors.lightMint,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const Spacer(),
                    const IniatoLogo(height: 38),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  _step == 0 ? 'Driver registration' : 'Auto & license details',
                  style: IniatoTypography.displayHeading,
                ),
                const SizedBox(height: 6),
                Text(
                  _step == 0
                      ? 'Verify your mobile number to get started.'
                      : 'Complete your driver profile to start accepting rides.',
                  style: IniatoTypography.secondary,
                ),
                const SizedBox(height: 16),

                // Step progress pills
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: IniatoColors.primaryGreen,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: _step >= 1
                              ? IniatoColors.primaryGreen
                              : IniatoColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                if (_step == 0) ...[
                  IniatoTextField(
                    controller: phoneController,
                    label: 'Mobile Number',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 24),
                  IniatoButton(
                    label: 'Verify mobile number',
                    trailingIcon: Icons.arrow_forward_rounded,
                    onPressed: _sendOtp,
                    isLoading: isLoading,
                    height: 56,
                  ),
                ] else ...[
                  IniatoTextField(
                    controller: nameController,
                    label: 'Full Name',
                    icon: Icons.person_outline_rounded,
                    validator: (v) =>
                        v == null || v.isEmpty ? 'Name required' : null,
                  ),
                  const SizedBox(height: 14),
                  IniatoTextField(
                    controller: licenseController,
                    label: 'Driving License Number',
                    icon: Icons.badge_outlined,
                    validator: (v) => v == null || v.isEmpty
                        ? 'License number required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  IniatoTextField(
                    controller: vehicleController,
                    label: 'Auto Registration (e.g. KA 09 AB 2416)',
                    icon: Icons.electric_rickshaw_outlined,
                    validator: (v) => v == null || v.isEmpty
                        ? 'Vehicle details required'
                        : null,
                  ),
                  const SizedBox(height: 28),
                  IniatoButton(
                    label: 'Complete registration',
                    trailingIcon: Icons.arrow_forward_rounded,
                    onPressed: _completeRegistration,
                    isLoading: isLoading,
                    height: 56,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
