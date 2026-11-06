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

  test('maps eastern arabic-indic digits', () {
    expect(
      KycOcrService.extractNationalId12('۶۵۴۳۲۱۰۹۸۷۶۵'),
      '654321098765',
    );
  });

  test('ignores spaces and punctuation in digit runs', () {
    expect(
      KycOcrService.extractNationalId12('ID: 1234-5678-9012'),
      '123456789012',
    );
  });

  test('returns null when too short', () {
    expect(KycOcrService.extractNationalId12('12345'), isNull);
  });

  test('returns null on empty', () {
    expect(KycOcrService.extractNationalId12(''), isNull);
  });
}
