import 'package:flutter/material.dart';
import '../config/design_system.dart';
import '../models/driver_profile.dart';
import '../services/auth_service.dart';
import '../services/driver_service.dart';
import '../widgets/iniato_button.dart';
import '../widgets/iniato_components.dart';
import '../widgets/iniato_text_field.dart';
import '../widgets/status_toggle.dart';
import 'login_screen.dart';

/// Driver profile — Concept C.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  DriverProfile? _profile;
  bool _isLoading = true;
  bool _isEditing = false;
  bool _isSaving = false;
  bool _isTogglingStatus = false;

  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final vehicleController = TextEditingController();
  final licenseController = TextEditingController();
  final upiController = TextEditingController();
  String _vehicleType = 'AUTO';

  static const _vehicleTypes = ['AUTO', 'BIKE', 'CAB'];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    vehicleController.dispose();
    licenseController.dispose();
    upiController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    try {
      final profile = await DriverService.getProfile();
      if (mounted && profile != null) {
        setState(() {
          _profile = profile;
          nameController.text = profile.fullName;
          phoneController.text = profile.phoneNumber;
          vehicleController.text = profile.vehicleRegistration;
          licenseController.text = profile.licenseNumber;
          upiController.text = profile.upiId ?? '';
          _vehicleType = profile.vehicleType;
        });
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg.isNotEmpty ? msg : 'Failed to load profile'),
          ),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _saveProfile() async {
    final upi = upiController.text.trim();
    if (upi.isNotEmpty &&
        !RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$').hasMatch(upi)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid UPI ID (e.g. name@okaxis)'),
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final updated = await DriverService.updateProfile(
        fullName: nameController.text.trim(),
        phoneNumber: phoneController.text.trim(),
        vehicleRegistration: vehicleController.text.trim(),
        licenseNumber: licenseController.text.trim(),
        upiId: upi,
        vehicleType: _vehicleType,
      );
      if (mounted && updated != null) {
        setState(() {
          _profile = updated;
          _isEditing = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile updated!')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to update profile')),
        );
      }
    }
    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _toggleStatus(bool online) async {
    setState(() => _isTogglingStatus = true);
    try {
      final updated = await DriverService.updateStatus(
        online ? 'ONLINE' : 'OFFLINE',
      );
      if (mounted && updated != null) {
        setState(() => _profile = updated);
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg.isNotEmpty ? msg : 'Failed to update status'),
          ),
        );
      }
    }
    if (mounted) setState(() => _isTogglingStatus = false);
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(IniatoRadius.card),
        ),
        title: const Text('Logout?', style: IniatoTypography.sectionHeading),
        content: const Text(
          'Are you sure you want to logout?',
          style: IniatoTypography.secondary,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: IniatoColors.error,
              minimumSize: const Size(100, 42),
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    await AuthService.logout();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _profile?.fullName ?? 'Driver';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'D';

    return Scaffold(
      backgroundColor: IniatoColors.background,
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: IniatoLoadingIndicator(message: 'Loading profile...'),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header row
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Profile',
                            style: IniatoTypography.screenHeading,
                          ),
                        ),
                        if (_profile != null && !_isEditing)
                          TextButton.icon(
                            onPressed: () => setState(() => _isEditing = true),
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: IniatoColors.primaryGreen,
                            ),
                            label: Text(
                              'Edit',
                              style: IniatoTypography.secondary.copyWith(
                                color: IniatoColors.primaryGreen,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Driver Header Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(IniatoRadius.card),
                        border: Border.all(color: IniatoColors.border),
                        boxShadow: IniatoShadows.card,
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 32,
                                backgroundColor: IniatoColors.softMint,
                                child: Text(
                                  initial,
                                  style: IniatoTypography.screenHeading
                                      .copyWith(
                                        color: IniatoColors.primaryGreen,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: IniatoTypography.sectionHeading,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _profile?.phoneNumber ?? '',
                                      style: IniatoTypography.secondary,
                                    ),
                                  ],
                                ),
                              ),
                              const IniatoLogo(height: 28),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Divider(height: 1, color: IniatoColors.border),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Availability status',
                                style: IniatoTypography.cardHeading,
                              ),
                              StatusToggle(
                                isOnline: _profile?.isOnline ?? false,
                                isLoading: _isTogglingStatus,
                                onChanged: _toggleStatus,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (_isEditing) ...[
                      IniatoTextField(
                        controller: nameController,
                        label: 'Full Name',
                        icon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(height: 14),
                      IniatoTextField(
                        controller: phoneController,
                        label: 'Phone Number',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 14),
                      IniatoTextField(
                        controller: vehicleController,
                        label: 'Vehicle Registration',
                        icon: Icons.electric_rickshaw_outlined,
                      ),
                      const SizedBox(height: 14),
                      IniatoTextField(
                        controller: licenseController,
                        label: 'License Number',
                        icon: Icons.badge_outlined,
                      ),
                      const SizedBox(height: 14),
                      IniatoTextField(
                        controller: upiController,
                        label: 'UPI ID (for rider QR payments)',
                        icon: Icons.qr_code_2_rounded,
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: _vehicleType,
                        style: IniatoTypography.body,
                        decoration: InputDecoration(
                          labelText: 'Vehicle Type',
                          labelStyle: IniatoTypography.caption,
                          prefixIcon: const Icon(
                            Icons.electric_rickshaw_outlined,
                            color: IniatoColors.primaryGreen,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              IniatoRadius.input,
                            ),
                            borderSide: const BorderSide(
                              color: IniatoColors.border,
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
                        items: (_vehicleTypes.contains(_vehicleType)
                                ? _vehicleTypes
                                : [_vehicleType, ..._vehicleTypes])
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(t.replaceAll('_', ' ')),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _vehicleType = v);
                        },
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: IniatoButton(
                              label: 'Cancel',
                              outlined: true,
                              onPressed: () {
                                setState(() => _isEditing = false);
                                nameController.text = _profile?.fullName ?? '';
                                phoneController.text =
                                    _profile?.phoneNumber ?? '';
                                vehicleController.text =
                                    _profile?.vehicleRegistration ?? '';
                                licenseController.text =
                                    _profile?.licenseNumber ?? '';
                                upiController.text = _profile?.upiId ?? '';
                                _vehicleType =
                                    _profile?.vehicleType ?? 'AUTO';
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: IniatoButton(
                              label: 'Save',
                              icon: Icons.check_rounded,
                              onPressed: _saveProfile,
                              isLoading: _isSaving,
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      _buildInfoTile(
                        Icons.electric_rickshaw_outlined,
                        'Vehicle Type',
                        (_profile?.vehicleType ?? 'AUTO_RICKSHAW').replaceAll(
                          '_',
                          ' ',
                        ),
                      ),
                      _buildInfoTile(
                        Icons.confirmation_number_outlined,
                        'Vehicle Registration',
                        _profile?.vehicleRegistration ?? '',
                      ),
                      _buildInfoTile(
                        Icons.badge_outlined,
                        'Driving License',
                        _profile?.licenseNumber ?? '',
                      ),
                      _buildInfoTile(
                        Icons.qr_code_2_rounded,
                        'UPI ID (QR payments)',
                        (_profile?.upiId != null && _profile!.upiId!.isNotEmpty)
                            ? _profile!.upiId!
                            : 'Not set — tap Edit to enable QR',
                      ),
                      if ((_profile?.ratingCount ?? 0) > 0)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(
                              IniatoRadius.card,
                            ),
                            border: Border.all(color: IniatoColors.border),
                            boxShadow: IniatoShadows.card,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: const BoxDecoration(
                                  color: IniatoColors.softOrange,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.star_rounded,
                                  color: IniatoColors.brandOrange,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Rating',
                                    style: IniatoTypography.caption,
                                  ),
                                  Text(
                                    '${_profile!.averageRating.toStringAsFixed(1)} (${_profile!.ratingCount} reviews)',
                                    style: IniatoTypography.cardHeading,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],

                    const SizedBox(height: 24),
                    IniatoButton(
                      label: 'Log out',
                      icon: Icons.logout_rounded,
                      color: IniatoColors.error,
                      outlined: true,
                      onPressed: _logout,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildInfoTile(IconData icon, String label, String value) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(IniatoRadius.card),
        border: Border.all(color: IniatoColors.border),
        boxShadow: IniatoShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: IniatoColors.softMint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: IniatoColors.primaryGreen, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: IniatoTypography.caption),
                const SizedBox(height: 2),
                Text(
                  value.isEmpty ? '—' : value,
                  style: IniatoTypography.cardHeading,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
