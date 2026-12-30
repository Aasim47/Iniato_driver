import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/design_system.dart';
import '../services/auth_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import 'main_nav_screen.dart';

/// OTP verification screen for driver login / registration — Concept C.
class OtpScreen extends StatefulWidget {
  final String phoneNumber;
  final bool isLogin;

  const OtpScreen({
    super.key,
    required this.phoneNumber,
    required this.isLogin,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const int _otpLength = 6;
  final List<TextEditingController> _controllers = List.generate(
    _otpLength,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(
    _otpLength,
    (_) => FocusNode(),
  );

  bool isLoading = false;
  String? _errorText;
  int _resendCountdown = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _resendCountdown = 30;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCountdown > 0) {
        setState(() => _resendCountdown--);
      } else {
        timer.cancel();
      }
    });
  }

  String get _otp => _controllers.map((c) => c.text).join();

  void _handleBoxChange(int index, String value) {
    if (_errorText != null) setState(() => _errorText = null);

    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      for (int i = 0; i < _otpLength; i++) {
        _controllers[i].text = i < digits.length ? digits[i] : '';
      }
      _focusNodes[digits.length.clamp(0, _otpLength - 1)].requestFocus();
      if (digits.length >= _otpLength) FocusScope.of(context).unfocus();
      return;
    }

    if (digits.isNotEmpty) {
      _controllers[index].text = digits[0];
      _controllers[index].selection = const TextSelection.collapsed(offset: 1);
      if (index < _otpLength - 1) {
        _focusNodes[index + 1].requestFocus();
      } else {
        FocusScope.of(context).unfocus();
      }
    } else if (index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otp;
    if (otp.length < _otpLength) {
      setState(() => _errorText = 'Please enter the full 6-digit OTP');
      return;
    }

    setState(() {
      isLoading = true;
      _errorText = null;
    });
    try {
      if (widget.isLogin) {
        final authResponse = await AuthService.verifyOtp(
          widget.phoneNumber,
          otp,
          isLogin: true,
        );
        if (!mounted) return;
        if (authResponse != null) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const MainNavScreen()),
            (route) => false,
          );
        } else {
          setState(() => _errorText = 'Invalid OTP. Please try again.');
        }
      } else {
        final verified = await AuthService.verifyRegistrationOtp(
          widget.phoneNumber,
          otp,
        );
        if (!mounted) return;
        if (verified) {
          Navigator.pop(context, true);
        } else {
          setState(() => _errorText = 'Invalid OTP. Please try again.');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _errorText = 'Error verifying OTP');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _resendOtp() async {
    if (_resendCountdown > 0) return;
    await AuthService.sendOtp(widget.phoneNumber, isLogin: widget.isLogin);
    _startTimer();
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('OTP resent')));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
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
              const SizedBox(height: 32),
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: IniatoColors.softMint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.sms_outlined,
                  color: IniatoColors.primaryGreen,
                  size: 28,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Verify your number',
                style: IniatoTypography.displayHeading,
              ),
              const SizedBox(height: 8),
              RichText(
                text: TextSpan(
                  text: 'Enter the 6-digit code sent to ',
                  style: IniatoTypography.secondary,
                  children: [
                    TextSpan(
                      text: '+91 ${widget.phoneNumber}',
                      style: IniatoTypography.secondary.copyWith(
                        color: IniatoColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              LayoutBuilder(
                builder: (context, constraints) {
                  final boxWidth =
                      ((constraints.maxWidth - (_otpLength - 1) * 8) /
                              _otpLength)
                          .clamp(42.0, 54.0);
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(_otpLength, (i) {
                      return SizedBox(
                        width: boxWidth,
                        height: 58,
                        child: TextField(
                          controller: _controllers[i],
                          focusNode: _focusNodes[i],
                          autofocus: i == 0,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: IniatoTypography.sectionHeading.copyWith(
                            fontSize: 22,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (v) => _handleBoxChange(i, v),
                          decoration: InputDecoration(
                            counterText: '',
                            filled: true,
                            fillColor: IniatoColors.lightMint,
                            contentPadding: EdgeInsets.zero,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                IniatoRadius.input,
                              ),
                              borderSide: BorderSide(
                                color: _errorText != null
                                    ? IniatoColors.error
                                    : IniatoColors.border,
                                width: 1.5,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                IniatoRadius.input,
                              ),
                              borderSide: const BorderSide(
                                color: IniatoColors.primaryGreen,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),

              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: IniatoColors.softError,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorText!,
                    style: IniatoTypography.caption.copyWith(
                      color: IniatoColors.error,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 28),
              IniatoButton(
                label: 'Verify & Continue',
                trailingIcon: Icons.arrow_forward_rounded,
                onPressed: _verifyOtp,
                isLoading: isLoading,
                height: 56,
              ),
              const SizedBox(height: 20),
              Center(
                child: _resendCountdown > 0
                    ? Text(
                        'Resend code in 00:${_resendCountdown.toString().padLeft(2, '0')}',
                        style: IniatoTypography.secondary,
                      )
                    : TextButton(
                        onPressed: _resendOtp,
                        child: Text(
                          'Resend OTP',
                          style: IniatoTypography.body.copyWith(
                            color: IniatoColors.primaryGreen,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
