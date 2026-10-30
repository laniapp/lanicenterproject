import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter_admin/features/kyc/kyc_supplier_dossier_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final regular =
        await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
    final bold =
        await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf');
    final loader = FontLoader('NotoNaskhArabic')
      ..addFont(Future.value(regular))
      ..addFont(Future.value(bold));
    await loader.load();
  });

  test('builds A4 KYC dossier PDF with shaped Kurdish text', () async {
    final bytes = await KycSupplierDossierPdf.build({
      'seller': {
        'id': '884e9044-891d-4d9c-9f14-d105c69cf55c',
        'name': 'Test Lane Store',
        'phone': '+9647500000000',
        'verificationStatus': 'APPROVED',
        'rejectionReason': null,
      },
      'profile': {
        'legalFullName': 'شەنکار مردان محمدحسین',
        'accountType': 'INDIVIDUAL',
        'nationalIdNumber': '123456789012',
        'dateOfBirth': '1990-01-15',
        'phoneE164': '+9647500000000',
        'walletRail': 'FIB',
        'walletNumber': '7500000000',
        'governorate': 'سلێمانی',
        'city': 'سلێمانی',
        'district': 'بەختیاری',
        'addressDetail': 'تاقەی ٢',
      },
      'documents': [
        {
          'id': 'doc-1',
          'kind': 'NATIONAL_ID_FRONT',
          'status': 'UPLOADED',
        },
        {
          'id': 'doc-2',
          'kind': 'RESIDENCE_CARD_BACK',
          'status': 'ACCEPTED',
        },
      ],
      'legalAcceptances': [
        {
          'termsVersion': 'v1.0-2026',
          'locale': 'ckb',
          'acceptedAt': '2026-10-29T12:00:00.000Z',
          'ipAddress': '127.0.0.1',
        },
      ],
    });
    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
