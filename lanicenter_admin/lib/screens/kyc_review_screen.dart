import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/kyc/kyc_fix_issues.dart';
import 'package:lanicenter_admin/core/optimistic.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/features/kyc/kyc_supplier_dossier_pdf.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final kycFilterProvider = StateProvider.autoDispose<String>(
  (ref) => 'PENDING_REVIEW',
);

final kycListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final status = ref.watch(kycFilterProvider);
  return ref.watch(platformApiProvider).listKycSellers(status: status);
});

class KycReviewScreen extends ConsumerWidget {
  const KycReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final filter = ref.watch(kycFilterProvider);
    final async = ref.watch(kycListProvider);

    return AdminPage(
      title: strings.tr('kyc_review_title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                for (final s in const [
                  'PENDING_REVIEW',
                  'REJECTED',
                  'APPROVED',
                  'SUSPENDED',
                  'DRAFT',
                  'ALL',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LaniFilterChip(
                      label: kycStatusLabel(strings, s),
                      selected: filter == s,
                      onSelected: (_) =>
                          ref.read(kycFilterProvider.notifier).state = s,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () => ref.invalidate(kycListProvider),
              builder: (items) {
                if (items.isEmpty) {
                  return Center(child: Text(strings.tr('kyc_review_empty')));
                }
                return ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final row = items[i];
                    final profile = row['kycProfile'] is Map
                        ? Map<String, dynamic>.from(row['kycProfile'] as Map)
                        : <String, dynamic>{};
                    final name = '${profile['legalFullName'] ?? row['name'] ?? ''}';
                    final status = '${row['verificationStatus'] ?? ''}';
                    return LaniPanel(
                      child: InkWell(
                        onTap: () => _openDetail(context, ref, '${row['id']}'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    name.isEmpty ? '${row['name']}' : name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                LaniStatusBadge(
                                  label: kycStatusLabel(strings, status),
                                  tone: status == 'PENDING_REVIEW'
                                      ? LaniTone.warning
                                      : status == 'APPROVED'
                                          ? LaniTone.success
                                          : LaniTone.danger,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${row['phone'] ?? ''} · ${kycAccountLabel(strings, '${profile['accountType'] ?? ''}')}',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                            if ('${row['rejectionReason'] ?? ''}'.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '${row['rejectionReason']}',
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openDetail(
    BuildContext context,
    WidgetRef ref,
    String sellerId,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => KycSellerDetailScreen(sellerId: sellerId),
      ),
    );
    ref.invalidate(kycListProvider);
  }
}

class KycSellerDetailScreen extends ConsumerStatefulWidget {
  const KycSellerDetailScreen({super.key, required this.sellerId});

  final String sellerId;

  @override
  ConsumerState<KycSellerDetailScreen> createState() =>
      _KycSellerDetailScreenState();
}

class _KycSellerDetailScreenState extends ConsumerState<KycSellerDetailScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;
  String? _verificationOverlay;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final data =
          await ref.read(platformApiProvider).getKycSeller(widget.sellerId);
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) {
        setState(() => _error = ApiErrors.message(e, ref.read(stringsProvider).valueOrNull));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Uint8List?> _fetchDocBytes(String docId) async {
    try {
      return await ref.read(platformApiProvider).fetchKycDocumentBytes(
            sellerId: widget.sellerId,
            docId: docId,
          );
    } catch (_) {
      return null;
    }
  }

  Future<void> _printDossier({required bool share}) async {
    final strings = ref.read(stringsProvider);
    final data = _data;
    if (data == null) return;
    setState(() => _busy = true);
    try {
      ApiErrors.showMessage(context, strings.tr('kyc_dossier_busy'));
      if (share) {
        await KycSupplierDossierPdf.share(
          data,
          fetchDocumentBytes: _fetchDocBytes,
        );
      } else {
        await KycSupplierDossierPdf.printOrShare(
          data,
          fetchDocumentBytes: _fetchDocBytes,
        );
      }
    } catch (e) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('kyc_dossier_failed'));
        ApiErrors.showSnack(context, ref, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _displayVerificationStatus(Map<String, dynamic>? seller) {
    if (_verificationOverlay != null) return _verificationOverlay;
    final raw = seller?['verificationStatus'];
    return raw == null ? null : '$raw';
  }

  LaniTone _kycTone(String status) {
    if (status == 'PENDING_REVIEW') return LaniTone.warning;
    if (status == 'APPROVED') return LaniTone.success;
    return LaniTone.danger;
  }

  Future<void> _approve() async {
    final strings = ref.read(stringsProvider);
    final prior = _verificationOverlay;
    await runOptimistic(
      apply: () => setState(() => _verificationOverlay = 'APPROVED'),
      revert: () => setState(() => _verificationOverlay = prior),
      sync: () async {
        await ref.read(platformApiProvider).approveKycSeller(widget.sellerId);
        if (mounted) {
          ApiErrors.showMessage(context, strings.tr('kyc_approved_toast'));
          Navigator.of(context).pop();
        }
      },
      onError: (e) {
        if (mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Future<void> _reject() async {
    final strings = ref.read(stringsProvider);
    final reason = TextEditingController();
    final docs = (_data?['documents'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final kinds = <String>{
      for (final d in docs) '${d['kind']}'.trim(),
    }..removeWhere((k) => k.isEmpty);
    if (kinds.isEmpty) {
      kinds.addAll(kycDocKinds);
    }

    // document: "kind|code" ; profile: code
    final selectedDoc = <String>{};
    final selectedProfile = <String>{};
    String? activeDocKind = kinds.isEmpty ? null : kinds.first;

    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('kyc_send_back_title')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('kyc_send_back'),
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniTextField(
            controller: reason,
            label: strings.tr('kyc_send_back_summary'),
            maxLines: 3,
          ),
          const SizedBox(height: 14),
          Text(
            strings.tr('kyc_fix_docs_section'),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in kinds)
                AdminPillButton(
                  filled: activeDocKind == k,
                  label: strings.tr(kycDocKindL10nKey(k)),
                  onPress: () => setLocal(() => activeDocKind = k),
                ),
            ],
          ),
          if (activeDocKind != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final meta in kycDocIssueCodes)
                  AdminPillButton(
                    filled: selectedDoc.contains(
                      '$activeDocKind|${meta.code}',
                    ),
                    label: strings.tr(meta.l10nKey),
                    onPress: () {
                      setLocal(() {
                        final key = '$activeDocKind|${meta.code}';
                        if (selectedDoc.contains(key)) {
                          selectedDoc.remove(key);
                        } else {
                          selectedDoc.add(key);
                        }
                      });
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(
            strings.tr('kyc_fix_profile_section'),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final meta in kycProfileIssueCodes)
                AdminPillButton(
                  filled: selectedProfile.contains(meta.code),
                  label: strings.tr(meta.l10nKey),
                  onPress: () {
                    setLocal(() {
                      if (selectedProfile.contains(meta.code)) {
                        selectedProfile.remove(meta.code);
                      } else {
                        selectedProfile.add(meta.code);
                      }
                    });
                  },
                ),
            ],
          ),
        ],
      ),
    );
    if (ok != true) return;

    final issues = <Map<String, dynamic>>[];
    for (final key in selectedDoc) {
      final parts = key.split('|');
      if (parts.length != 2) continue;
      issues.add(
        KycFixIssueDraft(
          code: parts[1],
          scope: 'document',
          target: parts[0],
        ).toJson(),
      );
    }
    for (final code in selectedProfile) {
      final meta = kycProfileIssueCodes.firstWhere((m) => m.code == code);
      issues.add(
        KycFixIssueDraft(
          code: code,
          scope: 'profile',
          target: meta.defaultTarget ?? code,
        ).toJson(),
      );
    }
    if (reason.text.trim().length < 3 || issues.isEmpty) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('kyc_send_back_need_issues'));
      }
      return;
    }

    final prior = _verificationOverlay;
    await runOptimistic(
      apply: () => setState(() => _verificationOverlay = 'REJECTED'),
      revert: () => setState(() => _verificationOverlay = prior),
      sync: () async {
        await ref.read(platformApiProvider).rejectKycSeller(
              widget.sellerId,
              rejectionReason: reason.text.trim(),
              issues: issues,
            );
        if (mounted) {
          ApiErrors.showMessage(context, strings.tr('kyc_sent_back_toast'));
          Navigator.of(context).pop();
        }
      },
      onError: (e) {
        if (mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Future<void> _suspend() async {
    final strings = ref.read(stringsProvider);
    final reason = TextEditingController(
      text: strings.tr('suspended_by_platform'),
    );
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('kyc_suspend_title')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('kyc_suspend'),
      body: (ctx, _) => LaniTextField(
        controller: reason,
        label: strings.tr('kyc_suspend_reason'),
        maxLines: 2,
      ),
    );
    if (ok != true) return;
    final prior = _verificationOverlay;
    await runOptimistic(
      apply: () => setState(() => _verificationOverlay = 'SUSPENDED'),
      revert: () => setState(() => _verificationOverlay = prior),
      sync: () async {
        await ref.read(platformApiProvider).suspendKycSeller(
              widget.sellerId,
              reason: reason.text.trim(),
            );
        if (mounted) {
          ApiErrors.showMessage(context, strings.tr('kyc_suspended_toast'));
          Navigator.of(context).pop();
        }
      },
      onError: (e) {
        if (mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final data = _data;
    final seller = data == null
        ? null
        : Map<String, dynamic>.from(data['seller'] as Map? ?? {});
    final profile = data == null
        ? null
        : Map<String, dynamic>.from(data['profile'] as Map? ?? {});
    final docs = data == null
        ? const <Map<String, dynamic>>[]
        : (data['documents'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
    final legal = data == null
        ? const <Map<String, dynamic>>[]
        : (data['legalAcceptances'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
    final forensic = data == null
        ? const <Map<String, dynamic>>[]
        : (data['forensicEvents'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
    final captureAssist = data == null
        ? const <String, dynamic>{}
        : Map<String, dynamic>.from(data['captureAssist'] as Map? ?? {});
    Map<String, dynamic>? docByKind(String kind) {
      for (final d in docs) {
        if ('${d['kind']}' == kind) return d;
      }
      return null;
    }
    final idFront = docByKind('NATIONAL_ID_FRONT') ??
        docByKind('RESIDENCE_CARD_FRONT');
    final selfie = docByKind('SELFIE_WITH_ID');
    final showCompare = idFront != null && selfie != null;
    final compareDocIds = <String>{
      if (showCompare) '${idFront['id']}',
      if (showCompare) '${selfie['id']}',
    };
    // Avoid duplicate thumbs: compare strip owns front+selfie when both exist.
    final listDocs = showCompare
        ? docs.where((d) => !compareDocIds.contains('${d['id']}')).toList()
        : docs;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          profile?['legalFullName']?.toString() ??
              strings.tr('kyc_review_title'),
        ),
        actions: [
          if (data != null)
            IconButton(
              tooltip: strings.tr('kyc_print_dossier'),
              onPressed: _busy ? null : () => _printDossier(share: false),
              icon: const Icon(Icons.print_outlined),
            ),
          if (data != null)
            IconButton(
              tooltip: strings.tr('kyc_share_dossier'),
              onPressed: _busy ? null : () => _printDossier(share: true),
              icon: const Icon(Icons.ios_share_outlined),
            ),
        ],
      ),
      body: _busy && data == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? LaniErrorBody(
                  message: _error!,
                  retryLabel: strings.tr('retry'),
                  onRetry: _load,
                )
              : data == null
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        LaniPanel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LaniStatusBadge(
                                label: kycStatusLabel(
                                  strings,
                                  _displayVerificationStatus(seller) ?? '',
                                ),
                                tone: _kycTone(
                                  _displayVerificationStatus(seller) ?? '',
                                ),
                              ),
                              const SizedBox(height: 10),
                              _kv(strings.tr('kyc_field_national_id'), profile?['nationalIdNumber']),
                              if ('${captureAssist['ocrNationalIdHint'] ?? ''}'.isNotEmpty)
                                _kv(
                                  strings.tr('kyc_assist_ocr_hint'),
                                  captureAssist['ocrNationalIdHint'],
                                ),
                              if (captureAssist['nationalIdMismatch'] == true)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: LaniStatusBadge(
                                    label: strings.tr('kyc_assist_id_mismatch'),
                                    tone: LaniTone.danger,
                                  ),
                                ),
                              _kv(strings.tr('phone'), profile?['phoneE164']),
                              _kv(strings.tr('kyc_field_dob'), profile?['dateOfBirth']),
                              _kv(
                                strings.tr('kyc_field_type'),
                                kycAccountLabel(
                                  strings,
                                  '${profile?['accountType'] ?? ''}',
                                ),
                              ),
                              _kv(strings.tr('kyc_field_governorate'), profile?['governorate']),
                              _kv(strings.tr('kyc_field_city'), profile?['city']),
                              _kv(strings.tr('kyc_field_district'), profile?['district']),
                              _kv(strings.tr('kyc_field_address'), profile?['addressDetail']),
                              _kv(strings.tr('kyc_field_trade_name'), profile?['tradeName']),
                              _kv(strings.tr('kyc_field_store'), profile?['storeAddress']),
                              if (profile?['storeLat'] != null)
                                _kv(
                                  strings.tr('kyc_field_gps'),
                                  '${profile?['storeLat']}, ${profile?['storeLng']}',
                                ),
                              if (seller?['rejectionReason'] != null)
                                _kv(
                                  strings.tr('kyc_send_back_summary'),
                                  seller?['rejectionReason'],
                                ),
                              ..._fixIssueRows(strings, profile),
                            ],
                          ),
                        ),
                        if (showCompare) ...[
                          const SizedBox(height: 12),
                          Text(
                            strings.tr('kyc_assist_compare'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            strings.tr('kyc_assist_compare_hint'),
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: LaniTokens.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      kycKindLabel(strings, '${idFront['kind'] ?? ''}'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _KycDocThumb(
                                      sellerId: widget.sellerId,
                                      docId: '${idFront['id']}'.trim(),
                                      kind: '${idFront['kind'] ?? ''}',
                                      openLabel: strings.tr('kyc_open_media'),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      kycKindLabel(strings, '${selfie['kind'] ?? ''}'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _KycDocThumb(
                                      sellerId: widget.sellerId,
                                      docId: '${selfie['id']}'.trim(),
                                      kind: '${selfie['kind'] ?? ''}',
                                      openLabel: strings.tr('kyc_open_media'),
                                      portrait: true,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        Text(
                          strings.tr('kyc_documents'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        if (showCompare && listDocs.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 8),
                            child: Text(
                              strings.tr('kyc_assist_compare_covers'),
                              style: TextStyle(
                                fontSize: 12,
                                color: LaniTokens.muted,
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        for (final d in listDocs) ...[
                          Text(
                            '${kycKindLabel(strings, '${d['kind'] ?? ''}')} · ${kycStatusLabel(strings, '${d['status'] ?? ''}')}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if ('${d['captureSource'] ?? ''}'.isNotEmpty ||
                              '${d['clientQuality'] ?? ''}'.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2, bottom: 4),
                              child: Text(
                                [
                                  if ('${d['captureSource'] ?? ''}'.isNotEmpty)
                                    '${strings.tr('kyc_assist_capture')}: ${d['captureSource']}',
                                  if ('${d['clientQuality'] ?? ''}'.isNotEmpty)
                                    '${strings.tr('kyc_assist_quality')}: ${d['clientQuality']}',
                                ].join(' · '),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: LaniTokens.muted,
                                ),
                              ),
                            ),
                          const SizedBox(height: 6),
                          if ('${d['id'] ?? ''}'.trim().isNotEmpty)
                            _KycDocThumb(
                              sellerId: widget.sellerId,
                              docId: '${d['id']}'.trim(),
                              kind: '${d['kind'] ?? ''}',
                              openLabel: strings.tr('kyc_open_media'),
                              portrait: '${d['kind']}' == 'SELFIE_WITH_ID',
                            ),
                          const SizedBox(height: 14),
                        ],
                        if (legal.isNotEmpty) ...[
                          Text(
                            strings.tr('kyc_legal'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          LaniPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final row in legal.take(5))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      '${row['termsVersion']} · ${row['locale']} · ${row['acceptedAt']} · ${strings.tr('kyc_field_ip', {'ip': '${row['ipAddress'] ?? ''}'})}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (forensic.isNotEmpty) ...[
                          Text(
                            strings.tr('kyc_forensic'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          LaniPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final row in forensic.take(12))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      '${row['createdAt']} · ${auditActionLabel(strings, '${row['action'] ?? ''}')} · ${row['ipAddress'] ?? ''}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            AdminPillButton(
                              label: strings.tr('kyc_print_dossier'),
                              onPress: _busy
                                  ? null
                                  : () => _printDossier(share: false),
                            ),
                            AdminPillButton(
                              label: strings.tr('kyc_share_dossier'),
                              onPress: _busy
                                  ? null
                                  : () => _printDossier(share: true),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        LaniPrimaryButton(
                          label: strings.tr('kyc_approve'),
                          onPress: _busy ? null : _approve,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            AdminPillButton(
                              label: strings.tr('kyc_send_back'),
                              onPress: _busy ? null : _reject,
                            ),
                            AdminPillButton(
                              label: strings.tr('kyc_suspend'),
                              onPress: _busy ? null : _suspend,
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
    );
  }

  List<Widget> _fixIssueRows(
    AsyncValue<AppStrings> strings,
    Map<String, dynamic>? profile,
  ) {
    final raw = profile?['fixIssues'];
    if (raw is! List || raw.isEmpty) return const [];
    final out = <Widget>[
      const SizedBox(height: 8),
      Text(
        strings.tr('kyc_fix_issues_heading'),
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
      const SizedBox(height: 6),
    ];
    for (final row in raw.whereType<Map>()) {
      final code = '${row['code'] ?? ''}';
      final target = '${row['target'] ?? ''}';
      final note = '${row['note'] ?? ''}'.trim();
      final label = strings.tr('kyc_issue_$code');
      final line = note.isEmpty ? '$label · $target' : '$label · $target — $note';
      out.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            '• $line',
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: LaniTokens.muted,
            ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _kv(String k, Object? v) {
    final s = '${v ?? ''}'.trim();
    if (s.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              k,
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(child: Text(s, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

/// Loads KYC media with platform Bearer and shows it in-app only.
class _KycDocThumb extends ConsumerStatefulWidget {
  const _KycDocThumb({
    required this.sellerId,
    required this.docId,
    required this.kind,
    required this.openLabel,
    this.portrait = false,
  });

  final String sellerId;
  final String docId;
  final String kind;
  final String openLabel;
  final bool portrait;

  @override
  ConsumerState<_KycDocThumb> createState() => _KycDocThumbState();
}

class _KycDocThumbState extends ConsumerState<_KycDocThumb> {
  Uint8List? _bytes;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bytes = await ref.read(platformApiProvider).fetchKycDocumentBytes(
            sellerId: widget.sellerId,
            docId: widget.docId,
          );
      if (mounted) {
        setState(() {
          _bytes = bytes;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  void _openFullScreen() {
    final bytes = _bytes;
    if (bytes == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(widget.kind),
          ),
          body: InteractiveViewer(
            minScale: 0.5,
            maxScale: 5,
            child: Center(child: Image.memory(bytes)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: widget.portrait ? 3 / 4 : 85.6 / 54,
        child: Material(
          color: const Color(0x11000000),
          child: InkWell(
            onTap: _bytes != null ? _openFullScreen : (_error != null ? _load : null),
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _bytes != null
                    ? Image.memory(_bytes!, fit: BoxFit.cover)
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            widget.openLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
          ),
        ),
      ),
    );
  }
}
