/// Models for driver platform dues and server-side earnings summary.
class DuesStatus {
  final double balance;
  final double threshold;
  final bool blocked;
  final double amountToUnblock;
  final double lifetimeAccrued;
  final double lifetimePaid;
  final DateTime? lastPaidAt;

  const DuesStatus({
    required this.balance,
    required this.threshold,
    required this.blocked,
    required this.amountToUnblock,
    this.lifetimeAccrued = 0.0,
    this.lifetimePaid = 0.0,
    this.lastPaidAt,
  });

  double get progress =>
      threshold <= 0 ? 0.0 : (balance / threshold).clamp(0.0, 1.0);

  double get remainingBeforeBlock =>
      (threshold - balance).clamp(0.0, threshold);

  factory DuesStatus.fromJson(Map<String, dynamic> json) {
    return DuesStatus(
      balance: (json['balance'] as num? ?? 0).toDouble(),
      threshold: (json['threshold'] as num? ?? 100).toDouble(),
      blocked: json['blocked'] == true,
      amountToUnblock: (json['amountToUnblock'] as num? ?? 0).toDouble(),
      lifetimeAccrued: (json['lifetimeAccrued'] as num? ?? 0).toDouble(),
      lifetimePaid: (json['lifetimePaid'] as num? ?? 0).toDouble(),
      lastPaidAt: _parseDate(json['lastPaidAt']),
    );
  }
}

class DuesLedgerEntry {
  final int id;
  final String type; // ACCRUAL or PAYMENT
  final double amount; // +ve accrual, -ve payment
  final double balanceAfter;
  final String note;
  final DateTime? createdAt;
  final int? rideId;
  final String? rideKind; // POOLED or DIRECT

  const DuesLedgerEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.note,
    this.createdAt,
    this.rideId,
    this.rideKind,
  });

  bool get isPayment => type == 'PAYMENT';

  factory DuesLedgerEntry.fromJson(Map<String, dynamic> json) {
    return DuesLedgerEntry(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: json['type']?.toString() ?? 'ACCRUAL',
      amount: (json['amount'] as num? ?? 0).toDouble(),
      balanceAfter: (json['balanceAfter'] as num? ?? 0).toDouble(),
      note: json['note']?.toString() ?? '',
      createdAt: _parseDate(json['createdAt']),
      rideId: (json['rideId'] as num?)?.toInt(),
      rideKind: json['rideKind']?.toString(),
    );
  }
}

class DuesOrder {
  final String orderId;
  final int amountPaise;
  final double amount;
  final String currency;
  final String razorpayKeyId;

  const DuesOrder({
    required this.orderId,
    required this.amountPaise,
    required this.amount,
    required this.currency,
    required this.razorpayKeyId,
  });

  factory DuesOrder.fromJson(Map<String, dynamic> json) {
    return DuesOrder(
      orderId: json['orderId']?.toString() ?? '',
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      amount: (json['amount'] as num? ?? 0).toDouble(),
      currency: json['currency']?.toString() ?? 'INR',
      razorpayKeyId: json['razorpayKeyId']?.toString() ?? '',
    );
  }
}

class EarningsSummary {
  final double gross;
  final double platformFee;
  final double net;
  final int rideCount;

  const EarningsSummary({
    required this.gross,
    required this.platformFee,
    required this.net,
    required this.rideCount,
  });

  factory EarningsSummary.fromJson(Map<String, dynamic> json) {
    return EarningsSummary(
      gross: (json['gross'] as num? ?? 0).toDouble(),
      platformFee: (json['platformFee'] as num? ?? 0).toDouble(),
      net: (json['net'] as num? ?? 0).toDouble(),
      rideCount: (json['rideCount'] as num?)?.toInt() ?? 0,
    );
  }
}

DateTime? _parseDate(dynamic val) {
  if (val == null) return null;
  if (val is DateTime) return val.toLocal();
  if (val is List && val.length >= 3) {
    final y = (val[0] as num?)?.toInt() ?? 2000;
    final m = (val[1] as num?)?.toInt() ?? 1;
    final d = (val[2] as num?)?.toInt() ?? 1;
    final h = val.length > 3 ? (val[3] as num?)?.toInt() ?? 0 : 0;
    final min = val.length > 4 ? (val[4] as num?)?.toInt() ?? 0 : 0;
    final s = val.length > 5 ? (val[5] as num?)?.toInt() ?? 0 : 0;
    return DateTime(y, m, d, h, min, s).toLocal();
  }
  final parsed = DateTime.tryParse(val.toString());
  return parsed?.isUtc == true ? parsed!.toLocal() : parsed;
}
