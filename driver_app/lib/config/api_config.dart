/// Centralized API configuration for the Iniato Driver app.
/// Change [baseUrl] to match your backend server address.
class ApiConfig {
  // ─── Base URLs ──────────────────────────────────────────────────────────
  // Emulator : 'http://10.0.2.2:8081'
  // Real device : 'http://192.168.31.119:8081'
  // Windows desktop : 'http://localhost:8081'
  static const String baseUrl = 'https://iniato.duckdns.org';

  // WebSocket (STOMP over SockJS)
  static const String wsUrl = 'https://iniato.duckdns.org/ws/driver-location';

  // Google Maps — pass via --dart-define=GOOGLE_MAPS_API_KEY=your_key
  static const String googleMapsApiKey =
      String.fromEnvironment('GOOGLE_MAPS_API_KEY');
  static const String googleGeocodingBase =
      'https://maps.googleapis.com/maps/api/geocode/json';
  static const String googlePlacesAutocompleteBase =
      'https://maps.googleapis.com/maps/api/place/autocomplete/json';
  static const String googlePlaceDetailsBase =
      'https://maps.googleapis.com/maps/api/place/details/json';
  static const String googleDirectionsBase =
      'https://maps.googleapis.com/maps/api/directions/json';

  // ─── Auth ───────────────────────────────────────────────────────────────
  static const String registerSendOtp = '/api/auth/register/driver/send-otp';
  static const String registerVerifyOtp =
      '/api/auth/register/driver/verify-otp';
  static String registerDriver(String phone) =>
      '/api/auth/register/driver/$phone';
  static const String loginSendOtp = '/api/auth/login/send-otp';
  static const String loginVerifyOtp = '/api/auth/login/verify-otp';
  static const String logout = '/api/auth/logout';
  static const String refreshToken = '/api/auth/refresh';

  // ─── Driver Profile ────────────────────────────────────────────────────
  static const String driverProfile = '/api/driver/profile';
  static const String driverStatus = '/api/driver/status';

  // ─── Driver Dues & Earnings ─────────────────────────────────────────────
  static const String driverDues = '/api/driver/dues';
  static const String driverDuesTransactions = '/api/driver/dues/transactions';
  static const String driverDuesPayOrder = '/api/driver/dues/pay-order';
  static const String driverDuesVerify = '/api/driver/dues/verify';
  static const String driverEarningsSummary = '/api/driver/earnings/summary';

  // ─── Routes ─────────────────────────────────────────────────────────────
  static const String createRoute = '/api/routes';
  static const String myRoutes = '/api/routes/my';
  static String updateRouteLocation(int routeId) =>
      '/api/routes/$routeId/update-location';
  static String addRouteStop(int routeId) => '/api/routes/$routeId/add-stop';
  static String completeRoute(int routeId) => '/api/routes/$routeId/complete';
  static String cancelRoute(int routeId) => '/api/routes/$routeId/cancel';

  // ─── Rides ──────────────────────────────────────────────────────────────
  static String startRide(int rideId) => '/api/rides/$rideId/start';
  static String pendingPassengerRequests(int rideId) =>
      '/api/rides/$rideId/requests';
  static String acceptPassengerRequest(int rideId, int requestId) =>
      '/api/rides/$rideId/requests/$requestId/accept';
  static String ridePassengers(int rideId) => '/api/rides/$rideId/passengers';
  static String dropPassenger(int rideId, int passengerId) =>
      '/api/rides/$rideId/passengers/$passengerId/drop';

  // ─── Payments ───────────────────────────────────────────────────────────
  static String confirmCashPayment(int rideId, int passengerId) =>
      '/api/rides/$rideId/passengers/$passengerId/confirm-cash';

  // ─── Safety ─────────────────────────────────────────────────────────────
  static const String emergencyContact = '/api/safety/emergency-contact';
  static const String sos = '/api/safety/sos';
  static String shareTrip(int rideId) => '/api/safety/share-trip/$rideId';

  // ─── Direct Rides (Point-to-Point) ──────────────────────────────────────
  static const String directRidesAvailable =
      '/api/driver/direct-rides/available';
  static const String directRidesMyRides = '/api/driver/direct-rides/my-rides';
  static String directRideAccept(int rideId) =>
      '/api/driver/direct-rides/$rideId/accept';
  static String directRideDecline(int rideId) =>
      '/api/driver/direct-rides/$rideId/decline';
  static String directRideStart(int rideId) =>
      '/api/driver/direct-rides/$rideId/start';
  static String directRideComplete(int rideId) =>
      '/api/driver/direct-rides/$rideId/complete';
  static String directRideCancel(int rideId) =>
      '/api/driver/direct-rides/$rideId/cancel';
}
