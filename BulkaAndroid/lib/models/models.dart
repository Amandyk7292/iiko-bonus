part of '../main.dart';

class OtpRequestResult {
  const OtpRequestResult({
    this.error,
    this.errorCode,
    this.whatsappUrl,
    this.whatsappPhone,
    this.deliveryMode,
    this.nextStep,
    this.channel,
    this.codeLength = 4,
    this.retryAfterSeconds = 0,
  });

  final String? error;
  final String? errorCode;
  final String? whatsappUrl;
  final String? whatsappPhone;
  final String? deliveryMode;
  final String? nextStep;
  final String? channel;
  final int codeLength;
  final int retryAfterSeconds;

  bool get isAutomatic => deliveryMode == 'automatic';

  bool get isSmsLink => deliveryMode == 'sms_link' && channel == 'sms';

  bool get isSuccess => error == null;

  bool get isPasswordResetRateLimited =>
      errorCode == 'PASSWORD_RESET_RATE_LIMITED';
}

class ProfileResponse {
  const ProfileResponse({
    required this.success,
    required this.exists,
    required this.customer,
    required this.transactions,
    this.error,
    this.message,
    this.accessToken,
    this.refreshToken,
    this.refreshExpiresAt,
    this.registrationToken,
    this.welcomeAward = 0,
  });

  final bool success;
  final bool exists;
  final Customer? customer;
  final List<BonusTransaction> transactions;
  final String? error;
  final String? message;
  final String? accessToken;
  final String? refreshToken;
  final String? refreshExpiresAt;
  final String? registrationToken;
  final int welcomeAward;

  factory ProfileResponse.fromJson(Map<String, dynamic> json) {
    final transactions = json['transactions'];
    return ProfileResponse(
      welcomeAward: json['welcomeAward'] == 3000 ? 3000 : 0,
      success: json['success'] != false,
      exists: json['exists'] == true,
      customer: json['customer'] is Map
          ? Customer.fromJson(_asMap(json['customer']))
          : null,
      transactions: transactions is List
          ? transactions
                .map((item) => BonusTransaction.fromJson(_asMap(item)))
                .toList()
          : const [],
      error: _nullableString(json['error']),
      message: _nullableString(json['message']),
      accessToken: _nullableString(json['accessToken']),
      refreshToken: _nullableString(json['refreshToken']),
      refreshExpiresAt: _nullableString(json['refreshExpiresAt']),
      registrationToken: _nullableString(json['registrationToken']),
    );
  }
}

class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.balance,
    required this.totalSpent,
    required this.createdAt,
    required this.isVip,
    required this.cashbackPercent,
    required this.vipThreshold,
    required this.tier,
    this.lastName,
    this.gender,
    this.birthDate,
    this.email,
    this.region,
    this.avatarKey,
    this.avatarUrl,
    this.emailVerified = false,
    this.isFamilyChild = false,
    this.family,
    this.personalBonusBalance,
  });

  final String id;
  final String name;
  final String phone;
  final double balance;
  final double totalSpent;
  final String createdAt;
  final bool isVip;
  final int cashbackPercent;
  final int vipThreshold;
  final Tier? tier;
  final String? lastName;
  final String? gender;
  final String? birthDate;
  final String? email;
  final String? region;
  final String? avatarKey;
  final String? avatarUrl;
  final bool emailVerified;
  final bool isFamilyChild;
  final Map<String, dynamic>? family;
  final double? personalBonusBalance;

  factory Customer.fromJson(Map<String, dynamic> json) {
    final rawTier =
        json['tier'] ??
        json['loyaltyTier'] ??
        json['loyalty_tier'] ??
        json['loyalty'];
    var tierJson = _asMap(rawTier);
    if (tierJson.isEmpty && rawTier is String && rawTier.trim().isNotEmpty) {
      tierJson = {
        'name': rawTier,
        'percent': json['cashbackPercent'] ?? json['cashback_percent'],
        'progress': json['tierProgress'] ?? json['tier_progress'],
        'level': json['tierLevel'] ?? json['tier_level'],
        'nextTier': json['nextTier'] ?? json['next_tier'],
        'remaining': json['tierRemaining'] ?? json['tier_remaining'],
        'allTiers': json['allTiers'] ?? json['all_tiers'] ?? json['tiers'],
      };
    }
    final parsedTier = tierJson.isEmpty ? null : Tier.fromJson(tierJson);
    return Customer(
      id: _asString(json['id']),
      name: _asString(json['name']),
      phone: _asString(json['phone']),
      balance: _asDouble(json['balance']),
      totalSpent: _asDouble(
        json['total_spent'] ?? json['totalSpent'] ?? json['lifetimeSpent'],
      ),
      createdAt: _asString(json['created_at'] ?? json['createdAt']),
      isVip: json['isVip'] == true || json['is_vip'] == true,
      cashbackPercent: _asInt(
        json['cashbackPercent'] ??
            json['cashback_percent'] ??
            parsedTier?.percent,
      ),
      vipThreshold: _asInt(json['vipThreshold'] ?? json['vip_threshold']),
      tier: parsedTier,
      lastName: _nullableString(json['last_name'] ?? json['lastName']),
      gender: _nullableString(json['gender']),
      birthDate: _nullableString(json['birth_date'] ?? json['birthdate']),
      email: _nullableString(json['email']),
      region: _nullableString(json['region']),
      avatarKey: _nullableString(json['avatar_key'] ?? json['avatarKey']),
      avatarUrl: _nullableString(json['avatar_url'] ?? json['avatarUrl']),
      emailVerified:
          json['emailVerified'] == true || json['email_verified'] == true,
      isFamilyChild: json['isFamilyChild'] == true,
      family: json['family'] is Map ? _asMap(json['family']) : null,
      personalBonusBalance: json['personal_bonus_balance'] == null
          ? null
          : _asDouble(json['personal_bonus_balance']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'balance': balance,
    'total_spent': totalSpent,
    'created_at': createdAt,
    'isVip': isVip,
    'cashbackPercent': cashbackPercent,
    'vipThreshold': vipThreshold,
    'tier': tier?.toJson(),
    'last_name': lastName,
    'gender': gender,
    'birth_date': birthDate,
    'email': email,
    'region': region,
    'avatar_key': avatarKey,
    'avatar_url': avatarUrl,
    'email_verified': emailVerified,
    'isFamilyChild': isFamilyChild,
    'family': family,
    'personal_bonus_balance': personalBonusBalance,
  };

  Customer copyWith({
    Tier? tier,
    String? avatarKey,
    String? avatarUrl,
    bool clearAvatarUrl = false,
  }) {
    return Customer(
      id: id,
      name: name,
      phone: phone,
      balance: balance,
      totalSpent: totalSpent,
      createdAt: createdAt,
      isVip: isVip,
      cashbackPercent: tier?.percent ?? cashbackPercent,
      vipThreshold: vipThreshold,
      tier: tier ?? this.tier,
      lastName: lastName,
      gender: gender,
      birthDate: birthDate,
      email: email,
      region: region,
      avatarKey: avatarKey ?? this.avatarKey,
      avatarUrl: clearAvatarUrl ? null : avatarUrl ?? this.avatarUrl,
      emailVerified: emailVerified,
      isFamilyChild: isFamilyChild,
      family: family,
      personalBonusBalance: personalBonusBalance,
    );
  }
}

class TierItem {
  const TierItem({
    required this.name,
    required this.percent,
    this.code = '',
    this.threshold = 0,
    this.localizedNames = const {},
  });
  final String code;
  final String name;
  final int percent;
  final double threshold;
  final Map<String, String> localizedNames;

  String get localizedName =>
      localizedNames[AppLang.current] ?? localizeTierName(name);

  factory TierItem.fromJson(Map<String, dynamic> json) {
    final names = _localizedLabels(json, 'name');
    return TierItem(
      code: _asString(json['code']),
      name: _localizedFallback(json['name'], names),
      percent: _asInt(
        json['percent'] ?? json['cashbackPercent'] ?? json['cashback_percent'],
      ),
      threshold: _asDouble(
        json['threshold'] ??
            json['minSpend'] ??
            json['min_spend'] ??
            json['minSpent'] ??
            json['min_spent'],
      ),
      localizedNames: names,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'percent': percent,
    if(code.isNotEmpty) 'code':code,
    'threshold': threshold,
    for (final entry in localizedNames.entries)
      'name_${entry.key}': entry.value,
  };
}

class Tier {
  const Tier({
    this.code = 'bronze',
    this.backgroundImageUrl,
    required this.name,
    required this.percent,
    required this.remaining,
    required this.progress,
    this.level = 1,
    this.allTiers = const [],
    this.nextTier,
    this.nextTh,
    this.nextPercent,
    this.localizedNames = const {},
    this.localizedNextTierNames = const {},
  });

  final String code;
  final String? backgroundImageUrl;
  final String name;
  final int percent;
  final String? nextTier;
  final int? nextTh;
  final int? nextPercent;
  final double remaining;
  final double progress;
  final int level;
  final List<TierItem> allTiers;
  final Map<String, String> localizedNames;
  final Map<String, String> localizedNextTierNames;

  String get localizedName =>
      localizedNames[AppLang.current] ?? localizeTierName(name);

  String? get localizedNextTier {
    final translated = localizedNextTierNames[AppLang.current];
    if (translated != null && translated.trim().isNotEmpty) return translated;
    final value = nextTier?.trim();
    return value == null || value.isEmpty ? null : localizeTierName(value);
  }

  double get progressFraction {
    if (!progress.isFinite) return 0;
    return (progress > 1 ? progress / 100 : progress).clamp(0, 1);
  }

  factory Tier.fromJson(Map<String, dynamic> json) {
    final currentTier = _asMap(json['currentTier'] ?? json['current_tier']);
    final source = currentTier.isEmpty ? json : {...json, ...currentTier};
    final rawList =
        json['allTiers'] ??
        json['all_tiers'] ??
        json['tiers'] ??
        json['levels'];
    final list = rawList is List
        ? rawList
              .map(
                (e) => e is Map
                    ? TierItem.fromJson(_asMap(e))
                    : const TierItem(name: '', percent: 0),
              )
              .where((e) => e.name.isNotEmpty)
              .toList()
        : const <TierItem>[];
    final names = _localizedLabels(source, 'name');
    final rawNext =
        source['nextTierInfo'] ??
        source['next_tier_info'] ??
        source['nextTier'] ??
        source['next_tier'];
    final nextJson = _asMap(rawNext);
    final nextNames = nextJson.isNotEmpty
        ? _localizedLabels(nextJson, 'name')
        : _localizedLabels(source, 'nextTier', snakeName: 'next_tier');
    final rawProgress = source['progress'];
    final progressJson = _asMap(rawProgress);

    return Tier(
      code: _asString(source['code'], fallback: 'bronze'),
      backgroundImageUrl: _nullableString(
        source['backgroundImageUrl'] ?? source['background_image_url'],
      ),
      name: _localizedFallback(source['name'], names),
      percent: _asInt(
        source['percent'] ??
            source['cashbackPercent'] ??
            source['cashback_percent'],
      ),
      nextTier: nextJson.isNotEmpty
          ? _localizedFallback(nextJson['name'], nextNames)
          : _nullableString(rawNext),
      nextTh: _nullableInt(
        source['nextTh'] ?? source['next_th'] ?? source['nextThreshold'] ?? nextJson['minSpend'] ?? nextJson['threshold'],
      ),
      nextPercent: nextJson.isEmpty
          ? null
          : _nullableInt(
              nextJson['percent'] ??
                  nextJson['cashbackPercent'] ??
                  nextJson['cashback_percent'],
            ),
      remaining: _asDouble(
        source['remaining'] ??
            source['amountToNext'] ??
            source['amount_to_next'] ??
            source['spendRemaining'],
      ),
      progress: _asDouble(
        progressJson['percent'] ??
            progressJson['value'] ??
            rawProgress ??
            source['progressPercent'] ??
            source['progress_percent'],
      ),
      level: _asInt(
        source['level'] ?? source['currentLevel'] ?? source['current_level'],
        fallback: 1,
      ),
      allTiers: list,
      localizedNames: names,
      localizedNextTierNames: nextNames,
    );
  }

  Map<String, dynamic> toJson() => {
    'code': code,
    'backgroundImageUrl': backgroundImageUrl,
    'name': name,
    'percent': percent,
    'nextTier': nextTier,
    'nextTh': nextTh,
    'nextPercent': nextPercent,
    'remaining': remaining,
    'progress': progress,
    'level': level,
    'allTiers': allTiers.map((e) => e.toJson()).toList(),
    for (final entry in localizedNames.entries)
      'name_${entry.key}': entry.value,
    for (final entry in localizedNextTierNames.entries)
      'next_tier_${entry.key}': entry.value,
  };
}

class BonusTransaction {
  const BonusTransaction({
    required this.id,
    required this.customerId,
    required this.type,
    required this.amount,
    required this.timestamp,
    this.orderId,
    this.orderTotal,
    this.items,
  });

  final String id;
  final String customerId;
  final String? orderId;
  final String type;
  final double amount;
  final double? orderTotal;
  final String timestamp;
  final List<dynamic>? items;

  bool get isEarning => const {
    'deposit',
    'manual_deposit',
    'earning',
  }.contains(type.toLowerCase());

  bool get isLentaPost => isEarning && (orderId ?? '').startsWith('LENTA-POST-');
  bool get isLentaLike => isEarning && !isLentaPost &&
      (orderId ?? '').startsWith('LENTA-') && !orderId!.startsWith('LENTA-RETURN-');

  bool get isWalkingReward =>
      RegExp(r'^WALKING-\d{4}-\d{2}-\d{2}-').hasMatch(orderId ?? '');

  String? get walkingDate => isWalkingReward ? orderId!.substring(8, 18) : null;

  String get label {
    if (isLentaPost) return 'tx_lenta_post'.tr;
    if (isLentaLike) return 'tx_lenta_like'.tr;
    if (isWalkingReward) return 'tx_walking_reward'.tr;
    return localizeTransactionType(type, isEarning: isEarning);
  }

  factory BonusTransaction.fromJson(Map<String, dynamic> json) {
    return BonusTransaction(
      id: _asString(json['id']),
      customerId: _asString(json['customer_id'] ?? json['customerId']),
      orderId: _nullableString(json['order_id'] ?? json['orderId']),
      type: _asString(json['type']),
      amount: _asDouble(json['amount']),
      orderTotal: _nullableDouble(json['order_total'] ?? json['orderTotal']),
      timestamp: _asString(json['timestamp']),
      items: json['items'] != null ? List<dynamic>.from(json['items']) : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'customer_id': customerId,
    'order_id': orderId,
    'type': type,
    'amount': amount,
    'order_total': orderTotal,
    'timestamp': timestamp,
    'items': items,
  };
}
