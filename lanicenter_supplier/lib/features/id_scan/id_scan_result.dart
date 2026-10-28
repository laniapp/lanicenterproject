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
    this.documentType = IdDocumentType.unknown,
    this.rawText = '',
    this.imageBytes,
  });

  final String fullName;
  final String givenName;
  final String familyName;
  final String idNumber;
  final String dateOfBirth;
  final String expiryDate;
  final String nationality;
  final IdDocumentType documentType;
  final String rawText;
  final Uint8List? imageBytes;

  /// Best display / form name for staff account creation.
  String get preferredName {
    final full = fullName.trim();
    if (full.isNotEmpty) return full;
    final parts = [givenName.trim(), familyName.trim()].where((s) => s.isNotEmpty);
    return parts.join(' ');
  }

  IdScanResult copyWith({
    String? fullName,
    String? givenName,
    String? familyName,
    String? idNumber,
    String? dateOfBirth,
    String? expiryDate,
    String? nationality,
    IdDocumentType? documentType,
    String? rawText,
    Uint8List? imageBytes,
  }) {
    return IdScanResult(
      fullName: fullName ?? this.fullName,
      givenName: givenName ?? this.givenName,
      familyName: familyName ?? this.familyName,
      idNumber: idNumber ?? this.idNumber,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      expiryDate: expiryDate ?? this.expiryDate,
      nationality: nationality ?? this.nationality,
      documentType: documentType ?? this.documentType,
      rawText: rawText ?? this.rawText,
      imageBytes: imageBytes ?? this.imageBytes,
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
