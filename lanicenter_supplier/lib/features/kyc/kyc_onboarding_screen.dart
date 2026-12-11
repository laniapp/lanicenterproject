import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/features/id_scan/id_card_scanner_screen.dart';
import 'package:lanicenter_supplier/features/id_scan/supplier_verification_scanner.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_checklist.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_document_capture_screen.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_fix_issues_banner.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_image_quality.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_models.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_providers.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_selfie_capture_screen.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_status_hub.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_step_company.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_step_documents.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_step_identity.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_step_terms.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_telemetry.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/intl_phone_field.dart';
import 'package:lanicenter_supplier/widgets/otp_channel_picker.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_map/lani_map.dart';

const _termsVersionFallback = 'v1.0-2026';

class KycOnboardingScreen extends ConsumerStatefulWidget {
  const KycOnboardingScreen({super.key, this.openFix = false});

  /// When true (e.g. `/kyc?fix=1`), skip the rejected hub and open the wizard.
  final bool openFix;

  @override
  ConsumerState<KycOnboardingScreen> createState() =>
      _KycOnboardingScreenState();
}

class _KycOnboardingScreenState extends ConsumerState<KycOnboardingScreen> {
  int _step = 0;
  bool _busy = false;
  bool _forceWizard = false; // REJECTED → Fix CTA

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
  final Map<String, Uint8List> _previews = {};
  final List<({String kind, String dataUrl, bool camera})> _retryQueue = [];

  bool _docsOk = false;
  bool _liabilityOk = false;
  bool _hydrated = false;
  String _termsVersion = _termsVersionFallback;
  /// Digits of KYC phone when admin flagged `phoneE164` — must change via Account.
  String? _rejectedPhoneDigits;

  @override
  void initState() {
    super.initState();
    _forceWizard = widget.openFix;
    kycLog('kyc_wizard_open', extras: {'openFix': widget.openFix});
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

  Future<({String? deviceId, String? deviceModel, String? osVersion})>
      _deviceMeta() async {
    final deviceId = await ref.read(tokenStorageProvider).deviceId();
    return (
      deviceId: deviceId,
      deviceModel: defaultTargetPlatform.name,
      osVersion: Platform.operatingSystemVersion,
    );
  }

  void _hydrate(SellerKycSnapshot snap) {
    if (_hydrated) return;
    _hydrated = true;
    _termsVersion = snap.currentTermsVersion;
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
    }
    for (final d in snap.documents) {
      if (d.status == 'REJECTED') {
        _docRejectReasons[d.kind] =
            d.rejectReason ?? snap.rejectionReason ?? '';
        _uploadedKinds.remove(d.kind);
      } else {
        _uploadedKinds.add(d.kind);
      }
    }
    for (final issue in snap.fixIssues.where((i) => i.scope == 'document')) {
      final kind = issue.target.toUpperCase();
      final label = ref.read(stringsProvider).tr(issue.l10nKey);
      final note = (issue.note ?? '').trim();
      _docRejectReasons[kind] =
          note.isEmpty ? label : '$label. $note';
      _uploadedKinds.remove(kind);
    }
    if (snap.fixIssues.any((i) => i.target == 'phoneE164')) {
      _rejectedPhoneDigits = _digitsOnly(p?.phoneE164 ?? _phone.text);
    } else {
      _rejectedPhoneDigits = null;
    }
    final user = ref.read(authProvider).user;
    final staffPhone = user?.phoneNumber ?? '';
    if (staffPhone.isNotEmpty) {
      _phone.text = staffPhone;
    }
    _step = snap.hasFixIssues
        ? snap.firstFixStep(localUploaded: _uploadedKinds)
        : snap.firstIncompleteStep(localUploaded: _uploadedKinds);
  }

  static String _digitsOnly(String raw) =>
      raw.replaceAll(RegExp(r'\D'), '');

  bool get _phoneFixPending {
    final rejected = _rejectedPhoneDigits;
    if (rejected == null || rejected.isEmpty) return false;
    return _digitsOnly(_phone.text) == rejected;
  }

  Future<void> _editPhoneInline() async {
    final strings = ref.read(stringsProvider);
    final phoneCtrl = IntlPhoneController(initialFull: _phone.text);
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('kyc_update_account_phone')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.tr('kyc_phone_fix_locked'),
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: LaniColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          IntlPhoneField(
            controller: phoneCtrl,
            label: strings.tr('kyc_phone'),
          ),
          const SizedBox(height: 12),
          const OtpChannelPicker(),
          const SizedBox(height: 8),
          Text(
            strings.tr('account_save_hint'),
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: LaniColors.textMuted,
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final nextDigits = phoneCtrl.fullDigits.replaceAll(RegExp(r'\D'), '');
    if (nextDigits.length < 10) {
      ApiErrors.showMessage(context, strings.tr('err_phone_required'));
      return;
    }
    final currentDigits = _digitsOnly(_phone.text);
    if (nextDigits == currentDigits) {
      ApiErrors.showMessage(context, strings.tr('err_phone_same_account'));
      return;
    }

    setState(() => _busy = true);
    try {
      final channel = ref.read(otpChannelProvider);
      final result = await ref.read(authServiceProvider).requestPhoneChange(
            nextDigits,
            provider: channel,
          );
      if (!mounted) return;
      final codeCtrl = TextEditingController();
      final code = await showAppFormSheetValue(
        context: context,
        title: Text(strings.tr('verify_phone')),
        cancelLabel: strings.tr('cancel'),
        saveLabel: strings.tr('verify'),
        value: () => codeCtrl.text.trim(),
        body: (ctx, _) => LaniTextField(
          controller: codeCtrl,
          keyboardType: TextInputType.number,
          label: strings.tr('otp_code'),
        ),
      );
      if (code == null || code.isEmpty || !mounted) return;

      final user = await ref.read(authServiceProvider).updateAccount(
            name: ref.read(authProvider).user?.name ?? '',
            email: ref.read(authProvider).user?.email ?? '',
            phoneNumber: nextDigits,
            phoneChallengeId: result.challengeId,
            phoneCode: code,
          );
      ref.read(authProvider.notifier).setUser(user);
      final e164 = nextDigits.startsWith('+') ? nextDigits : '+$nextDigits';
      setState(() {
        _phone.text = user.phoneNumber.isNotEmpty ? user.phoneNumber : e164;
      });
      // Persist into KYC profile so review sees the new number.
      await _saveProfile(onboardingStep: 1);
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('saved'));
      }
      ref.invalidate(sellerKycProvider);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _isCompany => _accountType == 'COMPANY';
  bool get _isLastStep =>
      (_isCompany && _step == 3) || (!_isCompany && _step == 2);

  List<String> get _missing => kycMissingKeys(
        accountType: _accountType,
        legalName: _legalName.text,
        dob: _dob.text,
        phone: _phone.text,
        nationalId: _nationalId.text,
        uploadedKinds: _uploadedKinds,
        governorate: _governorate.text,
        city: _city.text,
        address: _address.text,
        tradeName: _tradeName.text,
        storeAddress: _storeAddress.text,
        lat: _lat,
        lng: _lng,
        docsOk: _docsOk,
        liabilityOk: _liabilityOk,
        step: _step,
        isLastStep: _isLastStep,
        phoneFixPending: _phoneFixPending,
      );

  Future<void> _saveProfile({required int onboardingStep}) async {
    await ref.read(sellerApiProvider).upsertSellerKycProfile({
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
      if (_isCompany) ...{
        'tradeName': _tradeName.text.trim(),
        'storeAddress': _storeAddress.text.trim(),
        'storeLat': _lat,
        'storeLng': _lng,
      },
    });
  }

  Future<void> _uploadBytes(
    String kind,
    Uint8List bytes, {
    required bool cameraCapture,
    required KycCaptureKind qualityKind,
    String captureSource = 'camera',
    String clientQuality = 'ok',
    String? ocrNationalIdHint,
  }) async {
    final strings = ref.read(stringsProvider);
    final q = assessKycImage(bytes, kind: qualityKind);
    if (!q.passed) {
      kycLog('kyc_capture_fail_quality', extras: {
        'kind': kind,
        'fail': q.fail?.name ?? '',
      });
      ApiErrors.showMessage(context, strings.tr(q.messageKey));
      return;
    }
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    setState(() => _busy = true);
    try {
      await ref.read(sellerApiProvider).uploadSellerKycDocument(
            kind: kind,
            dataUrl: dataUrl,
            cameraCapture: cameraCapture,
            captureSource: captureSource,
            clientQuality: clientQuality,
            ocrNationalIdHint: ocrNationalIdHint,
          );
      setState(() {
        _uploadedKinds.add(kind);
        _docRejectReasons.remove(kind);
        _previews[kind] = bytes;
      });
      kycLog('kyc_capture_success', extras: {'kind': kind});
      ref.invalidate(sellerKycProvider);
    } catch (e) {
      _retryQueue.add((kind: kind, dataUrl: dataUrl, camera: cameraCapture));
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _flushRetryQueue() async {
    if (_retryQueue.isEmpty) return;
    final pending = List.of(_retryQueue);
    _retryQueue.clear();
    setState(() => _busy = true);
    try {
      final api = ref.read(sellerApiProvider);
      for (final item in pending) {
        try {
          await api.uploadSellerKycDocument(
            kind: item.kind,
            dataUrl: item.dataUrl,
            cameraCapture: item.camera,
          );
          setState(() => _uploadedKinds.add(item.kind));
        } catch (_) {
          _retryQueue.add(item);
        }
      }
      ref.invalidate(sellerKycProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_dob.text) ??
        DateTime(now.year - 25, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1940),
      lastDate: DateTime(now.year - 16, now.month, now.day),
    );
    if (picked == null) return;
    setState(() {
      _dob.text =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _scanNationalId() async {
    final pack = await openSupplierVerificationScanner(context);
    if (pack == null || !mounted) return;
    _applyOcrNationalIdHint(pack.ocrNationalIdHint);
    await _uploadBytes(
      'NATIONAL_ID_FRONT',
      pack.idFrontBytes,
      cameraCapture: true,
      qualityKind: KycCaptureKind.idCard,
      captureSource: pack.captureSource,
      clientQuality: pack.clientQuality,
      ocrNationalIdHint: pack.ocrNationalIdHint,
    );
    if (!mounted) return;
    if (pack.hasBack) {
      await _uploadBytes(
        'NATIONAL_ID_BACK',
        pack.idBackBytes,
        cameraCapture: true,
        qualityKind: KycCaptureKind.idCard,
        captureSource: pack.captureSource,
        clientQuality: pack.clientQuality,
      );
      if (!mounted) return;
    }
    await _uploadBytes(
      'SELFIE_WITH_ID',
      pack.selfieBytes,
      cameraCapture: true,
      qualityKind: KycCaptureKind.selfie,
      captureSource: pack.captureSource,
      clientQuality: pack.clientQuality,
    );
  }

  void _applyOcrNationalIdHint(String? hint) {
    if (hint == null || hint.length != 12) return;
    final strings = ref.read(stringsProvider);
    final current = _nationalId.text.trim();
    if (current.isEmpty) {
      setState(() => _nationalId.text = hint);
      ApiErrors.showMessage(context, strings.tr('kyc_ocr_filled'));
      return;
    }
    if (current == hint) return;
    ApiErrors.showMessage(
      context,
      strings.tr('kyc_ocr_suggest').replaceAll('{id}', hint),
    );
  }

  Future<void> _scanResidence() async {
    final pack = await openSupplierVerificationScanner(
      context,
      mode: IdScanCardMode.residence,
    );
    if (pack == null || !mounted) return;
    await _uploadBytes(
      'RESIDENCE_CARD_FRONT',
      pack.idFrontBytes,
      cameraCapture: true,
      qualityKind: KycCaptureKind.idCard,
      captureSource: pack.captureSource,
      clientQuality: pack.clientQuality,
      ocrNationalIdHint: pack.ocrNationalIdHint,
    );
    if (!mounted) return;
    if (pack.hasBack) {
      await _uploadBytes(
        'RESIDENCE_CARD_BACK',
        pack.idBackBytes,
        cameraCapture: true,
        qualityKind: KycCaptureKind.idCard,
        captureSource: pack.captureSource,
        clientQuality: pack.clientQuality,
      );
      if (!mounted) return;
    }
    await _uploadBytes(
      'SELFIE_WITH_ID',
      pack.selfieBytes,
      cameraCapture: true,
      qualityKind: KycCaptureKind.selfie,
      captureSource: pack.captureSource,
      clientQuality: pack.clientQuality,
    );
  }

  Future<void> _captureSelfie() async {
    final bytes = await openKycSelfieCapture(context);
    if (bytes == null || !mounted) return;
    await _uploadBytes(
      'SELFIE_WITH_ID',
      bytes,
      cameraCapture: true,
      qualityKind: KycCaptureKind.selfie,
    );
  }

  Future<void> _captureCompany(String kind, String titleKey) async {
    final bytes = await openKycDocumentCapture(
      context,
      titleKey: titleKey,
      kind: kind,
    );
    if (bytes == null || !mounted) return;
    await _uploadBytes(
      kind,
      bytes,
      cameraCapture: true,
      qualityKind: KycCaptureKind.companyDoc,
    );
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

  Future<void> _next() async {
    final strings = ref.read(stringsProvider);
    kycLog('kyc_step_view', extras: {'step': _step});
    setState(() => _busy = true);
    try {
      await _flushRetryQueue();
      if (!mounted) return;
      if (_step == 0) {
        if (_legalName.text.trim().length < 5 ||
            _dob.text.trim().isEmpty ||
            _phone.text.trim().length < 10) {
          ApiErrors.showMessage(context, strings.tr('kyc_fill_step1'));
          return;
        }
        if (_phoneFixPending) {
          ApiErrors.showMessage(
            context,
            strings.tr('kyc_missing_phone_update'),
          );
          return;
        }
        await _saveProfile(onboardingStep: 2);
        if (!mounted) return;
        setState(() => _step = 1);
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
        await _saveProfile(onboardingStep: _isCompany ? 3 : 4);
        if (!mounted) return;
        setState(() => _step = 2);
      } else if (_step == 2 && _isCompany) {
        if (_tradeName.text.trim().isEmpty ||
            _storeAddress.text.trim().isEmpty ||
            _lat == null ||
            _lng == null) {
          ApiErrors.showMessage(context, strings.tr('kyc_fill_step3'));
          return;
        }
        if (!_uploadedKinds.contains('COMPANY_INCORPORATION') &&
            !_uploadedKinds.contains('COMMERCIAL_LICENSE')) {
          ApiErrors.showMessage(
            context,
            strings.tr('kyc_company_doc_required'),
          );
          return;
        }
        await _saveProfile(onboardingStep: 4);
        if (!mounted) return;
        setState(() => _step = 3);
      } else if (_isLastStep) {
        if (!_docsOk || !_liabilityOk) {
          ApiErrors.showMessage(context, strings.tr('kyc_terms_required'));
          return;
        }
        if (_phoneFixPending) {
          ApiErrors.showMessage(
            context,
            strings.tr('kyc_missing_phone_update'),
          );
          return;
        }
        kycLog('kyc_submit_tap');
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
        kycLog('kyc_submit_ok');
        ref.invalidate(sellerKycProvider);
        _forceWizard = false;
        if (mounted) {
          ApiErrors.showMessage(context, strings.tr('kyc_submitted'));
        }
        return;
      }
      HapticFeedback.selectionClick();
      ref.invalidate(sellerKycProvider);
    } catch (e) {
      kycLog('kyc_submit_err', extras: {'error': e.runtimeType.toString()});
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() {
    setState(() {
      if (_step == 2 && !_isCompany) {
        _step = 1;
      } else if (_step > 0) {
        _step -= 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(sellerKycProvider);
    async.whenData(_hydrate);

    final snap = async.asData?.value;
    // REJECTED (or DRAFT with open fixIssues): show hub until Fix; then wizard.
    final rejectedHub = snap != null &&
        !_forceWizard &&
        (snap.verificationStatus == 'REJECTED' ||
            (snap.verificationStatus == 'DRAFT' && snap.hasFixIssues));
    final pendingOrSuspended = snap != null &&
        (snap.isPending || snap.isSuspended) &&
        !_forceWizard;

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('kyc_title'),
      ),
      childPad: true,
      child: async.when(
        loading: () => const LaniRowSkeleton(padding: EdgeInsets.zero),
        error: (e, _) => Center(
          child: LaniErrorBody(
            message: ApiErrors.message(e, strings.valueOrNull),
            retryLabel: strings.tr('retry'),
            onRetry: () => ref.invalidate(sellerKycProvider),
          ),
        ),
        data: (s) {
          if (pendingOrSuspended || rejectedHub) {
            return ListView(
              children: [
                LaniFadeRise(
                  child: KycStatusHub(
                    snap: s,
                    strings: strings,
                    onFix: (s.verificationStatus == 'REJECTED' ||
                            (s.verificationStatus == 'DRAFT' && s.hasFixIssues))
                        ? () => setState(() {
                              _forceWizard = true;
                              _step = s.firstFixStep(
                                localUploaded: _uploadedKinds,
                              );
                            })
                        : null,
                  ),
                ),
              ],
            );
          }
          if (s.isApproved && !_forceWizard) {
            return ListView(
              children: [
                KycStatusHub(snap: s, strings: strings),
              ],
            );
          }

          final stepLabels = <String>[
            strings.tr('kyc_step_identity'),
            strings.tr('kyc_step_documents'),
            if (_isCompany) strings.tr('kyc_step_company'),
            strings.tr('kyc_step_terms'),
          ];

          return ListView(
            children: [
              LaniFadeRise(
                child: _StepHeader(
                  step: _step,
                  labels: stepLabels,
                ),
              ),
              const SizedBox(height: 12),
              if (s.hasFixIssues) ...[
                KycFixIssuesBanner(issues: s.fixIssues, strings: strings),
                const SizedBox(height: 12),
              ],
              KycChecklist(missingKeys: _missing, strings: strings),
              if (_missing.isNotEmpty) const SizedBox(height: 12),
              LaniFadeRise(
                key: ValueKey('kyc-step-$_step'),
                child: _stepBody(strings, s),
              ),
              if (_retryQueue.isNotEmpty) ...[
                const SizedBox(height: 10),
                LaniOutlineButton(
                  label: strings.tr('kyc_retry_capture'),
                  onPress: _busy ? null : _flushRetryQueue,
                ),
              ],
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
                  onPress: _busy ? null : _back,
                ),
              ],
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Map<String, String> _fieldHints(SellerKycSnapshot s) {
    final map = <String, String>{};
    for (final issue in s.fixIssues.where((i) => i.scope == 'profile')) {
      final label = ref.read(stringsProvider).tr(issue.l10nKey);
      final note = (issue.note ?? '').trim();
      final text = note.isEmpty ? label : '$label. $note';
      map[issue.target] = text;
      // Address preset targets addressDetail — surface on sibling fields too.
      if (issue.target == 'addressDetail' || issue.code == 'profile_address') {
        map.putIfAbsent('governorate', () => text);
        map.putIfAbsent('city', () => text);
        map.putIfAbsent('district', () => text);
        map.putIfAbsent('addressDetail', () => text);
      }
      if (issue.target == 'storeLocation') {
        map.putIfAbsent('storeAddress', () => text);
      }
    }
    return map;
  }

  Widget _stepBody(AsyncValue<AppStrings> strings, SellerKycSnapshot s) {
    final hints = _fieldHints(s);
    if (_step == 0) {
      return KycStepIdentity(
        strings: strings,
        accountType: _accountType,
        onAccountType: (v) => setState(() => _accountType = v),
        legalName: _legalName,
        dob: _dob,
        phone: _phone,
        walletRail: _walletRail,
        onWalletRail: (v) => setState(() => _walletRail = v),
        walletNumber: _walletNumber,
        onPickDob: _pickDob,
        fieldHints: hints,
        onUpdateAccountPhone: (hints['phoneE164'] != null || _phoneFixPending)
            ? (_busy ? null : _editPhoneInline)
            : null,
      );
    }
    if (_step == 1) {
      return KycStepDocuments(
        strings: strings,
        nationalId: _nationalId,
        governorate: _governorate,
        city: _city,
        district: _district,
        address: _address,
        uploadedKinds: _uploadedKinds,
        rejectReasons: _docRejectReasons,
        previews: _previews,
        onScanNationalId: _scanNationalId,
        onScanResidence: _scanResidence,
        onSelfie: _captureSelfie,
        busy: _busy,
        fieldHints: hints,
      );
    }
    if (_step == 2 && _isCompany) {
      return KycStepCompany(
        strings: strings,
        tradeName: _tradeName,
        storeAddress: _storeAddress,
        lat: _lat,
        lng: _lng,
        uploadedKinds: _uploadedKinds,
        previews: _previews,
        onPickPin: _pickStorePin,
        onCaptureIncorporation: () => _captureCompany(
          'COMPANY_INCORPORATION',
          'kyc_doc_incorporation',
        ),
        onCaptureLicense: () =>
            _captureCompany('COMMERCIAL_LICENSE', 'kyc_doc_license'),
        busy: _busy,
        fieldHints: hints,
        rejectReasons: _docRejectReasons,
      );
    }
    return KycStepTerms(
      strings: strings,
      termsVersion: _termsVersion,
      docsOk: _docsOk,
      liabilityOk: _liabilityOk,
      onDocsOk: (v) => setState(() => _docsOk = v),
      onLiabilityOk: (v) => setState(() => _liabilityOk = v),
      busy: _busy,
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.labels});
  final int step;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final total = labels.length;
    final idx = (step + 1).clamp(1, total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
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
        ),
        const SizedBox(height: 8),
        Text(
          labels[(idx - 1).clamp(0, labels.length - 1)],
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: LaniColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
