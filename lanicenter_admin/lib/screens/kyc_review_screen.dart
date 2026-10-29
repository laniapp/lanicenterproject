import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';
import 'package:url_launcher/url_launcher.dart';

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
                      label: s,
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
                                  label: status,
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
                              '${row['phone'] ?? ''} · ${profile['accountType'] ?? ''}',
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
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).approveKycSeller(widget.sellerId);
      if (mounted) {
        ApiErrors.showMessage(context, 'Approved');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final reason = TextEditingController();
    final ok = await showAppFormSheetSave(
      context: context,
      title: const Text('Reject KYC'),
      cancelLabel: 'Cancel',
      saveLabel: 'Reject',
      body: (ctx, _) => LaniTextField(
        controller: reason,
        label: 'Rejection reason',
        maxLines: 3,
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).rejectKycSeller(
            widget.sellerId,
            rejectionReason: reason.text.trim(),
          );
      if (mounted) {
        ApiErrors.showMessage(context, 'Rejected');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _suspend() async {
    final reason = TextEditingController(text: 'Suspended by platform');
    final ok = await showAppFormSheetSave(
      context: context,
      title: const Text('Suspend seller'),
      cancelLabel: 'Cancel',
      saveLabel: 'Suspend',
      body: (ctx, _) => LaniTextField(
        controller: reason,
        label: 'Reason',
        maxLines: 2,
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).suspendKycSeller(
            widget.sellerId,
            reason: reason.text.trim(),
          );
      if (mounted) {
        ApiErrors.showMessage(context, 'Suspended');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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

    return Scaffold(
      appBar: AppBar(
        title: Text(profile?['legalFullName']?.toString() ?? 'KYC review'),
      ),
      body: _busy && data == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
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
                                label: '${seller?['verificationStatus'] ?? ''}',
                                tone: LaniTone.warning,
                              ),
                              const SizedBox(height: 10),
                              _kv('National ID', profile?['nationalIdNumber']),
                              _kv('Phone', profile?['phoneE164']),
                              _kv('DOB', profile?['dateOfBirth']),
                              _kv('Type', profile?['accountType']),
                              _kv('Governorate', profile?['governorate']),
                              _kv('City', profile?['city']),
                              _kv('District', profile?['district']),
                              _kv('Address', profile?['addressDetail']),
                              _kv('Trade name', profile?['tradeName']),
                              _kv('Store', profile?['storeAddress']),
                              if (profile?['storeLat'] != null)
                                _kv(
                                  'GPS',
                                  '${profile?['storeLat']}, ${profile?['storeLng']}',
                                ),
                              if (seller?['rejectionReason'] != null)
                                _kv('Rejection', seller?['rejectionReason']),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Documents',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final d in docs) ...[
                          Text(
                            '${d['kind']} · ${d['status']}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          if ('${d['signedUrl'] ?? ''}'.isNotEmpty)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: AspectRatio(
                                aspectRatio: 85.6 / 54,
                                child: Image.network(
                                  '${d['signedUrl']}',
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => InkWell(
                                    onTap: () => launchUrl(
                                      Uri.parse('${d['signedUrl']}'),
                                    ),
                                    child: const ColoredBox(
                                      color: Color(0x11000000),
                                      child: Center(
                                        child: Text('Open signed URL'),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 14),
                        ],
                        LaniPrimaryButton(
                          label: 'Approve',
                          onPress: _busy ? null : _approve,
                        ),
                        const SizedBox(height: 8),
                        LaniOutlineButton(
                          label: 'Reject…',
                          onPress: _busy ? null : _reject,
                        ),
                        const SizedBox(height: 8),
                        LaniOutlineButton(
                          label: 'Suspend…',
                          onPress: _busy ? null : _suspend,
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
    );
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
