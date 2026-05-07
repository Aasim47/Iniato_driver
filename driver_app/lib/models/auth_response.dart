/// JWT auth response from login / register.
class AuthResponse {
  final String token;
  final String? refreshToken;
  final String phoneNumber;
  final String userType;

  AuthResponse({
    required this.token,
    this.refreshToken,
    required this.phoneNumber,
    required this.userType,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    return AuthResponse(
      token: json['token'] ?? '',
      refreshToken: json['refreshToken'] as String?,
      phoneNumber: json['phoneNumber'] ?? '',
      userType: json['userType'] ?? 'DRIVER',
    );
  }
}
