/// Maps to RouteResponseDTO from the backend.
class RouteModel {
  final int routeId;
  final int? rideId;
  final String? driverPhone;
  final String status;
  final double originLat;
  final double originLng;
  final double destinationLat;
  final double destinationLng;
  final String? originAddress;
  final String? destinationAddress;
  final int totalSeats;
  final int availableSeats;
  final DateTime? completedAt;
  final double earnings;

  RouteModel({
    required this.routeId,
    this.rideId,
    this.driverPhone,
    required this.status,
    required this.originLat,
    required this.originLng,
    required this.destinationLat,
    required this.destinationLng,
    this.originAddress,
    this.destinationAddress,
    required this.totalSeats,
    required this.availableSeats,
    this.completedAt,
    this.earnings = 0.0,
  });

  factory RouteModel.fromJson(Map<String, dynamic> json) {
    return RouteModel(
      routeId: json['routeId'] ?? 0,
      rideId: json['rideId'],
      driverPhone: json['driverPhone'],
      status: json['status'] ?? 'ACTIVE',
      originLat: (json['originLat'] ?? 0).toDouble(),
      originLng: (json['originLng'] ?? 0).toDouble(),
      destinationLat: (json['destinationLat'] ?? 0).toDouble(),
      destinationLng: (json['destinationLng'] ?? 0).toDouble(),
      originAddress: json['originAddress'] as String?,
      destinationAddress: json['destinationAddress'] as String?,
      totalSeats: json['totalSeats'] ?? 0,
      availableSeats: json['availableSeats'] ?? 0,
      completedAt: json['completedAt'] != null
          ? DateTime.tryParse(json['completedAt'])
          : null,
      earnings: (json['earnings'] ?? 0).toDouble(),
    );
  }

  bool get isActive => status == 'ACTIVE';
  int get occupiedSeats => totalSeats - availableSeats;

  String get statusLabel {
    switch (status) {
      case 'ACTIVE':    return 'Active';
      case 'COMPLETED': return 'Completed';
      case 'CANCELLED': return 'Cancelled';
      default:          return status;
    }
  }

}

