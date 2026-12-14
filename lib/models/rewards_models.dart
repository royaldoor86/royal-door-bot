import 'package:cloud_firestore/cloud_firestore.dart';
import '../constants/rewards_constants.dart';

/// حالات المكافآت المختلفة
enum RewardsStatus { active, completed, expired, cancelled }

/// نموذج المكافأة النشطة
class ActiveReward {
  final String id;
  final String userId;
  final String packageName;
  final double totalReward;
  final double dailyReward;
  final double rewardAmount;
  final DateTime startTime;
  final DateTime endTime;
  final DateTime? lastRewardDate;
  final RewardsStatus status;
  final String paymentMethod; // 'points' or 'stars'
  final Map<String, dynamic>? metadata;

  ActiveReward({
    required this.id,
    required this.userId,
    required this.packageName,
    required this.totalReward,
    required this.dailyReward,
    required this.rewardAmount,
    required this.startTime,
    required this.endTime,
    this.lastRewardDate,
    required this.status,
    required this.paymentMethod,
    this.metadata,
  });

  factory ActiveReward.fromMap(Map<String, dynamic> data, String id) {
    double parseDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is num) return value.toDouble();
      if (value is String) {
        return double.tryParse(value.replaceAll('%', '')) ?? 0.0;
      }
      return 0.0;
    }

    return ActiveReward(
      id: id,
      userId: data[RewardsConstants.fieldUserId] ?? '',
      packageName: data['packageName'] ?? '',
      totalReward: parseDouble(data['totalReward'] ??
          data[RewardsConstants.fieldTotalReward] ??
          data['total_reward']),
      dailyReward: parseDouble(data['dailyReward'] ??
          data[RewardsConstants.fieldDailyReward] ??
          data['daily_reward']),
      rewardAmount: parseDouble(data['rewardAmount'] ??
          data[RewardsConstants.fieldHarvestAmount] ??
          data['reward_amount']),
      startTime: (data['startTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      endTime: (data['endTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      lastRewardDate: (data['lastHarvestDate'] as Timestamp? ??
              data['lastRewardDate'] as Timestamp?)
          ?.toDate(),
      status: _parseStatus(data[RewardsConstants.fieldStatus] ?? true),
      paymentMethod: data['paymentMethod'] ?? RewardsConstants.currencyGems,
      metadata: data['metadata'],
    );
  }

  static RewardsStatus _parseStatus(dynamic status) {
    if (status is String) {
      switch (status.toLowerCase()) {
        case 'active':
          return RewardsStatus.active;
        case 'completed':
          return RewardsStatus.completed;
        case 'expired':
          return RewardsStatus.expired;
        case 'cancelled':
          return RewardsStatus.cancelled;
        default:
          return RewardsStatus.active;
      }
    } else if (status is bool) {
      return status ? RewardsStatus.active : RewardsStatus.completed;
    }
    return RewardsStatus.active;
  }

  Map<String, dynamic> toMap() {
    return {
      RewardsConstants.fieldUserId: userId,
      'packageName': packageName,
      RewardsConstants.fieldTotalReward: totalReward,
      RewardsConstants.fieldDailyReward: dailyReward,
      RewardsConstants.fieldHarvestAmount: rewardAmount,
      'startTime': Timestamp.fromDate(startTime),
      'endTime': Timestamp.fromDate(endTime),
      'lastRewardDate':
          lastRewardDate != null ? Timestamp.fromDate(lastRewardDate!) : null,
      RewardsConstants.fieldStatus: status.name,
      'paymentMethod': paymentMethod,
      'metadata': metadata,
      'lastUpdated': FieldValue.serverTimestamp(),
    };
  }

  // حساب الأيام المتبقية
  int get remainingDays {
    final now = DateTime.now();
    if (now.isAfter(endTime)) return 0;
    return endTime.difference(now).inDays + 1;
  }

  // حساب الأيام المنقضية
  int get elapsedDays {
    final now = DateTime.now();
    if (now.isBefore(startTime)) return 0;
    return now.difference(startTime).inDays;
  }

  // حساب إجمالي الأيام للمكافأة
  int get totalDays {
    return endTime.difference(startTime).inDays;
  }

  // حساب المكافآت المكتسبة حتى الآن (محسن)
  double get earnedReward {
    final now = DateTime.now();
    if (now.isBefore(startTime)) return 0.0;
    if (now.isAfter(endTime) || status == RewardsStatus.completed) {
      return totalReward;
    }

    final totalDuration = endTime.difference(startTime);
    final elapsedDuration = now.difference(startTime);

    if (totalDuration.inDays <= 0) return 0.0;

    // حساب النسبة الزمنية المنقضية بدقة أكبر
    final elapsedRatio =
        elapsedDuration.inMilliseconds / totalDuration.inMilliseconds;

    // التأكد من أن النسبة لا تتجاوز 1.0
    final clampedRatio = elapsedRatio.clamp(0.0, 1.0);

    return (totalReward * clampedRatio).clamp(0.0, totalReward);
  }

  // حساب المكافآت المتبقية
  double get remainingReward =>
      (totalReward - earnedReward).clamp(0.0, totalReward);

  // حساب المكافآت اليومية الحالية
  double get currentDailyReward {
    if (isExpired || isCompleted) return 0.0;
    return dailyReward;
  }

  // نسبة الإنجاز
  double get progressPercentage {
    final totalDays = endTime.difference(startTime).inDays;
    if (totalDays <= 0) return 100.0;

    final elapsedDays = DateTime.now().difference(startTime).inDays;
    return ((elapsedDays / totalDays) * 100).clamp(0.0, 100.0);
  }

  // نسبة التقدم (0.0 إلى 1.0)
  double get progress => progressPercentage / 100;

  // التحقق من حالة المكافأة
  bool get isExpired =>
      DateTime.now().isAfter(endTime) && status != RewardsStatus.completed;
  bool get isCompleted => status == RewardsStatus.completed;
  bool get isActive => status == RewardsStatus.active;
  bool get canCancel => isActive && !isExpired;

  // معلومات إضافية للعرض
  String get statusText {
    switch (status) {
      case RewardsStatus.active:
        return isExpired ? 'منتهي الصلاحية' : 'نشط';
      case RewardsStatus.completed:
        return 'مكتمل';
      case RewardsStatus.expired:
        return 'منتهي الصلاحية';
      case RewardsStatus.cancelled:
        return 'ملغي';
    }
  }

  String get timeRemainingText {
    if (isExpired) return 'انتهى';
    if (isCompleted) return 'مكتمل';

    final days = remainingDays;
    if (days == 0) return 'اليوم';
    if (days == 1) return 'يوم واحد';
    if (days < 7) return '$days أيام';
    if (days < 30) return '${(days / 7).round()} أسابيع';
    return '${(days / 30).round()} أشهر';
  }

  ActiveReward copyWith({
    String? id,
    String? userId,
    String? packageName,
    double? totalReward,
    double? dailyReward,
    double? rewardAmount,
    DateTime? startTime,
    DateTime? endTime,
    DateTime? lastRewardDate,
    RewardsStatus? status,
    String? paymentMethod,
    Map<String, dynamic>? metadata,
  }) {
    return ActiveReward(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      packageName: packageName ?? this.packageName,
      totalReward: totalReward ?? this.totalReward,
      dailyReward: dailyReward ?? this.dailyReward,
      rewardAmount: rewardAmount ?? this.rewardAmount,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      lastRewardDate: lastRewardDate ?? this.lastRewardDate,
      status: status ?? this.status,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// نموذج المكافأة المكتملة داخل التطبيق
class CompletedReward {
  final String id;
  final String userId;
  final String packageName;
  final double totalReward;
  final DateTime completedAt;
  final Map<String, dynamic>? metadata;

  CompletedReward({
    required this.id,
    required this.userId,
    required this.packageName,
    required this.totalReward,
    required this.completedAt,
    this.metadata,
  });

  factory CompletedReward.fromMap(Map<String, dynamic> data, String id) {
    final rawReward = data[RewardsConstants.fieldTotalReward];
    final reward = rawReward is num
        ? rawReward.toDouble()
        : double.tryParse('$rawReward') ?? 0.0;
    return CompletedReward(
      id: id,
      userId: data[RewardsConstants.fieldUserId] ?? '',
      packageName: data['packageName'] ?? '',
      totalReward: reward,
      completedAt:
          (data['completedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      metadata: data['metadata'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      RewardsConstants.fieldUserId: userId,
      'packageName': packageName,
      RewardsConstants.fieldTotalReward: totalReward,
      'completedAt': Timestamp.fromDate(completedAt),
      'metadata': metadata,
      'lastUpdated': FieldValue.serverTimestamp(),
    };
  }
}

/// نموذج إحصائيات مستخدم المكافآت
class RewardsUserStats {
  final String userId;
  final int totalRewards;
  final int activeRewards;
  final int completedRewards;
  final double totalRewardedAmount;
  final double totalEarned;
  final double currentBalance;
  final DateTime lastActivity;
  final Map<String, dynamic>? metadata;

  RewardsUserStats({
    required this.userId,
    required this.totalRewards,
    required this.activeRewards,
    required this.completedRewards,
    required this.totalRewardedAmount,
    required this.totalEarned,
    required this.currentBalance,
    required this.lastActivity,
    this.metadata,
  });

  factory RewardsUserStats.fromMap(Map<String, dynamic> data) {
    double parseDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? 0.0;
      return 0.0;
    }

    return RewardsUserStats(
      userId: data[RewardsConstants.fieldUserId] ?? '',
      totalRewards: data['totalRewards'] ?? data['totalHarvests'] ?? 0,
      activeRewards: data['activeRewards'] ?? data['activeHarvests'] ?? 0,
      completedRewards:
          data['completedRewards'] ?? data['completedHarvests'] ?? 0,
      totalRewardedAmount: parseDouble(
          data['totalRewardedAmount'] ?? data['totalHarvestedAmount']),
      totalEarned: parseDouble(data['totalEarned']),
      currentBalance: parseDouble(data['currentBalance']),
      lastActivity:
          (data['lastActivity'] as Timestamp?)?.toDate() ?? DateTime.now(),
      metadata: data['metadata'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      RewardsConstants.fieldUserId: userId,
      'totalRewards': totalRewards,
      'activeRewards': activeRewards,
      'completedRewards': completedRewards,
      'totalRewardedAmount': totalRewardedAmount,
      'totalEarned': totalEarned,
      'currentBalance': currentBalance,
      'lastActivity': Timestamp.fromDate(lastActivity),
      'metadata': metadata,
      'lastUpdated': FieldValue.serverTimestamp(),
    };
  }

  // حسابات إضافية
  bool get hasActiveRewards => activeRewards > 0;
}

/// نموذج تقرير النظام
class RewardsSystemReport {
  final DateTime reportDate;
  final int totalUsers;
  final int activeUsers;
  final int totalRewards;
  final int activeRewards;
  final int completedRewards;
  final double totalRewardedAmount;
  final double totalEarned;
  final Map<String, int> rewardsByPackage;
  final Map<String, double> earningsByCurrency;
  final Map<String, dynamic>? metadata;

  RewardsSystemReport({
    required this.reportDate,
    required this.totalUsers,
    required this.activeUsers,
    required this.totalRewards,
    required this.activeRewards,
    required this.completedRewards,
    required this.totalRewardedAmount,
    required this.totalEarned,
    required this.rewardsByPackage,
    required this.earningsByCurrency,
    this.metadata,
  });

  factory RewardsSystemReport.fromMap(Map<String, dynamic> data) {
    double parseDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? 0.0;
      return 0.0;
    }

    return RewardsSystemReport(
      reportDate:
          (data['reportDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      totalUsers: data['totalUsers'] ?? 0,
      activeUsers: data['activeUsers'] ?? 0,
      totalRewards: data['totalRewards'] ?? data['totalHarvests'] ?? 0,
      activeRewards: data['activeRewards'] ?? data['activeHarvests'] ?? 0,
      completedRewards:
          data['completedRewards'] ?? data['completedHarvests'] ?? 0,
      totalRewardedAmount: parseDouble(
          data['totalRewardedAmount'] ?? data['totalHarvestedAmount']),
      totalEarned: parseDouble(data['totalEarned']),
      rewardsByPackage: Map<String, int>.from(
          data['rewardsByPackage'] ?? data['harvestsByPackage'] ?? {}),
        earningsByCurrency: (data['earningsByCurrency'] as Map? ?? {})
          .map<String, double>(
            (key, value) => MapEntry(key.toString(), parseDouble(value))),
      metadata: data['metadata'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'reportDate': Timestamp.fromDate(reportDate),
      'totalUsers': totalUsers,
      'activeUsers': activeUsers,
      'totalRewards': totalRewards,
      'activeRewards': activeRewards,
      'completedRewards': completedRewards,
      'totalRewardedAmount': totalRewardedAmount,
      'totalEarned': totalEarned,
      'rewardsByPackage': rewardsByPackage,
      'earningsByCurrency': earningsByCurrency,
      'metadata': metadata,
      'lastUpdated': FieldValue.serverTimestamp(),
    };
  }

  // حسابات إضافية
  double get completionRate =>
      totalRewards > 0 ? (completedRewards / totalRewards) * 100 : 0.0;
  double get activeUserRate =>
      totalUsers > 0 ? (activeUsers / totalUsers) * 100 : 0.0;
  double get averageReward =>
      totalUsers > 0 ? totalRewardedAmount / totalUsers : 0.0;
  double get averageEarnings =>
      activeUsers > 0 ? totalEarned / activeUsers : 0.0;
}

/// استثناءات نظام المكافآت
class RewardsException implements Exception {
  final String message;
  final String code;
  final Map<String, dynamic>? data;

  RewardsException(this.message, {this.code = 'UNKNOWN_ERROR', this.data});

  @override
  String toString() => 'RewardsException: $code - $message';
}

/// أخطاء محددة لنظام المكافآت
class InsufficientFundsException extends RewardsException {
  InsufficientFundsException(String currency, double required, double available)
      : super(
          'الرصيد غير كافي. مطلوب: $required $currency، متوفر: $available $currency',
          code: 'INSUFFICIENT_FUNDS',
          data: {
            'required': required,
            'available': available,
            'currency': currency
          },
        );
}

class RewardNotFoundException extends RewardsException {
  RewardNotFoundException(String rewardId)
      : super(
          'المكافأة غير موجودة: $rewardId',
          code: 'REWARD_NOT_FOUND',
          data: {'rewardId': rewardId},
        );
}

class InvalidRewardStatusException extends RewardsException {
  InvalidRewardStatusException(String currentStatus, String requiredStatus)
      : super(
          'حالة المكافأة غير صحيحة. الحالية: $currentStatus، المطلوبة: $requiredStatus',
          code: 'INVALID_STATUS',
          data: {'current': currentStatus, 'required': requiredStatus},
        );
}

/// نموذج إنجاز المكافآت
class RewardAchievement {
  final String id;
  final String userId;
  final String title;
  final String description;
  final String icon;
  final int rewardGems;
  final DateTime unlockedAt;
  final bool isClaimed;

  RewardAchievement({
    required this.id,
    required this.userId,
    required this.title,
    required this.description,
    required this.icon,
    required this.rewardGems,
    required this.unlockedAt,
    this.isClaimed = false,
  });

  factory RewardAchievement.fromMap(Map<String, dynamic> data, String id) {
    return RewardAchievement(
      id: id,
      userId: data['userId'] ?? '',
      title: data['title'] ?? '',
      description: data['description'] ?? '',
      icon: data['icon'] ?? '',
      rewardGems: data['rewardGems'] ?? 0,
      unlockedAt:
          (data['unlockedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isClaimed: data['isClaimed'] ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'title': title,
      'description': description,
      'icon': icon,
      'rewardGems': rewardGems,
      'unlockedAt': Timestamp.fromDate(unlockedAt),
      'isClaimed': isClaimed,
    };
  }
}

/// إعدادات نظام المكافآت
class RewardsSettings {
  final double minReward;
  final double maxReward;
  final double dailyRewardRate;
  final int maxActiveRewards;
  final int rewardDurationDays;
  final Map<String, dynamic> packageConfigs;
  final Map<String, dynamic>? metadata;

  RewardsSettings({
    required this.minReward,
    required this.maxReward,
    required this.dailyRewardRate,
    required this.maxActiveRewards,
    required this.rewardDurationDays,
    required this.packageConfigs,
    this.metadata,
  });

  factory RewardsSettings.fromMap(Map<String, dynamic> data) {
    double parseDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? 0.0;
      return 0.0;
    }

    return RewardsSettings(
      minReward: parseDouble(data['minReward'] ?? data['minHarvest'] ?? 100),
      maxReward: parseDouble(data['maxReward'] ?? data['maxHarvest'] ?? 10000),
      dailyRewardRate: parseDouble(data['dailyRewardRate'] ??
          data['daily_reward_rate'] ??
          data['dailyRewardRate'] ??
          0.01),
      maxActiveRewards:
          data['maxActiveRewards'] ?? data['maxActiveHarvests'] ?? 5,
      rewardDurationDays:
          data['rewardDurationDays'] ?? data['harvestDurationDays'] ?? 30,
      packageConfigs: data['packageConfigs'] ?? {},
      metadata: data['metadata'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'minReward': minReward,
      'maxReward': maxReward,
      'dailyRewardRate': dailyRewardRate,
      'maxActiveRewards': maxActiveRewards,
      'rewardDurationDays': rewardDurationDays,
      'packageConfigs': packageConfigs,
      'metadata': metadata,
      'lastUpdated': FieldValue.serverTimestamp(),
    };
  }

  // التحقق من صحة مبلغ المكافأة
  bool isValidRewardAmount(double amount) {
    return amount >= minReward && amount <= maxReward;
  }

}

/// نموذج حزمة المكافآت
class RewardPackage {
  final String id;
  final String name;
  final String description;
  final double cost;
  final double dailyReward;
  final double totalReward;
  final int durationDays;
  final String currency;
  final bool isActive;
  final int sortOrder;
  final String? iconUrl;
  final Map<String, dynamic>? features;
  final Map<String, dynamic>? metadata;
  final double? conversionStars; // عدد النجوم عند تحويل الباقة بعد 30 يوم

  RewardPackage({
    required this.id,
    required this.name,
    required this.description,
    required this.cost,
    required this.dailyReward,
    required this.totalReward,
    required this.durationDays,
    required this.currency,
    required this.isActive,
    required this.sortOrder,
    this.iconUrl,
    this.features,
    this.metadata,
    this.conversionStars,
  });

  factory RewardPackage.fromMap(Map<String, dynamic> data, String id) {
    double parseDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? 0.0;
      return 0.0;
    }

    return RewardPackage(
      id: id,
      name: data['name'] ?? '',
      description: data['description'] ?? '',
        cost: parseDouble(data['gems'] ?? data['cost']),
      dailyReward: parseDouble(
          data['dailyReward'] ??
            data[RewardsConstants.fieldDailyReward] ??
            data['daily_reward']),
      totalReward: parseDouble(
          data['totalReward'] ??
            data[RewardsConstants.fieldTotalReward] ??
            data['total_reward']),
      durationDays: data['durationDays'] ?? 30,
        currency: data['currency'] ?? 'loyaltyGems',
      isActive: data['isActive'] ?? true,
      sortOrder: data['sortOrder'] ?? 0,
      iconUrl: data['iconUrl'],
      features: data['features'],
      metadata: data['metadata'],
      conversionStars: parseDouble(data['conversion_stars']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'description': description,
      'cost': cost,
      RewardsConstants.fieldDailyReward: dailyReward,
      RewardsConstants.fieldTotalReward: totalReward,
      'durationDays': durationDays,
      'currency': currency,
      'isActive': isActive,
      'sortOrder': sortOrder,
      'iconUrl': iconUrl,
      'features': features,
      'metadata': metadata,
      'conversion_stars': conversionStars,
      'lastUpdated': FieldValue.serverTimestamp(),
    };
  }

  // حسابات إضافية
  double get yieldPercentage => cost > 0 ? (totalReward / cost) * 100 : 0.0;
  double get dailyYieldPercentage =>
      cost > 0 ? (dailyReward / cost) * 100 : 0.0;
  String get currencyText =>
      (currency == 'points' || currency == 'diamonds') ? 'نقاط' : 'نجوم';
  bool get isAvailable => isActive && cost > 0;
}
