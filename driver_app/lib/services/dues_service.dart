import 'dart:convert';
import '../config/api_config.dart';
import '../models/dues.dart';
import 'api_service.dart';

/// Calls backend dues, Razorpay order/verify, and earnings summary endpoints.
class DuesService {
  static Future<DuesStatus?> getStatus() async {
    final response = await ApiService.get(ApiConfig.driverDues);
    if (response.statusCode == 200) {
      return DuesStatus.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    return null;
  }

  static Future<List<DuesLedgerEntry>> getTransactions({
    int page = 0,
    int size = 30,
  }) async {
    final response = await ApiService.get(
      '${ApiConfig.driverDuesTransactions}?page=$page&size=$size',
    );
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list
          .map((e) => DuesLedgerEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  static Future<DuesOrder> createPayOrder({double? amount}) async {
    final response = await ApiService.post(
      ApiConfig.driverDuesPayOrder,
      body: amount != null ? {'amount': amount} : {},
    );
    if (response.statusCode == 200) {
      return DuesOrder.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw Exception(_extractMessage(response.body, 'Could not start payment'));
  }

  static Future<DuesStatus> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final response = await ApiService.post(
      ApiConfig.driverDuesVerify,
      body: {
        'razorpayOrderId': orderId,
        'razorpayPaymentId': paymentId,
        'razorpaySignature': signature,
      },
    );
    if (response.statusCode == 200) {
      return DuesStatus.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw Exception(
      _extractMessage(response.body, 'Could not verify payment with server'),
    );
  }

  static Future<EarningsSummary?> getEarningsSummary({
    DateTime? from,
    DateTime? to,
  }) async {
    final params = <String>[];
    if (from != null) params.add('from=${_fmtDate(from)}');
    if (to != null) params.add('to=${_fmtDate(to)}');
    final query = params.isNotEmpty ? '?${params.join('&')}' : '';
    final response = await ApiService.get(
      '${ApiConfig.driverEarningsSummary}$query',
    );
    if (response.statusCode == 200) {
      return EarningsSummary.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    return null;
  }

  static String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _extractMessage(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['message'] != null) {
        return decoded['message'].toString();
      }
    } catch (_) {}
    return fallback;
  }
}
