import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_models.dart';

void main() {
  test('firstFixStep picks earliest among phone+doc', () {
    final snap = SellerKycSnapshot(
      verificationStatus: 'REJECTED',
      profile: SellerKycProfile(
        fixIssues: const [
          KycFixIssue(
            code: 'doc_wrong_type',
            scope: 'document',
            target: 'RESIDENCE_CARD_BACK',
          ),
          KycFixIssue(
            code: 'profile_phone',
            scope: 'profile',
            target: 'phoneE164',
          ),
        ],
      ),
    );
    expect(snap.firstFixStep(localUploaded: {}), 0);
  });
}
