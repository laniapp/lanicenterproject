import 'dart:typed_data';

/// Structured fields extracted from a government ID / passport scan.
class IdScanResult {
  const IdScanResult({
    this.fullName = '',
    this.givenName = '',
    this.familyName = '',
    this.idNumber = '',
    this.dateOfBirth = '',
    this.expiryDate = '',
    this.nationality = '',
    this.sex = '',
    this.documentType = IdDocumentType.unknown,
    this.rawText = '',
    this.imageBytes,
    this.mrzValid = false,
    this.confidence = 0,
    this.qualityNotes = const [],
  });

  final String fullName;
  final String givenName;
  final String familyName;
  final String idNumber;
  final String dateOfBirth;
  final String expiryDate;
  final String nationality;
  final String sex;
  final IdDocumentType documentType;
  final String rawText;
  final Uint8List? imageBytes;

  /// True when ICAO MRZ check digits validated.
  final bool mrzValid;

  /// 0–100 overall extraction confidence.
  final int confidence;

  final List<String> qualityNotes;

  /// Best display / form name for staff account creation.
  String get preferredName {
    final full = fullName.trim();
    if (full.isNotEmpty) return full;
    final parts =
        [givenName.trim(), familyName.trim()].where((s) => s.isNotEmpty);
    return parts.join(' ');
  }

  bool get hasUsableIdentity =>
      preferredName.isNotEmpty || idNumber.isNotEmpty;

  IdScanResult copyWith({
    String? fullName,
    String? givenName,
    String? familyName,
    String? idNumber,
    String? dateOfBirth,
    String? expiryDate,
    String? nationality,
    String? sex,
    IdDocumentType? documentType,
    String? rawText,
    Uint8List? imageBytes,
    bool? mrzValid,
    int? confidence,
    List<String>? qualityNotes,
  }) {
    return IdScanResult(
      fullName: fullName ?? this.fullName,
      givenName: givenName ?? this.givenName,
      familyName: familyName ?? this.familyName,
      idNumber: idNumber ?? this.idNumber,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      expiryDate: expiryDate ?? this.expiryDate,
      nationality: nationality ?? this.nationality,
      sex: sex ?? this.sex,
      documentType: documentType ?? this.documentType,
      rawText: rawText ?? this.rawText,
      imageBytes: imageBytes ?? this.imageBytes,
      mrzValid: mrzValid ?? this.mrzValid,
      confidence: confidence ?? this.confidence,
      qualityNotes: qualityNotes ?? this.qualityNotes,
    );
  }
}

enum IdDocumentType {
  nationalId,
  passport,
  residenceCard,
  driverLicense,
  unknown,
}
