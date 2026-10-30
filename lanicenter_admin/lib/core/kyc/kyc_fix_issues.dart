// Mirrors server `kycFixIssues.ts` allowlist for Admin send-back UI.

class KycFixIssueDraft {
  KycFixIssueDraft({
    required this.code,
    required this.scope,
    required this.target,
    this.note,
  });

  final String code;
  final String scope; // document | profile
  final String target;
  final String? note;

  Map<String, dynamic> toJson() => {
        'code': code,
        'scope': scope,
        'target': target,
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      };
}

class KycFixCodeMeta {
  const KycFixCodeMeta({
    required this.code,
    required this.scope,
    required this.l10nKey,
    this.defaultTarget,
  });

  final String code;
  final String scope;
  final String l10nKey;
  final String? defaultTarget;
}

const kycDocKinds = <String>[
  'NATIONAL_ID_FRONT',
  'NATIONAL_ID_BACK',
  'RESIDENCE_CARD_FRONT',
  'RESIDENCE_CARD_BACK',
  'SELFIE_WITH_ID',
  'COMPANY_INCORPORATION',
  'COMMERCIAL_LICENSE',
];

const kycDocIssueCodes = <KycFixCodeMeta>[
  KycFixCodeMeta(code: 'doc_blurry', scope: 'document', l10nKey: 'kyc_issue_doc_blurry'),
  KycFixCodeMeta(code: 'doc_wrong_side', scope: 'document', l10nKey: 'kyc_issue_doc_wrong_side'),
  KycFixCodeMeta(code: 'doc_expired', scope: 'document', l10nKey: 'kyc_issue_doc_expired'),
  KycFixCodeMeta(
    code: 'doc_mismatch_name',
    scope: 'document',
    l10nKey: 'kyc_issue_doc_mismatch_name',
  ),
  KycFixCodeMeta(
    code: 'doc_not_readable',
    scope: 'document',
    l10nKey: 'kyc_issue_doc_not_readable',
  ),
  KycFixCodeMeta(
    code: 'doc_selfie_mismatch',
    scope: 'document',
    l10nKey: 'kyc_issue_doc_selfie_mismatch',
  ),
  KycFixCodeMeta(code: 'doc_wrong_type', scope: 'document', l10nKey: 'kyc_issue_doc_wrong_type'),
  KycFixCodeMeta(
    code: 'doc_unspecified',
    scope: 'document',
    l10nKey: 'kyc_issue_doc_unspecified',
  ),
];

const kycProfileIssueCodes = <KycFixCodeMeta>[
  KycFixCodeMeta(
    code: 'profile_legal_name',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_legal_name',
    defaultTarget: 'legalFullName',
  ),
  KycFixCodeMeta(
    code: 'profile_dob',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_dob',
    defaultTarget: 'dateOfBirth',
  ),
  KycFixCodeMeta(
    code: 'profile_national_id',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_national_id',
    defaultTarget: 'nationalIdNumber',
  ),
  KycFixCodeMeta(
    code: 'profile_phone',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_phone',
    defaultTarget: 'phoneE164',
  ),
  KycFixCodeMeta(
    code: 'profile_address',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_address',
    defaultTarget: 'addressDetail',
  ),
  KycFixCodeMeta(
    code: 'profile_wallet',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_wallet',
    defaultTarget: 'walletNumber',
  ),
  KycFixCodeMeta(
    code: 'profile_trade_name',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_trade_name',
    defaultTarget: 'tradeName',
  ),
  KycFixCodeMeta(
    code: 'profile_store_location',
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_store_location',
    defaultTarget: 'storeLocation',
  ),
];

String kycDocKindL10nKey(String kind) => 'kyc_kind_${kind.toLowerCase()}';
