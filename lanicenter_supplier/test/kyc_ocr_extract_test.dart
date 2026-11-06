import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_ocr_service.dart';

void main() {
  test('extracts contiguous 12 latin digits', () {
    expect(
      KycOcrService.extractNationalId12('ID NO 123456789012 IRAQ'),
      '123456789012',
    );
  });

  test('maps arabic-indic digits', () {
    expect(
      KycOcrService.extractNationalId12('١٢٣٤٥٦٧٨٩٠١٢'),
      '123456789012',
    );
  });

  test('returns null when too short', () {
    expect(KycOcrService.extractNationalId12('12345'), isNull);
  });
}
