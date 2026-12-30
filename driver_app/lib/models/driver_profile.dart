/// Driver profile returned by GET /api/driver/profile.
class DriverProfile {
  final int? userId;
  final String email;
  final String fullName;
  final String phoneNumber;
  final String vehicleRegistration;
  final String licenseNumber;

  /// e.g. AUTO, BIKE, CAB
  final String vehicleType;
  final String status; // ONLINE or OFFLINE
  final double averageRating;
  final int ratingCount;

  DriverProfile({
    this.userId,
    required this.email,
    required this.fullName,
    required this.phoneNumber,
    required this.vehicleRegistration,
    required this.licenseNumber,
    this.vehicleType = 'AUTO',
    required this.status,
    this.averageRating = 0.0,
    this.ratingCount = 0,
  });

  factory DriverProfile.fromJson(Map<String, dynamic> json) {
    return DriverProfile(
      userId: json['userId'],
      email: json['email'] ?? '',
      fullName: json['fullName'] ?? '',
      phoneNumber: json['phoneNumber'] ?? '',
      vehicleRegistration: json['vehicleRegistration'] ?? '',
      licenseNumber: json['licenseNumber'] ?? '',
      vehicleType: json['vehicleType'] ?? 'AUTO',
      status: json['status'] ?? 'OFFLINE',
      averageRating: (json['averageRating'] as num? ?? 0).toDouble(),
      ratingCount: (json['ratingCount'] as num? ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'fullName': fullName,
      'phoneNumber': phoneNumber,
      'vehicleRegistration': vehicleRegistration,
      'licenseNumber': licenseNumber,
      'vehicleType': vehicleType,
    };
  }

  bool get isOnline => status == 'ONLINE';
}
