import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/features/id_scan/id_card_scanner_screen.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_models.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_providers.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_map/lani_map.dart';

const _termsVersion = 'v1.0-2026';

class KycOnboardingScreen extends ConsumerStatefulWidget {
  const KycOnboardingScreen({super.key});

  @override
  ConsumerState<KycOnboardingScreen> createState() =>
      _KycOnboardingScreenState();
}

class _KycOnboardingScreenState extends ConsumerState<KycOnboardingScreen> {
  int _step = 0;
  bool _busy = false;

  String _accountType = 'INDIVIDUAL';
  final _legalName = TextEditingController();
  final _dob = TextEditingController();
  final _phone = TextEditingController();
  final _walletNumber = TextEditingController();
  String _walletRail = 'FIB';

  final _nationalId = TextEditingController();
  final _governorate = TextEditingController();
  final _city = TextEditingController();
  final _district = TextEditingController();
  final _address = TextEditingController();

  final _tradeName = TextEditingController();
  final _storeAddress = TextEditingController();
  double? _lat;
  double? _lng;

  final Set<String> _uploadedKinds = {};
  final Map<String, String> _docRejectReasons = {};
  bool _docsOk = false;
  bool _liabilityOk = false;
  bool _hydrated = false;

  Future<({String? deviceId, String? deviceModel, String? osVersion})>
      _deviceMeta() async {
    final deviceId = await ref.read(tokenStorageProvider).deviceId();
    return (
      deviceId: deviceId,
      deviceModel: defaultTargetPlatform.name,
      osVersion: Platform.operatingSystemVersion,
    );
  }

  @override
  void dispose() {
    _legalName.dispose();
    _dob.dispose();
    _phone.dispose();
    _walletNumber.dispose();
    _nationalId.dispose();
    _governorate.dispose();
    _city.dispose();
    _district.dispose();
    _address.dispose();
    _tradeName.dispose();
    _storeAddress.dispose();
    super.dispose();
  }

  void _hydrate(SellerKycSnapshot snap) {
    if (_hydrated) return;
    _hydrated = true;
    final p = snap.profile;
    if (p != null) {
      _accountType = p.accountType;
      _legalName.text = p.legalFullName;
      _dob.text = p.dateOfBirth;
      _phone.text = p.phoneE164;
      _walletRail = p.walletRail ?? 'FIB';
      _walletNumber.text = p.walletNumber ?? '';
      _nationalId.text = p.nationalIdNumber ?? '';
      _governorate.text = p.governorate ?? '';
      _city.text = p.city ?? '';
      _district.text = p.district ?? '';
      _address.text = p.addressDetail ?? '';
      _tradeName.text = p.tradeName ?? '';
      _storeAddress.text = p.storeAddress ?? '';
      _lat = p.storeLat;
      _lng = p.storeLng;
      _step = (p.onboardingStep - 1).clamp(0, 3);
    }
    for (final d in snap.documents) {
      if (d.status == 'REJECTED') {
        _docRejectReasons[d.kind] = d.rejectReason ?? snap.rejectionReason ?? '';
        _uploadedKinds.remove(d.kind);
      } else {
        _uploadedKinds.add(d.kind);
      }
    }
    final user = ref.read(authProvider).user;
    if (_phone.text.isEmpty && (user?.phoneNumber ?? '').isNotEmpty) {
      _phone.text = user?.phoneNumber ?? '';
    }
    // After reject, jump to identity docs step so staff can re-upload.
    if (snap.verificationStatus == 'REJECTED') {
      _step = 1;
    }
  }

  int get _maxStep => _accountType == 'COMPANY' ? 3 : 3;

  Future<void> _saveProfile({required int onboardingStep}) async {
    final api = ref.read(sellerApiProvider);
    await api.upsertSellerKycProfile({
      'accountType': _accountType,
      'onboardingStep': onboardingStep,
      'legalFullName': _legalName.text.trim(),
      'dateOfBirth': _dob.text.trim(),
      'phoneE164': _phone.text.trim(),
      'walletRail': _walletRail,
      'walletNumber': _walletNumber.text.trim(),
      'nationalIdNumber': _nationalId.text.trim(),
      'governorate': _governorate.text.trim(),
      'city': _city.text.trim(),
      'district': _district.text.trim(),
      'addressDetail': _address.text.trim(),
      if (_accountType == 'COMPANY') ...{
        'tradeName': _tradeName.text.trim(),
        'storeAddress': _storeAddress.text.trim(),
        'storeLat': _lat,
        'storeLng': _lng,
      },
    });
  }

  Future<void> _next() async {
    final strings = ref.read(stringsProvider);
    setState(() => _busy = true);
    try {
      if (_step == 0) {
        if (_legalName.text.trim().length < 5 ||
            _dob.text.trim().isEmpty ||
            _phone.text.trim().length < 10) {
          ApiErrors.showMessage(context, strings.tr('kyc_fill_step1'));
          return;
        }
        await _saveProfile(onboardingStep: 2);
      } else if (_step == 1) {
        if (!RegExp(r'^\d{12}$').hasMatch(_nationalId.text.trim()) ||
            _governorate.text.trim().isEmpty ||
            _city.text.trim().isEmpty ||
            _address.text.trim().isEmpty) {
          ApiErrors.showMessage(context, strings.tr('kyc_fill_step2'));
          return;
        }
        for (final k in const [
          'NATIONAL_ID_FRONT',
          'NATIONAL_ID_BACK',
          'RESIDENCE_CARD_FRONT',
          'RESIDENCE_CARD_BACK',
          'SELFIE_WITH_ID',
        ]) {
          if (!_uploadedKinds.contains(k)) {
            ApiErrors.showMessage(context, strings.tr('kyc_docs_required'));
            return;
          }
        }
        await _saveProfile(onboardingStep: 3);
      } else if (_step == 2 && _accountType == 'COMPANY') {
        if (_tradeName.text.trim().isEmpty ||
            _storeAddress.text.trim().isEmpty ||
            _lat == null ||
            _lng == null) {
          ApiErrors.showMessage(context, strings.tr('kyc_fill_step3'));
          return;
        }
        if (!_uploadedKinds.contains('COMPANY_INCORPORATION') &&
            !_uploadedKinds.contains('COMMERCIAL_LICENSE')) {
          ApiErrors.showMessage(context, strings.tr('kyc_company_doc_required'));
          return;
        }
        await _saveProfile(onboardingStep: 4);
      } else if (_step == (_accountType == 'COMPANY' ? 3 : 2)) {
        if (!_docsOk || !_liabilityOk) {
          ApiErrors.showMessage(context, strings.tr('kyc_terms_required'));
          return;
        }
        final locale = ref.read(localeProvider).code;
        final device = await _deviceMeta();
        await ref.read(sellerApiProvider).acceptSellerKycTerms(
              termsVersion: _termsVersion,
              locale: locale,
              docsAuthenticOk: true,
              liabilityOk: true,
              deviceId: device.deviceId,
              deviceModel: device.deviceModel,
              osVersion: device.osVersion,
            );
        await ref.read(sellerApiProvider).submitSellerKyc();
        ref.invalidate(sellerKycProvider);
        if (mounted) {
          ApiErrors.showMessage(context, strings.tr('kyc_submitted'));
          Navigator.of(context).maybePop();
        }
        return;
      }

      setState(() {
        if (_step == 1 && _accountType != 'COMPANY') {
          _step = 2; // skip company → terms
        } else {
          _step = (_step + 1).clamp(0, _maxStep);
        }
      });
      ref.invalidate(sellerKycProvider);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadKind(String kind, {required bool cameraOnly}) async {
    final strings = ref.read(stringsProvider);
    setState(() => _busy = true);
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: cameraOnly ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2000,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (file == null) return;
      final bytes = await File(file.path).readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ApiErrors.showMessage(context, strings.tr('kyc_file_too_large'));
        return;
      }
      final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      await ref.read(sellerApiProvider).uploadSellerKycDocument(
            kind: kind,
            dataUrl: dataUrl,
            cameraCapture: cameraOnly,
          );
      setState(() => _uploadedKinds.add(kind));
      ref.invalidate(sellerKycProvider);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scanNationalIdPair() async {
    final photos = await openIdCardScanner(context);
    if (photos == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final front =
          'data:image/jpeg;base64,${base64Encode(photos.frontBytes)}';
      final back = 'data:image/jpeg;base64,${base64Encode(photos.backBytes)}';
      final api = ref.read(sellerApiProvider);
      await api.uploadSellerKycDocument(
        kind: 'NATIONAL_ID_FRONT',
        dataUrl: front,
      );
      await api.uploadSellerKycDocument(
        kind: 'NATIONAL_ID_BACK',
        dataUrl: back,
      );
      setState(() {
        _uploadedKinds.add('NATIONAL_ID_FRONT');
        _uploadedKinds.add('NATIONAL_ID_BACK');
      });
      ref.invalidate(sellerKycProvider);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickStorePin() async {
    final strings = ref.read(stringsProvider);
    final result = await LaniPinPicker.open(
      context,
      initial: _lat != null && _lng != null
          ? GeoPoint(latitude: _lat!, longitude: _lng!)
          : null,
      title: strings.tr('kyc_pin_title'),
      confirmLabel: strings.tr('kyc_pin_confirm'),
      autoLocate: true,
      accentColor: LaniColors.primary,
    );
    if (result == null || !mounted) return;
    setState(() {
      _lat = result.point.latitude;
      _lng = result.point.longitude;
      if ((result.governorate ?? '').isNotEmpty) {
        _governorate.text = result.governorate!;
      }
      if ((result.district ?? '').isNotEmpty) {
        _district.text = result.district!;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(sellerKycProvider);
    async.whenData(_hydrate);

    final pending = async.maybeWhen(
      data: (s) => s.isPending,
      orElse: () => false,
    );

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('kyc_title'),
      ),
      childPad: true,
      child: pending
          ? Center(
              child: LaniPanel(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LaniStatusBadge(
                      label: strings.tr('kyc_status_pending'),
                      tone: LaniTone.warning,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      strings.tr('kyc_pending_body'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: LaniColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              children: [
                _StepHeader(step: _step, company: _accountType == 'COMPANY'),
                const SizedBox(height: 16),
                if (_step == 0) _buildStep1(strings),
                if (_step == 1) _buildStep2(strings),
                if (_step == 2 && _accountType == 'COMPANY')
                  _buildStep3(strings),
                if (_step == 2 && _accountType != 'COMPANY')
                  _buildStep4(strings),
                if (_step == 3) _buildStep4(strings),
                const SizedBox(height: 20),
                LaniPrimaryButton(
                  label: _isLastStep
                      ? strings.tr('kyc_submit')
                      : strings.tr('kyc_next'),
                  onPress: _busy ? null : _next,
                ),
                if (_step > 0) ...[
                  const SizedBox(height: 10),
                  LaniOutlineButton(
                    label: strings.tr('kyc_back'),
                    onPress: _busy
                        ? null
                        : () => setState(() {
                              if (_step == 2 && _accountType != 'COMPANY') {
                                _step = 1;
                              } else {
                                _step -= 1;
                              }
                            }),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
    );
  }

  bool get _isLastStep =>
      (_accountType == 'COMPANY' && _step == 3) ||
      (_accountType != 'COMPANY' && _step == 2);

  Widget _buildStep1(dynamic strings) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(strings.tr('kyc_account_type'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              LaniFilterChip(
                label: strings.tr('kyc_type_individual'),
                selected: _accountType == 'INDIVIDUAL',
                onSelected: (_) => setState(() => _accountType = 'INDIVIDUAL'),
              ),
              LaniFilterChip(
                label: strings.tr('kyc_type_company'),
                selected: _accountType == 'COMPANY',
                onSelected: (_) => setState(() => _accountType = 'COMPANY'),
              ),
            ],
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: _legalName,
            label: strings.tr('kyc_legal_name'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: _dob,
            label: strings.tr('kyc_dob'),
            hint: 'YYYY-MM-DD',
            keyboardType: TextInputType.datetime,
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: _phone,
            label: strings.tr('kyc_phone'),
            keyboardType: TextInputType.phone,
          ),
          const LaniFieldGap(),
          Text(strings.tr('kyc_wallet_rail'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final r in const ['FIB', 'FASTPAY', 'ZAINCASH'])
                LaniFilterChip(
                  label: r,
                  selected: _walletRail == r,
                  onSelected: (_) => setState(() => _walletRail = r),
                ),
            ],
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: _walletNumber,
            label: strings.tr('kyc_wallet_number'),
            keyboardType: TextInputType.phone,
          ),
        ],
      ),
    );
  }

  Widget _buildStep2(dynamic strings) {
    Widget docBtn(String kind, String label, {bool cameraOnly = false}) {
      final done = _uploadedKinds.contains(kind);
      final reject = _docRejectReasons[kind];
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniOutlineButton(
              label: done ? '✓ $label' : label,
              onPress:
                  _busy ? null : () => _uploadKind(kind, cameraOnly: cameraOnly),
            ),
            if ((reject ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text(
                  reject!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniTextField(
            controller: _nationalId,
            label: strings.tr('kyc_national_id'),
            keyboardType: TextInputType.number,
          ),
          const LaniFieldGap(),
          LaniPrimaryButton(
            label: strings.tr('kyc_scan_national_id'),
            onPress: _busy ? null : _scanNationalIdPair,
          ),
          const SizedBox(height: 8),
          docBtn('NATIONAL_ID_FRONT', strings.tr('kyc_doc_id_front')),
          docBtn('NATIONAL_ID_BACK', strings.tr('kyc_doc_id_back')),
          docBtn('RESIDENCE_CARD_FRONT', strings.tr('kyc_doc_res_front')),
          docBtn('RESIDENCE_CARD_BACK', strings.tr('kyc_doc_res_back')),
          docBtn(
            'SELFIE_WITH_ID',
            strings.tr('kyc_doc_selfie'),
            cameraOnly: true,
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: _governorate,
            label: strings.tr('kyc_governorate'),
          ),
          const LaniFieldGap(),
          LaniTextField(controller: _city, label: strings.tr('kyc_city')),
          const LaniFieldGap(),
          LaniTextField(
            controller: _district,
            label: strings.tr('kyc_district'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: _address,
            label: strings.tr('kyc_address'),
            maxLines: 3,
          ),
        ],
      ),
    );
  }

  Widget _buildStep3(dynamic strings) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniTextField(
            controller: _tradeName,
            label: strings.tr('kyc_trade_name'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: _storeAddress,
            label: strings.tr('kyc_store_address'),
            maxLines: 2,
          ),
          const LaniFieldGap(),
          LaniOutlineButton(
            label: _lat == null
                ? strings.tr('kyc_pick_pin')
                : '${strings.tr('kyc_pin_set')} (${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)})',
            onPress: _busy ? null : _pickStorePin,
          ),
          const LaniFieldGap(),
          LaniOutlineButton(
            label: _uploadedKinds.contains('COMPANY_INCORPORATION')
                ? '✓ ${strings.tr('kyc_doc_incorporation')}'
                : strings.tr('kyc_doc_incorporation'),
            onPress: _busy
                ? null
                : () => _uploadKind('COMPANY_INCORPORATION', cameraOnly: false),
          ),
          const SizedBox(height: 8),
          LaniOutlineButton(
            label: _uploadedKinds.contains('COMMERCIAL_LICENSE')
                ? '✓ ${strings.tr('kyc_doc_license')}'
                : strings.tr('kyc_doc_license'),
            onPress: _busy
                ? null
                : () => _uploadKind('COMMERCIAL_LICENSE', cameraOnly: false),
          ),
        ],
      ),
    );
  }

  Widget _buildStep4(dynamic strings) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.tr('kyc_terms_title'),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: LaniColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              child: Text(
                strings.tr('kyc_terms_body'),
                style: TextStyle(
                  color: LaniColors.textSecondary,
                  height: 1.45,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _docsOk,
            onChanged: _busy
                ? null
                : (v) => setState(() => _docsOk = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              strings.tr('kyc_check_docs'),
              style: const TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
          CheckboxListTile(
            value: _liabilityOk,
            onChanged: _busy
                ? null
                : (v) => setState(() => _liabilityOk = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              strings.tr('kyc_check_liability'),
              style: const TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.company});
  final int step;
  final bool company;

  @override
  Widget build(BuildContext context) {
    final total = company ? 4 : 3;
    final idx = company ? step + 1 : (step >= 2 ? 3 : step + 1);
    return Row(
      children: [
        for (var i = 1; i <= total; i++) ...[
          CircleAvatar(
            radius: 14,
            backgroundColor:
                i <= idx ? LaniColors.primary : LaniColors.border,
            child: Text(
              '$i',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (i < total)
            Expanded(
              child: Container(
                height: 2,
                color: i < idx ? LaniColors.primary : LaniColors.border,
              ),
            ),
        ],
      ],
    );
  }
}
