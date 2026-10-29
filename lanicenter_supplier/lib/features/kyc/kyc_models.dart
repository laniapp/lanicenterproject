class SellerKycSnapshot {
  const SellerKycSnapshot({
    required this.verificationStatus,
    this.rejectionReason,
    this.canPublishProducts = false,
    this.profile,
    this.documents = const [],
    this.currentTermsVersion = 'v1.0-2026',
    this.termsAccepted = false,
  });

  final String verificationStatus;
  final String? rejectionReason;
  final bool canPublishProducts;
  final SellerKycProfile? profile;
  final List<SellerKycDoc> documents;
  final String currentTermsVersion;
  final bool termsAccepted;

  bool get isApproved => verificationStatus == 'APPROVED';
  bool get needsOnboarding =>
      verificationStatus == 'DRAFT' || verificationStatus == 'REJECTED';
  bool get isPending => verificationStatus == 'PENDING_REVIEW';
  bool get isBlocked =>
      verificationStatus == 'SUSPENDED' ||
      verificationStatus == 'PENDING_REVIEW' ||
      verificationStatus == 'REJECTED' ||
      verificationStatus == 'DRAFT';

  bool get isSuspended => verificationStatus == 'SUSPENDED';

  List<SellerKycDoc> get rejectedDocs =>
      documents.where((d) => d.status == 'REJECTED').toList();

  Set<String> get uploadedKinds => {
        for (final d in documents)
          if (d.status != 'REJECTED' && d.status != 'SUPERSEDED') d.kind,
      };

  /// First wizard step index (0-based) that still needs work.
  int firstIncompleteStep({required Set<String> localUploaded}) {
    final p = profile;
    final company = (p?.accountType ?? 'INDIVIDUAL') == 'COMPANY';
    final kinds = localUploaded.isEmpty ? uploadedKinds : localUploaded;
    final identityOk = (p?.legalFullName.length ?? 0) >= 5 &&
        (p?.dateOfBirth ?? '').isNotEmpty &&
        (p?.phoneE164.length ?? 0) >= 10;
    if (!identityOk) return 0;
    final docsOk = RegExp(r'^\d{12}$').hasMatch(p?.nationalIdNumber ?? '') &&
        kinds.contains('NATIONAL_ID_FRONT') &&
        kinds.contains('NATIONAL_ID_BACK') &&
        kinds.contains('RESIDENCE_CARD_FRONT') &&
        kinds.contains('RESIDENCE_CARD_BACK') &&
        kinds.contains('SELFIE_WITH_ID') &&
        (p?.governorate ?? '').isNotEmpty &&
        (p?.city ?? '').isNotEmpty &&
        (p?.addressDetail ?? '').isNotEmpty;
    if (!docsOk) return 1;
    if (company) {
      final coOk = (p?.tradeName ?? '').isNotEmpty &&
          (p?.storeAddress ?? '').isNotEmpty &&
          p?.storeLat != null &&
          p?.storeLng != null &&
          (kinds.contains('COMPANY_INCORPORATION') ||
              kinds.contains('COMMERCIAL_LICENSE'));
      if (!coOk) return 2;
      return 3;
    }
    return 2; // terms for individual
  }

  factory SellerKycSnapshot.fromJson(Map<String, dynamic> json) {
    final seller = Map<String, dynamic>.from(json['seller'] as Map? ?? {});
    final profileRaw = json['profile'];
    final docsRaw = json['documents'];
    final terms = json['terms'];
    return SellerKycSnapshot(
      verificationStatus: '${seller['verificationStatus'] ?? 'DRAFT'}',
      rejectionReason: seller['rejectionReason']?.toString(),
      canPublishProducts: json['canPublishProducts'] == true,
      profile: profileRaw is Map
          ? SellerKycProfile.fromJson(Map<String, dynamic>.from(profileRaw))
          : null,
      documents: docsRaw is List
          ? docsRaw
              .whereType<Map>()
              .map((e) => SellerKycDoc.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      currentTermsVersion: '${json['currentTermsVersion'] ?? 'v1.0-2026'}',
      termsAccepted: terms is Map && terms['acceptedAt'] != null,
    );
  }
}

class SellerKycProfile {
  const SellerKycProfile({
    this.accountType = 'INDIVIDUAL',
    this.onboardingStep = 1,
    this.legalFullName = '',
    this.dateOfBirth = '',
    this.phoneE164 = '',
    this.walletRail,
    this.walletNumber,
    this.nationalIdNumber,
    this.governorate,
    this.city,
    this.district,
    this.addressDetail,
    this.tradeName,
    this.storeAddress,
    this.storeLat,
    this.storeLng,
  });

  final String accountType;
  final int onboardingStep;
  final String legalFullName;
  final String dateOfBirth;
  final String phoneE164;
  final String? walletRail;
  final String? walletNumber;
  final String? nationalIdNumber;
  final String? governorate;
  final String? city;
  final String? district;
  final String? addressDetail;
  final String? tradeName;
  final String? storeAddress;
  final double? storeLat;
  final double? storeLng;

  factory SellerKycProfile.fromJson(Map<String, dynamic> json) {
    double? n(dynamic v) {
      if (v == null) return null;
      return double.tryParse('$v');
    }

    return SellerKycProfile(
      accountType: '${json['accountType'] ?? 'INDIVIDUAL'}',
      onboardingStep: int.tryParse('${json['onboardingStep'] ?? 1}') ?? 1,
      legalFullName: '${json['legalFullName'] ?? ''}',
      dateOfBirth: '${json['dateOfBirth'] ?? ''}'.split('T').first,
      phoneE164: '${json['phoneE164'] ?? ''}',
      walletRail: json['walletRail']?.toString(),
      walletNumber: json['walletNumber']?.toString(),
      nationalIdNumber: json['nationalIdNumber']?.toString(),
      governorate: json['governorate']?.toString(),
      city: json['city']?.toString(),
      district: json['district']?.toString(),
      addressDetail: json['addressDetail']?.toString(),
      tradeName: json['tradeName']?.toString(),
      storeAddress: json['storeAddress']?.toString(),
      storeLat: n(json['storeLat']),
      storeLng: n(json['storeLng']),
    );
  }

  Map<String, dynamic> toJson() => {
        'accountType': accountType,
        'onboardingStep': onboardingStep,
        'legalFullName': legalFullName,
        'dateOfBirth': dateOfBirth,
        'phoneE164': phoneE164,
        if (walletRail != null) 'walletRail': walletRail,
        if (walletNumber != null) 'walletNumber': walletNumber,
        if (nationalIdNumber != null) 'nationalIdNumber': nationalIdNumber,
        if (governorate != null) 'governorate': governorate,
        if (city != null) 'city': city,
        if (district != null) 'district': district,
        if (addressDetail != null) 'addressDetail': addressDetail,
        if (tradeName != null) 'tradeName': tradeName,
        if (storeAddress != null) 'storeAddress': storeAddress,
        if (storeLat != null) 'storeLat': storeLat,
        if (storeLng != null) 'storeLng': storeLng,
      };
}

class SellerKycDoc {
  const SellerKycDoc({
    required this.id,
    required this.kind,
    required this.status,
    this.rejectReason,
  });

  final String id;
  final String kind;
  final String status;
  final String? rejectReason;

  factory SellerKycDoc.fromJson(Map<String, dynamic> json) => SellerKycDoc(
        id: '${json['id'] ?? ''}',
        kind: '${json['kind'] ?? ''}',
        status: '${json['status'] ?? ''}',
        rejectReason: json['rejectReason']?.toString(),
      );
}
