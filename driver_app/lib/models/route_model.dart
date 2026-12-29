/// Maps to RouteResponseDTO from the backend.
class RouteModel {
  final int routeId;
  final int? rideId;
  final String? driverPhone;
  final String status;
  final String? rideStatus;
  final double originLat;
  final double originLng;
  final double destinationLat;
  final double destinationLng;
  final String? originAddress;
  final String? destinationAddress;
  final int totalSeats;
  final int availableSeats;
  final DateTime? startTime;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final double earnings;

  RouteModel({
    required this.routeId,
    this.rideId,
    this.driverPhone,
    required this.status,
    this.rideStatus,
    required this.originLat,
    required this.originLng,
    required this.destinationLat,
    required this.destinationLng,
    this.originAddress,
    this.destinationAddress,
    required this.totalSeats,
    required this.availableSeats,
    this.startTime,
    this.createdAt,
    this.completedAt,
    this.earnings = 0.0,
  });

  factory RouteModel.fromJson(Map<String, dynamic> json) {
    return RouteModel(
      routeId: (json['routeId'] as num?)?.toInt() ?? 0,
      rideId: (json['rideId'] as num?)?.toInt(),
      driverPhone: json['driverPhone']?.toString(),
      status: json['status']?.toString() ?? 'ACTIVE',
      rideStatus: json['rideStatus']?.toString(),
      originLat: (json['originLat'] ?? 0).toDouble(),
      originLng: (json['originLng'] ?? 0).toDouble(),
      destinationLat: (json['destinationLat'] ?? 0).toDouble(),
      destinationLng: (json['destinationLng'] ?? 0).toDouble(),
      originAddress: json['originAddress'] as String?,
      destinationAddress: json['destinationAddress'] as String?,
      totalSeats: (json['totalSeats'] as num?)?.toInt() ?? 0,
      availableSeats: (json['availableSeats'] as num?)?.toInt() ?? 0,
      startTime: _parseDateTime(json['startTime']),
      createdAt: _parseDateTime(json['createdAt']),
      completedAt: _parseDateTime(json['completedAt']),
      earnings: (json['earnings'] ?? 0).toDouble(),
    );
  }

  static DateTime? _parseDateTime(dynamic val) {
    if (val == null) return null;
    if (val is DateTime) return val.toLocal();
    if (val is List && val.length >= 3) {
      final y = (val[0] as num).toInt();
      final m = (val[1] as num).toInt();
      final d = (val[2] as num).toInt();
      final h = val.length > 3 ? (val[3] as num).toInt() : 0;
      final min = val.length > 4 ? (val[4] as num).toInt() : 0;
      final s = val.length > 5 ? (val[5] as num).toInt() : 0;
      return DateTime(y, m, d, h, min, s).toLocal();
    }
    final str = val.toString().trim();
    if (str.isEmpty) return null;
    final dt = DateTime.tryParse(str);
    if (dt == null) return null;
    return dt.isUtc ? dt.toLocal() : dt;
  }

  bool get isActive => status == 'ACTIVE';
  int get occupiedSeats => totalSeats - availableSeats;
  DateTime? get displayTime => completedAt ?? startTime ?? createdAt;

  String get statusLabel {
    switch (status) {
      case 'ACTIVE':
        return 'Active';
      case 'COMPLETED':
        return 'Completed';
      case 'CANCELLED':
        return 'Cancelled';
      default:
        return status;
    }
  }
}
