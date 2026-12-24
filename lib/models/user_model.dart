import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String uid;
  final String royalId;
  final String name;
  final String email;
  final String profilePic;
  final int points;
  final int stars;
  final int agencyGems;
  final int agencyStars;
  final int agencyCoins;
  final int userLevel;
  final int accountLevel;
  final int royalXP;
  final String bio;
  final String country;
  final String gender;
  final String zodiac;
  final String phoneNumber;
  final List<String> friends;
  final List<String> partners;
  final List<String> profileLikes;
  final List<String> following;
  final List<String> followers;
  final List<String> blockedUsers;
  final List<String> tags;
  final List<String> privileges;
  final int? age;
  final DateTime? birthDate;
  final DateTime? createdAt; // إضافة تاريخ الإنشاء
  final int charm;
  final int contribution;
  final String nobleLevel;
  final String? voiceBioUrl;
  String? honoraryTitle;
  final bool isOwner;
  final bool isAgent;
  final bool isBanned;
  final bool isVerified;
  final bool isPrivate;
  final bool notificationEnabled;
  final bool soundEnabled;
  final bool phoneVerified;
  final bool showOnlineStatus;
  final bool profileVisibilityPublic;
  final bool isActive;
  final bool isOnline;
  final DateTime? lastSeen;
  final String? currentFrame;
  final String? entryEffect;
  final String? profileCover;
  final String? chatBubble;
  final String? currentMicFrame;
  final String? currentRoyalSeat;
  final String? animatedProfileGif;
  final String? profileDecoGif;
  final String? eliteFrameGif;
  final String? militaryFrameGif;
  final bool vipIncognito;
  final String? familyId;
  final String? familyRole;
  final String? verificationColor;
  final String? activeBadge;
  final String? activeTitleId;
  final String? activeTitleName;
  final String? activeTitleImageUrl;
  final String? activeVehicleUrl;
  final String? activeVehicleType;
  final List<String> inventory; // محفظة المستخدم
  final Map<String, dynamic>? agentData;
  final Map<String, bool> privilegeSettings;
  final Map<String, dynamic> levelRewardsClaimed;

  // معلومات طريقة تسجيل الدخول
  final String? authProvider; // email, google, facebook, phone
  final Map<String, dynamic>?
      authProviderDetails; // تفاصيل إضافية عن طريقة التسجيل
  final List<String>? authProviders; // قائمة جميع طرق تسجيل الدخول المرتبطة
  final String? lastAuthProvider; // آخر طريقة تسجيل دخول مستخدمة
  final DateTime? lastAuthAt; // تاريخ آخر تسجيل دخول

  // معلومات توحيد الحسابات (Account Linking)
  final String? primaryAccountId; // المعرف الأساسي للحساب الموحد
  final List<String>? linkedAccounts; // قائمة معرفات الحسابات المرتبطة
  final Map<String, dynamic>? linkedProviders; // تفاصيل مقدمي الخدمة المرتبطين
  final bool? isPrimaryAccount; // هل هذا هو الحساب الأساسي

  // محفظة مكافآت الولاء الملكية المستقلة
  final int rewardGems;
  final int loyaltyGems;
  final int rewardStars;
  final int loyaltyDinarBalance;

  // حقول المعارك
  final int battleWins;
  final int battleLosses;
  final int voiceRoomWins;
  final int voiceRoomLosses;

  // حقول VIP المطورة
  final String? vipRank;
  final DateTime? vipExpiryDate;

  int get calculatedRoyalLevel {
    return userLevel.clamp(1, 30).toInt();
  }

  bool get isVipActive {
    if (vipExpiryDate == null) return false;
    return vipExpiryDate!.isAfter(DateTime.now());
  }

  /// النقطة الخضراء: isOnline=true و lastSeen خلال آخر 3 دقائق
  /// (يحمي من isOnline عالقة بعد قتل التطبيق فجأة)
  bool get isCurrentlyOnline =>
      isOnline &&
      lastSeen != null &&
      DateTime.now().difference(lastSeen!) <
          const Duration(minutes: 3);

  UserModel({
    required this.uid,
    required this.royalId,
    required this.name,
    required this.email,
    this.profilePic = '',
    this.points = 0,
    this.stars = 0,
    this.agencyGems = 0,
    this.agencyStars = 0,
    this.agencyCoins = 0,
    this.userLevel = 1,
    this.accountLevel = 1,
    this.royalXP = 0,
    this.bio = '',
    this.country = '',
    this.gender = 'غير محدد',
    this.zodiac = '',
    this.phoneNumber = '',
    this.friends = const [],
    this.partners = const [],
    this.profileLikes = const [],
    this.following = const [],
    this.followers = const [],
    this.blockedUsers = const [],
    this.tags = const [],
    this.privileges = const [],
    this.age,
    this.birthDate,
    this.createdAt, // إضافة هنا أيضاً
    this.charm = 0,
    this.contribution = 0,
    this.nobleLevel = 'N1',
    this.voiceBioUrl,
    this.honoraryTitle,
    this.isOwner = false,
    this.isAgent = false,
    this.isBanned = false,
    this.isVerified = false,
    this.isPrivate = false,
    this.notificationEnabled = true,
    this.soundEnabled = true,
    this.phoneVerified = false,
    this.showOnlineStatus = true,
    this.profileVisibilityPublic = true,
    this.isActive = true,
    this.isOnline = false,
    this.lastSeen,
    this.currentFrame,
    this.entryEffect,
    this.profileCover,
    this.chatBubble,
    this.currentMicFrame,
    this.currentRoyalSeat,
    this.animatedProfileGif,
    this.profileDecoGif,
    this.eliteFrameGif,
    this.militaryFrameGif,
    this.vipIncognito = false,
    this.familyId,
    this.familyRole,
    this.verificationColor,
    this.activeBadge,
    this.activeTitleId,
    this.activeTitleName,
    this.activeTitleImageUrl,
    this.activeVehicleUrl,
    this.activeVehicleType,
    this.inventory = const [],
    this.agentData,
    this.privilegeSettings = const {},
    this.levelRewardsClaimed = const {},
    this.authProvider,
    this.authProviderDetails,
    this.authProviders,
    this.lastAuthProvider,
    this.lastAuthAt,
    this.primaryAccountId,
    this.linkedAccounts,
    this.linkedProviders,
    this.isPrimaryAccount,
    this.rewardGems = 0,
    this.loyaltyGems = 0,
    this.rewardStars = 0,
    this.loyaltyDinarBalance = 0,
    this.battleWins = 0,
    this.battleLosses = 0,
    this.voiceRoomWins = 0,
    this.voiceRoomLosses = 0,
    this.vipRank,
    this.vipExpiryDate,
  });

  factory UserModel.fromMap(Map<String, dynamic> data, String documentId) {
    // Helper to safely parse numbers from potential strings
    int safeParseInt(dynamic value) {
      if (value == null) return 0;
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value) ?? 0;
      return 0;
    }

    // يتعامل مع Timestamp من Firestore، والخرائط المتسلسلة من Cloud Functions
    // ({_seconds,_nanoseconds} أو {seconds,nanoseconds})، والأرقام والنصوص
    DateTime? parseDate(dynamic value) {
      if (value == null) return null;
      if (value is DateTime) return value;
      if (value is Timestamp) return value.toDate();
      if (value is Map) {
        final seconds = value['_seconds'] ?? value['seconds'];
        final nanos = value['_nanoseconds'] ?? value['nanoseconds'] ?? 0;
        if (seconds is num) {
          return DateTime.fromMillisecondsSinceEpoch(
            seconds.toInt() * 1000 + (nanos is num ? nanos.toInt() ~/ 1000000 : 0),
          );
        }
        return null;
      }
      if (value is num) {
        return DateTime.fromMillisecondsSinceEpoch(value.toInt());
      }
      if (value is String) return DateTime.tryParse(value);
      return null;
    }

    return UserModel(
      uid: documentId,
      royalId: data['royalId']?.toString() ??
          data['shortId']?.toString() ??
          documentId.substring(0, 8),
      name: data['name'] ?? 'مستخدم جديد',
      email: data['email'] ?? '',
      profilePic: data['profilePic'] ?? '',
      points: safeParseInt(data['points']),
      stars: safeParseInt(data['stars'] ?? data['stars']),
      agencyGems: safeParseInt(data['agencyGems']),
      agencyStars: safeParseInt(data['agencyStars']),
      agencyCoins: safeParseInt(data['agencyCoins']),
      userLevel: safeParseInt(data['userLevel'] ?? 1),
      accountLevel: safeParseInt(data['accountLevel'] ?? 1),
      royalXP: safeParseInt(data['royalXP']),
      bio: data['bio'] ?? '',
      country: data['country'] ?? '',
      gender: data['gender'] ?? 'غير محدد',
      zodiac: data['zodiac'] ?? '',
      phoneNumber: data['phoneNumber'] ?? '',
      friends: (data['friends'] as List?)?.whereType<String>().toList() ?? [],
      partners: (data['partners'] as List?)?.whereType<String>().toList() ?? [],
      profileLikes: (data['profileLikes'] as List?)?.whereType<String>().toList() ?? [],
      following:
          (data['following'] as List?)?.whereType<String>().toList() ?? [],
      followers:
          (data['followers'] as List?)?.whereType<String>().toList() ?? [],
      blockedUsers:
          (data['blockedUsers'] as List?)?.whereType<String>().toList() ?? [],
      tags: (data['tags'] as List?)?.whereType<String>().toList() ?? [],
      privileges: (data['privileges'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      age: data['age'] is num
          ? (data['age'] as num).toInt()
          : int.tryParse('${data['age']}'),
      birthDate: parseDate(data['birthDate']),
      createdAt: parseDate(data['createdAt']) ??
          parseDate(data['joinDate']),
      charm: safeParseInt(data['charm']),
      contribution: safeParseInt(data['contribution']),
      nobleLevel: data['nobleLevel'] ?? 'N1',
      voiceBioUrl: data['voiceBioUrl'],
      honoraryTitle: data['honoraryTitle'],
      isOwner: data['isOwner'] ?? false,
      isAgent: data['isAgent'] ?? false,
      isBanned: data['isBanned'] ?? false,
      isVerified: data['isVerified'] ?? false,
      isPrivate: data['isPrivate'] ?? false,
      notificationEnabled: data['notificationEnabled'] ?? true,
      soundEnabled: data['soundEnabled'] ?? true,
      phoneVerified: data['phoneVerified'] ?? false,
      showOnlineStatus: data['showOnlineStatus'] ?? true,
      profileVisibilityPublic: data['profileVisibilityPublic'] ?? true,
      isActive: data['isActive'] ?? true,
      isOnline: data['isOnline'] ?? false,
      lastSeen: parseDate(data['lastSeen']) ??
          parseDate(data['lastActive']),
      currentFrame: data['currentFrame'],
      entryEffect: data['entryEffect'],
      profileCover: data['profileCover'],
      chatBubble: data['chatBubble'],
      currentMicFrame: data['currentMicFrame'],
      currentRoyalSeat: data['currentRoyalSeat'],
      animatedProfileGif: data['animatedProfileGif'],
      profileDecoGif: data['profileDecoGif'],
      eliteFrameGif: data['eliteFrameGif'],
      militaryFrameGif: data['militaryFrameGif'],
      vipIncognito: data['vipIncognito'] == true,
      familyId: data['familyId'],
      familyRole: data['familyRole'],
      verificationColor: data['verificationColor'],
      activeBadge: data['activeBadge'],
      activeTitleId: data['activeTitleId'],
      activeTitleName: data['activeTitleName'],
      activeTitleImageUrl: data['activeTitleImageUrl'],
      activeVehicleUrl: data['activeVehicleUrl'],
      activeVehicleType: data['activeVehicleType'],
      inventory:
          (data['inventory'] as List?)?.whereType<String>().toList() ?? [],
      agentData: data['agentData'],
      privilegeSettings: (data['privilegeSettings'] as Map?)?.map(
              (key, value) =>
                  MapEntry(key.toString(), value is bool ? value : false)) ??
          {},
      levelRewardsClaimed: (data['levelRewardsClaimed'] as Map?)?.map(
            (key, value) => MapEntry(key.toString(), value),
          ) ??
          {},
      authProvider: data['authProvider'],
      authProviderDetails: data['authProviderDetails'],
      authProviders:
          (data['authProviders'] as List?)?.whereType<String>().toList(),
      lastAuthProvider: data['lastAuthProvider'],
      lastAuthAt: parseDate(data['lastAuthAt']),
      // معلومات توحيد الحسابات
      primaryAccountId: data['primaryAccountId'],
      linkedAccounts:
          (data['linkedAccounts'] as List?)?.whereType<String>().toList(),
      linkedProviders: data['linkedProviders'],
      isPrimaryAccount: data['isPrimaryAccount'],
      // محفظة مكافآت الولاء الملكية (الحقول الجديدة)
      rewardGems: safeParseInt(data['rewardGems'] ??
          data['rewardPoints'] ??
          data['rewards_wallet_points'] ??
          data['harvest_points_wallet'] ??
          data['harvest_wallet']),
      loyaltyGems: safeParseInt(data['loyaltyGems'] ?? 0),
      rewardStars: safeParseInt(data['rewardStars'] ??
          data['rewards_wallet_stars'] ??
          data['harvest_stars_wallet'] ??
          data['harvest_points_wallet']),
      loyaltyDinarBalance: safeParseInt(data['loyaltyDinarBalance'] ?? 0),
      battleWins: safeParseInt(data['battleWins']),
      battleLosses: safeParseInt(data['battleLosses']),
      voiceRoomWins: safeParseInt(data['voiceRoomWins']),
      voiceRoomLosses: safeParseInt(data['voiceRoomLosses']),
      vipRank: data['vipRank'],
      vipExpiryDate: parseDate(data['vipExpiryDate']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'royalId': royalId,
      'name': name,
      'email': email,
      'profilePic': profilePic,
      'points': points,
      'stars': stars,
      'agencyGems': agencyGems,
      'agencyStars': agencyStars,
      'agencyCoins': agencyCoins,
      'userLevel': userLevel,
      'accountLevel': accountLevel,
      'royalXP': royalXP,
      'bio': bio,
      'country': country,
      'gender': gender,
      'zodiac': zodiac,
      'phoneNumber': phoneNumber,
      'friends': friends,
      'partners': partners,
      'profileLikes': profileLikes,
      'following': following,
      'followers': followers,
      'blockedUsers': blockedUsers,
      'tags': tags,
      'birthDate': birthDate != null ? Timestamp.fromDate(birthDate!) : null,
      'createdAt': createdAt != null ? Timestamp.fromDate(createdAt!) : null,
      'charm': charm,
      'contribution': contribution,
      'nobleLevel': nobleLevel,
      'voiceBioUrl': voiceBioUrl,
      'honoraryTitle': honoraryTitle,
      'isOwner': isOwner,
      'isAgent': isAgent,
      'isBanned': isBanned,
      'isVerified': isVerified,
      'isPrivate': isPrivate,
      'notificationEnabled': notificationEnabled,
      'soundEnabled': soundEnabled,
      'isActive': isActive,
      'isOnline': isOnline,
      'lastSeen': lastSeen != null ? Timestamp.fromDate(lastSeen!) : null,
      'currentFrame': currentFrame,
      'entryEffect': entryEffect,
      'profileCover': profileCover,
      'chatBubble': chatBubble,
      'currentMicFrame': currentMicFrame,
      'currentRoyalSeat': currentRoyalSeat,
      'animatedProfileGif': animatedProfileGif,
      'profileDecoGif': profileDecoGif,
      'eliteFrameGif': eliteFrameGif,
      'militaryFrameGif': militaryFrameGif,
      'vipIncognito': vipIncognito,
      'familyId': familyId,
      'familyRole': familyRole,
      'verificationColor': verificationColor,
      'activeBadge': activeBadge,
      'activeTitleId': activeTitleId,
      'activeTitleName': activeTitleName,
      'activeTitleImageUrl': activeTitleImageUrl,
      'activeVehicleUrl': activeVehicleUrl,
      'activeVehicleType': activeVehicleType,
      'agentData': agentData,
      'privilegeSettings': privilegeSettings,
      'levelRewardsClaimed': levelRewardsClaimed,
      'lastActive': FieldValue.serverTimestamp(),
      'authProvider': authProvider,
      'authProviderDetails': authProviderDetails,
      'authProviders': authProviders,
      'lastAuthProvider': lastAuthProvider,
      'lastAuthAt': lastAuthAt != null ? Timestamp.fromDate(lastAuthAt!) : null,
      // معلومات توحيد الحسابات
      'primaryAccountId': primaryAccountId,
      'linkedAccounts': linkedAccounts,
      'linkedProviders': linkedProviders,
      'isPrimaryAccount': isPrimaryAccount,
      // محفظة مكافآت الولاء الملكية (الحقول الجديدة)
      'rewardGems': rewardGems,
      'loyaltyGems': loyaltyGems,
      'rewardPoints': rewardGems,
      'rewardStars': rewardStars,
      'battleWins': battleWins,
      'battleLosses': battleLosses,
      'voiceRoomWins': voiceRoomWins,
      'voiceRoomLosses': voiceRoomLosses,
      'vipRank': vipRank,
      'vipExpiryDate':
          vipExpiryDate != null ? Timestamp.fromDate(vipExpiryDate!) : null,
      'loyaltyDinarBalance': loyaltyDinarBalance,
    };
  }
}
