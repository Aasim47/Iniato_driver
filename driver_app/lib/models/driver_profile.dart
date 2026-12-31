/// Driver profile returned by GET /api/driver/profile.
class DriverProfile {
  final int? userId;
  final String email;
  final String fullName;
  final String phoneNumber;
  final String vehicleRegistration;
  final String licenseNumber;
  final String? upiId;

  /// e.g. AUTO, BIKE, CAB
  final String vehicleType;
  final String status; // ONLINE or OFFLINE
  final double averageRating;
  final int ratingCount;
  final double duesBalance;
  final double duesThreshold;
  final bool duesBlocked;

  DriverProfile({
    this.userId,
    required this.email,
    required this.fullName,
    required this.phoneNumber,
    required this.vehicleRegistration,
    required this.licenseNumber,
    this.upiId,
    this.vehicleType = 'AUTO',
    required this.status,
    this.averageRating = 0.0,
    this.ratingCount = 0,
    this.duesBalance = 0.0,
    this.duesThreshold = 100.0,
    this.duesBlocked = false,
  });

  factory DriverProfile.fromJson(Map<String, dynamic> json) {
    return DriverProfile(
      userId: json['userId'],
      email: json['email'] ?? '',
      fullName: json['fullName'] ?? '',
      phoneNumber: json['phoneNumber'] ?? '',
      vehicleRegistration: json['vehicleRegistration'] ?? '',
      licenseNumber: json['licenseNumber'] ?? '',
      upiId: json['upiId']?.toString(),
      vehicleType: json['vehicleType'] ?? 'AUTO',
      status: json['status'] ?? 'OFFLINE',
      averageRating: (json['averageRating'] as num? ?? 0).toDouble(),
      ratingCount: (json['ratingCount'] as num? ?? 0).toInt(),
      duesBalance: (json['duesBalance'] as num? ?? 0).toDouble(),
      duesThreshold: (json['duesThreshold'] as num? ?? 100).toDouble(),
      duesBlocked: json['duesBlocked'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'fullName': fullName,
      'phoneNumber': phoneNumber,
      'vehicleRegistration': vehicleRegistration,
      'licenseNumber': licenseNumber,
      if (upiId != null) 'upiId': upiId,
      'vehicleType': vehicleType,
    };
  }

  bool get isOnline => status == 'ONLINE';
}
