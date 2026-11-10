import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_models.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';

final sellerKycProvider =
    FutureProvider.autoDispose<SellerKycSnapshot>((ref) async {
  watchActiveSeller(ref);
  final raw = await ref.watch(sellerApiProvider).getSellerKyc();
  return SellerKycSnapshot.fromJson(raw);
});
