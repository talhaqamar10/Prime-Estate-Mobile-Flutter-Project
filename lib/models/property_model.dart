class PackagePlan {
  final String id;
  final String name;
  final String accountType;
  final int postLimit;
  final int pricePkr;
  final int priorityRank;

  const PackagePlan({
    required this.id,
    required this.name,
    required this.accountType,
    required this.postLimit,
    required this.pricePkr,
    required this.priorityRank,
  });

  static const List<PackagePlan> dealerPlans = [
    PackagePlan(id: 'silver', name: 'Silver Dealer', accountType: 'dealer', postLimit: 10, pricePkr: 3000, priorityRank: 1),
    PackagePlan(id: 'gold', name: 'Gold Dealer', accountType: 'dealer', postLimit: 20, pricePkr: 5500, priorityRank: 2),
    PackagePlan(id: 'premium', name: 'Premium Dealer', accountType: 'dealer', postLimit: 30, pricePkr: 8000, priorityRank: 3),
  ];

  static const List<PackagePlan> individualPlans = [
    PackagePlan(id: 'silver', name: 'Silver Client', accountType: 'individual', postLimit: 3, pricePkr: 1000, priorityRank: 1),
    PackagePlan(id: 'gold', name: 'Gold Client', accountType: 'individual', postLimit: 5, pricePkr: 1600, priorityRank: 2),
    PackagePlan(id: 'premium', name: 'Premium Client', accountType: 'individual', postLimit: 7, pricePkr: 2200, priorityRank: 3),
  ];

  static List<PackagePlan> plansFor(String accountType) =>
      accountType == 'dealer' ? dealerPlans : individualPlans;

  static int rankForTier(String tier) {
    switch (tier.toLowerCase()) {
      case 'premium':
        return 3;
      case 'gold':
        return 2;
      case 'silver':
        return 1;
      default:
        return 0;
    }
  }
}

class UserAccount {
  final String uid;
  final String fullName;
  final String username;
  final String phone;
  final bool isAdmin;
  final String accountType;
  final String currentMonthKey;
  final int freePostsUsedThisMonth;
  final String activePackage;
  final int packagePostsRemaining;
  final String savedMaskedPayment;
  final String createdAt;

  UserAccount({
    required this.uid,
    required this.fullName,
    required this.username,
    required this.phone,
    required this.isAdmin,
    this.accountType = 'individual',
    this.currentMonthKey = '',
    this.freePostsUsedThisMonth = 0,
    this.activePackage = 'none',
    this.packagePostsRemaining = 0,
    this.savedMaskedPayment = '',
    this.createdAt = '',
  });

  bool get isDealer => accountType == 'dealer';
  int get monthlyFreeLimit => isDealer ? 3 : 2;
  int get freePostsRemaining {
    final rem = monthlyFreeLimit - freePostsUsedThisMonth;
    return rem < 0 ? 0 : rem;
  }

  bool get hasActivePackage =>
      activePackage != 'none' && packagePostsRemaining > 0;

  factory UserAccount.fromJson(Map<String, dynamic> json, {String? docId}) {
    final email = (json['Username'] ?? json['username'] ?? json['email'] ?? '').toString();
    return UserAccount(
      uid: docId ?? (json['uid'] ?? json['UserId'] ?? '').toString(),
      fullName: (json['FullName'] ?? json['fullName'] ?? '').toString(),
      username: email,
      phone: (json['Phone'] ?? json['phone'] ?? '').toString(),
      isAdmin: json['IsAdmin'] == true ||
          json['isAdmin'] == true ||
          email.toLowerCase() == 'admin@primeestate.pk',
      accountType: (json['accountType'] ?? 'individual').toString(),
      currentMonthKey: (json['currentMonthKey'] ?? '').toString(),
      freePostsUsedThisMonth: int.tryParse('${json['freePostsUsedThisMonth'] ?? 0}') ?? 0,
      activePackage: (json['activePackage'] ?? 'none').toString(),
      packagePostsRemaining: int.tryParse('${json['packagePostsRemaining'] ?? 0}') ?? 0,
      savedMaskedPayment: (json['savedMaskedPayment'] ?? '').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'FullName': fullName,
        'Username': username,
        'Phone': phone,
        'IsAdmin': isAdmin,
        'accountType': accountType,
        'currentMonthKey': currentMonthKey,
        'freePostsUsedThisMonth': freePostsUsedThisMonth,
        'activePackage': activePackage,
        'packagePostsRemaining': packagePostsRemaining,
        'savedMaskedPayment': savedMaskedPayment,
        'createdAt': createdAt,
      };
}

class PropertyListing {
  final String? docId;
  final int? id;
  final String ownerUid;
  final String ownerUsername;
  final String ownerName;
  final String ownerPhone;
  final String ownerAccountType;
  final String listingTier;
  final bool isHotAd;
  final String title;
  final String description;
  final String category;
  final int priceNumeric;
  final String priceDisplay;
  final double areaMarla;
  final String areaSize;
  final String streetAddress;
  final double latitude;
  final double longitude;
  final List<String> snapshotPaths;
  final String videoPath;
  final String recordedAt;

  PropertyListing({
    this.docId,
    this.id,
    this.ownerUid = '',
    required this.ownerUsername,
    required this.ownerName,
    required this.ownerPhone,
    this.ownerAccountType = 'individual',
    this.listingTier = 'free',
    required this.isHotAd,
    required this.title,
    required this.description,
    required this.category,
    required this.priceNumeric,
    required this.priceDisplay,
    required this.areaMarla,
    required this.areaSize,
    required this.streetAddress,
    required this.latitude,
    required this.longitude,
    this.snapshotPaths = const [],
    required this.videoPath,
    required this.recordedAt,
  });

  int get tierRank => PackagePlan.rankForTier(listingTier);

  factory PropertyListing.fromJson(Map<String, dynamic> json, {String? documentId}) {
    final tier = (json['listingTier'] ?? (json['IsHotAd'] == true ? 'premium' : 'free')).toString();
    final rawSnaps = json['snapshotPaths'];
    final snaps = rawSnaps is List ? rawSnaps.map((e) => e.toString()).toList() : <String>[];
    return PropertyListing(
      docId: documentId ?? json['docId']?.toString(),
      id: int.tryParse('${json['PropertyId'] ?? json['id'] ?? 0}'),
      ownerUid: (json['ownerUid'] ?? '').toString(),
      ownerUsername: (json['OwnerUsername'] ?? json['ownerUsername'] ?? 'user').toString(),
      ownerName: (json['OwnerName'] ?? json['ownerName'] ?? 'Verified Seller').toString(),
      ownerPhone: (json['OwnerPhone'] ?? json['ownerPhone'] ?? '').toString(),
      ownerAccountType: (json['ownerAccountType'] ?? 'individual').toString(),
      listingTier: tier,
      isHotAd: json['IsHotAd'] == true || json['isHotAd'] == true || tier == 'premium',
      title: (json['Title'] ?? json['title'] ?? '').toString(),
      description: (json['Description'] ?? json['description'] ?? '').toString(),
      category: (json['Category'] ?? json['category'] ?? 'House').toString(),
      priceNumeric: int.tryParse('${json['PriceNumeric'] ?? json['priceNumeric'] ?? 0}') ?? 0,
      priceDisplay: (json['PriceDisplay'] ?? json['priceDisplay'] ?? 'PKR 0').toString(),
      areaMarla: double.tryParse('${json['AreaMarla'] ?? json['areaMarla'] ?? 5}') ?? 5.0,
      areaSize: (json['AreaSize'] ?? json['areaSize'] ?? '5 Marla').toString(),
      streetAddress: (json['StreetAddress'] ?? json['streetAddress'] ?? '').toString(),
      latitude: (json['Latitude'] ?? json['latitude'] ?? 33.6844).toDouble(),
      longitude: (json['Longitude'] ?? json['longitude'] ?? 73.0479).toDouble(),
      snapshotPaths: snaps,
      videoPath: (json['VideoPath'] ?? json['videoPath'] ?? '').toString(),
      recordedAt: (json['RecordedAt'] ?? json['recordedAt'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'PropertyId': id ?? DateTime.now().millisecondsSinceEpoch,
        'ownerUid': ownerUid,
        'OwnerUsername': ownerUsername,
        'OwnerName': ownerName,
        'OwnerPhone': ownerPhone,
        'ownerAccountType': ownerAccountType,
        'listingTier': listingTier,
        'IsHotAd': isHotAd || listingTier == 'premium',
        'Title': title,
        'Description': description,
        'Category': category,
        'PriceNumeric': priceNumeric,
        'PriceDisplay': priceDisplay,
        'AreaMarla': areaMarla,
        'AreaSize': areaSize,
        'StreetAddress': streetAddress,
        'Latitude': latitude,
        'Longitude': longitude,
        'snapshotPaths': snapshotPaths,
        'VideoPath': videoPath,
        'RecordedAt': recordedAt,
      };
}

class ChatMessage {
  final String? docId;
  final String propertyDocId;
  final String propertyTitle;
  final int propertyId;
  final String buyerUid;
  final String senderUid;
  final String senderUsername;
  final String senderName;
  final String receiverUid;
  final String receiverUsername;
  final String messageText;
  final String sentAt;

  ChatMessage({
    this.docId,
    this.propertyDocId = '',
    this.propertyTitle = '',
    required this.propertyId,
    this.buyerUid = '',
    this.senderUid = '',
    required this.senderUsername,
    required this.senderName,
    this.receiverUid = '',
    required this.receiverUsername,
    required this.messageText,
    required this.sentAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json, {String? documentId}) {
    return ChatMessage(
      docId: documentId,
      propertyDocId: (json['propertyDocId'] ?? '').toString(),
      propertyTitle: (json['propertyTitle'] ?? '').toString(),
      propertyId: int.tryParse('${json['PropertyId'] ?? json['propertyId'] ?? 0}') ?? 0,
      buyerUid: (json['buyerUid'] ?? '').toString(),
      senderUid: (json['senderUid'] ?? '').toString(),
      senderUsername: (json['SenderUsername'] ?? json['senderUsername'] ?? '').toString(),
      senderName: (json['SenderName'] ?? json['senderName'] ?? '').toString(),
      receiverUid: (json['receiverUid'] ?? '').toString(),
      receiverUsername: (json['ReceiverUsername'] ?? json['receiverUsername'] ?? '').toString(),
      messageText: (json['MessageText'] ?? json['messageText'] ?? '').toString(),
      sentAt: (json['SentAt'] ?? json['sentAt'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'propertyDocId': propertyDocId,
        'propertyTitle': propertyTitle,
        'PropertyId': propertyId,
        'buyerUid': buyerUid,
        'senderUid': senderUid,
        'SenderUsername': senderUsername,
        'SenderName': senderName,
        'receiverUid': receiverUid,
        'ReceiverUsername': receiverUsername,
        'MessageText': messageText,
        'SentAt': sentAt,
      };
}

class MaterialRate {
  final String rateKey;
  final String materialName;
  final String unitLabel;
  double unitPricePkr;
  final double greyQtyPerSqFt;
  final double furnishedQtyPerSqFt;

  MaterialRate({
    required this.rateKey,
    required this.materialName,
    required this.unitLabel,
    required this.unitPricePkr,
    required this.greyQtyPerSqFt,
    required this.furnishedQtyPerSqFt,
  });

  factory MaterialRate.fromJson(Map<String, dynamic> json) {
    return MaterialRate(
      rateKey: json['RateKey'] ?? json['rateKey'] ?? '',
      materialName: json['MaterialName'] ?? json['materialName'] ?? '',
      unitLabel: json['UnitLabel'] ?? json['unitLabel'] ?? '',
      unitPricePkr: (json['UnitPricePkr'] ?? json['unitPricePkr'] ?? 0).toDouble(),
      greyQtyPerSqFt: (json['GreyQtyPerSqFt'] ?? json['greyQtyPerSqFt'] ?? 0).toDouble(),
      furnishedQtyPerSqFt: (json['FurnishedQtyPerSqFt'] ?? json['furnishedQtyPerSqFt'] ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'RateKey': rateKey,
        'MaterialName': materialName,
        'UnitLabel': unitLabel,
        'UnitPricePkr': unitPricePkr,
        'GreyQtyPerSqFt': greyQtyPerSqFt,
        'FurnishedQtyPerSqFt': furnishedQtyPerSqFt,
      };
}