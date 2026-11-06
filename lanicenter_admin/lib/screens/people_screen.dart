import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  final _id = TextEditingController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  Map<String, dynamic>? _dossier;
  bool _busy = false;

  @override
  void dispose() {
    _id.dispose();
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  String _t(String key, String fallback) {
    final s = ref.read(stringsProvider).valueOrNull;
    return s?.softMin(key, fallback) ?? fallback;
  }

  String _copyLabel() {
    final lang = ref.watch(localeProvider);
    final fallback = switch (lang) {
      AppLang.ckb || AppLang.bad => 'کۆپی',
      AppLang.ar => 'نسخ',
      AppLang.en => 'Copy',
    };
    return ref.watch(stringsProvider).softMin('copy_id', fallback);
  }

  String _roleLabel(String raw, {required bool store}) {
    return accountRoleLabel(ref.watch(stringsProvider), raw, store: store);
  }

  String _statusLabel(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return value;
    final strings = ref.watch(stringsProvider);
    final order = orderStatusLabel(strings, value);
    if (order != value) return order;
    final application = applicationStatusLabel(strings, value);
    if (application != value) return application;
    final key = switch (value.toUpperCase()) {
      'ACTIVE' => 'status_active',
      'SUSPENDED' => 'status_suspended',
      _ => '',
    };
    if (key.isEmpty) return value;
    return _t(key, value);
  }

  String _bizLabel(String raw) {
    final key = switch (raw.trim().toUpperCase()) {
      'JWMLA_SELLER' => 'biz_type_jwmla',
      'MWFRED_SELLER' => 'biz_type_mwfred',
      'DIVIDER' => 'biz_type_divider',
      _ => '',
    };
    if (key.isEmpty) return raw;
    return _t(key, raw);
  }

  Future<void> _lookup() async {
    final id = _id.text.trim();
    if (id.length < 4) return;
    setState(() => _busy = true);
    try {
      final dossier = await ref.read(platformApiProvider).lookupPerson(id);
      if (!mounted) return;
      setState(() => _dossier = dossier);
    } catch (e) {
      if (!mounted) return;
      setState(() => _dossier = null);
      ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send({required String audience, required String kind, String? id}) async {
    if (audience.startsWith('all-')) {
      final ok = await showAppFormSheetSave(
        context: context,
        title: Text(_t('people_send', 'Send notification')),
        cancelLabel: _t('cancel', 'Cancel'),
        saveLabel: _t('people_send', 'Send notification'),
        body: (ctx, _) => Text(
          audience == 'all-buyers'
              ? _t('people_version_buyers', 'New version to buyers')
              : _t('people_version_sellers', 'New version to sellers'),
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      final result = await ref.read(platformApiProvider).notifyPerson(
            audience: audience,
            id: id,
            kind: kind,
            title: _title.text,
            body: _body.text,
          );
      if (!mounted) return;
      final sent = result['sent'] ?? 0;
      ApiErrors.showMessage(context, '${_t('people_sent', 'Notification sent')} ($sent)');
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPerson() async {
    final dossier = _dossier;
    if (dossier == null) return;
    final kind = '${dossier['kind'] ?? ''}';
    final person = dossier['person'] is Map
        ? Map<String, dynamic>.from(dossier['person'] as Map)
        : <String, dynamic>{};
    final store = dossier['store'] is Map
        ? Map<String, dynamic>.from(dossier['store'] as Map)
        : null;
    final id = '${person['id'] ?? ''}';
    if (id.length < 8) return;
    final name = TextEditingController(text: '${person['name'] ?? ''}');
    final phone = TextEditingController(text: '${person['phone'] ?? ''}');
    final email = TextEditingController(text: '${person['email'] ?? ''}');
    final avatar = TextEditingController(text: '${person['avatarUrl'] ?? ''}');
    final password = TextEditingController();
    final logo = TextEditingController();
    var verified =
        '${store?['verificationStatus'] ?? person['verificationStatus'] ?? ''}' ==
            'APPROVED';
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(_t('people_edit', 'Edit this person')),
      cancelLabel: _t('cancel', 'Cancel'),
      saveLabel: _t('save', 'Save'),
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(controller: name, label: _t('name', 'Name')),
          const LaniFieldGap(),
          LaniTextField(controller: phone, label: _t('phone', 'Phone')),
          if (kind != 'seller') ...[
            const LaniFieldGap(),
            LaniTextField(controller: email, label: _t('email', 'Email')),
            const LaniFieldGap(),
            LaniTextField(controller: avatar, label: _t('avatar', 'Photo')),
            const LaniFieldGap(),
            LaniTextField(
              controller: password,
              obscure: true,
              label: _t('people_new_password', 'New password'),
            ),
            const SizedBox(height: 6),
            Text(
              _t(
                'people_password_hint',
                'Leave blank to keep the current password',
              ),
            ),
          ],
          if (kind != 'buyer') ...[
            const LaniFieldGap(),
            LaniTextField(controller: logo, label: _t('people_logo', 'Store logo')),
            const LaniFieldGap(),
            LaniFilterChip(
              label: _t('people_verified_store', 'Verified store'),
              selected: verified,
              onSelected: (_) => setLocal(() => verified = !verified),
            ),
          ],
        ],
      ),
    );
    if (ok != true) {
      name.dispose();
      phone.dispose();
      email.dispose();
      avatar.dispose();
      password.dispose();
      logo.dispose();
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).updatePersonProfile(
            id: id,
            kind: kind,
            name: name.text.trim(),
            phone: phone.text.trim(),
            email: kind == 'seller' ? null : email.text.trim(),
            avatarUrl: kind == 'seller' ? null : avatar.text.trim(),
            password: password.text.trim().isEmpty ? null : password.text,
            logo: kind == 'buyer' || logo.text.trim().isEmpty ? null : logo.text.trim(),
            verified: kind == 'buyer' ? null : verified,
          );
      if (!mounted) return;
      await _lookup();
      if (!mounted) return;
      ApiErrors.showMessage(context, _t('people_edit_saved', 'Saved'));
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      name.dispose();
      phone.dispose();
      email.dispose();
      avatar.dispose();
      password.dispose();
      logo.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setDeviceBan(bool active) async {
    final id = _id.text.trim();
    if (id.length < 4) return;
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(
        active
            ? _t('people_ban_device', 'Ban this person\'s devices')
            : _t('people_unban_device', 'Allow this person\'s devices'),
      ),
      cancelLabel: _t('cancel', 'Cancel'),
      saveLabel: active
          ? _t('people_ban_device', 'Ban this person\'s devices')
          : _t('people_unban_device', 'Allow this person\'s devices'),
      body: (ctx, _) => Text(
        active
            ? _t('people_ban_device', 'Ban this person\'s devices')
            : _t('people_unban_device', 'Allow this person\'s devices'),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).setPersonDeviceBan(id: id, active: active);
      final dossier = await ref.read(platformApiProvider).lookupPerson(id);
      if (!mounted) return;
      setState(() => _dossier = dossier);
      ApiErrors.showMessage(
        context,
        active
            ? _t('people_ban_done', 'Devices blocked')
            : _t('people_unban_done', 'Devices allowed'),
      );
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _flag(String orderId) async {
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).flagOrderNotReceived(orderId);
      if (!mounted) return;
      ApiErrors.showMessage(context, _t('people_flagged', 'Marked as not received'));
      await _lookup();
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ApiErrors.showMessage(context, _t('copied', 'Copied'));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider).valueOrNull;
    String t(String key, String fallback) => s?.softMin(key, fallback) ?? fallback;
    final dossier = _dossier;
    final person = dossier == null
        ? null
        : Map<String, dynamic>.from(dossier['person'] as Map? ?? {});
    final kind = dossier?['kind']?.toString() ?? '';
    final audience = kind == 'buyer' ? 'buyer' : 'seller';
    final targetId = person?['publicId']?.toString() ?? person?['id']?.toString();

    return AdminPage(
      title: t('people_desk', 'People'),
      child: ListView(
        children: [
          LaniTextField(
            controller: _id,
            label: t('people_hint', 'Paste a buyer or seller id'),
            onSubmitted: (_) => _busy ? null : _lookup(),
          ),
          const SizedBox(height: 12),
          LaniPrimaryButton(
            onPress: _busy ? null : _lookup,
            label: t('people_lookup', 'Look up'),
          ),
          if (person != null) ...[
            const SizedBox(height: 16),
            _card(
              [
                _line(t('people_desk', 'People'), _labelKind(kind)),
                _copyLine(person['publicId'], () => _copy('${person['publicId'] ?? ''}')),
                _line(t('name', 'Name'), person['name']),
                if (person['username'] != null) _line(t('username', 'Username'), person['username']),
                _line(t('phone', 'Phone'), person['phone']),
                _line(t('email', 'Email'), person['email']),
                _line(t('people_verified', 'Phone verified'), _yesNo(person['phoneVerified'])),
                if (person['role'] != null)
                  _line(t('role', 'Role'), _roleLabel('${person['role']}', store: false)),
                if (person['status'] != null)
                  _line(t('status', 'Status'), _statusLabel('${person['status']}')),
                if (person['businessType'] != null)
                  _line(t('business_type', 'Business'), _bizLabel('${person['businessType']}')),
                if (person['verificationStatus'] != null)
                  _line(t('status', 'Status'), _statusLabel('${person['verificationStatus']}')),
                if (kind == 'buyer')
                  _line(
                    t('people_google', 'Google account'),
                    person['googleLinked'] == true
                        ? (person['email'] ?? person['googleSub'] ?? '—')
                        : t('people_google_none', 'No Google account linked'),
                  ),
                _line(t('people_mfa', 'Second code'), _yesNo(person['mfaEnabled'])),
                if (dossier?['membership'] is Map)
                  _line(
                    t('people_membership', 'Membership'),
                    '${monetizationPlanLabel(ref.watch(stringsProvider), '${(dossier!['membership'] as Map)['plan'] ?? ''}')} · ${(dossier['membership'] as Map)['endsAt'] ?? ''}',
                  ),
                _line(t('people_wallet', 'Wallet'), '${dossier?['walletIqd'] ?? 0} IQD'),
                if (person['avatarUrl'] != null) _line(t('avatar', 'Photo'), person['avatarUrl']),
                if (dossier?['stores'] is List)
                  for (final store in (dossier!['stores'] as List))
                    if (store is Map)
                      _line(
                        t('stores', 'Stores'),
                        '${store['name'] ?? ''} · ${_roleLabel('${store['storeRole'] ?? ''}', store: true)}',
                      ),
                if (person['suspendedReason'] != null)
                  _line(t('reason', 'Reason'), person['suspendedReason']),
              ],
            ),
            _block(t('people_kyc', 'Seller identity'), _kycLines(dossier?['kyc'])),
            _block(t('people_staff', 'Staff'), _staffLines(dossier?['staff'])),
            _block(t('people_address', 'Address'), _addressLines(dossier)),
            _block(t('people_current', 'Current device'), _deviceLines(dossier?['currentDevice'])),
            _block(t('people_devices', 'Devices'), _listLines(dossier?['devices'])),
            _block(t('people_hardware', 'Device ban'), _hardwareLines(dossier?['hardware'])),
            if (targetId != null) ...[
              const SizedBox(height: 8),
              LaniPrimaryButton(
                onPress: _busy ? null : _editPerson,
                label: t('people_edit', 'Edit this person'),
              ),
              const SizedBox(height: 8),
              LaniPrimaryButton(
                onPress: _busy ? null : () => _setDeviceBan(true),
                label: t('people_ban_device', 'Ban this person\'s devices'),
              ),
              const SizedBox(height: 8),
              LaniPrimaryButton(
                onPress: _busy ? null : () => _setDeviceBan(false),
                label: t('people_unban_device', 'Allow this person\'s devices'),
              ),
            ],
            _block(t('people_orders', 'Purchases'), _orderLines(dossier)),
            _block(t('people_reviews', 'Reviews'), _reviewLines(dossier)),
            const SizedBox(height: 16),
            LaniTextField(controller: _title, label: t('people_title', 'Title')),
            const SizedBox(height: 8),
            LaniTextField(controller: _body, label: t('people_body', 'Message'), maxLines: 3),
            const SizedBox(height: 12),
            LaniPrimaryButton(
              onPress: _busy || targetId == null
                  ? null
                  : () => _send(audience: audience, kind: 'custom', id: targetId),
              label: t('people_send', 'Send notification'),
            ),
          ],
          const SizedBox(height: 16),
          LaniPrimaryButton(
            onPress: _busy ? null : () => _send(audience: 'all-buyers', kind: 'version'),
            label: t('people_version_buyers', 'New version to buyers'),
          ),
          const SizedBox(height: 8),
          LaniPrimaryButton(
            onPress: _busy ? null : () => _send(audience: 'all-sellers', kind: 'version'),
            label: t('people_version_sellers', 'New version to sellers'),
          ),
        ],
      ),
    );
  }

  String _labelKind(String kind) {
    if (kind == 'buyer') return _t('buyers', 'Buyer');
    if (kind == 'seller_staff') return _t('supporters', 'Seller');
    return _t('supporters', 'Store');
  }

  Widget _card(List<Widget> lines) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines,
      ),
    );
  }

  Widget _line(String label, Object? value) {
    final text = value == null || '$value'.trim().isEmpty ? '—' : '$value';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text('$label: $text'),
    );
  }

  Widget _copyLine(Object? value, VoidCallback onCopy) {
    final text = value == null || '$value'.trim().isEmpty ? '—' : '$value';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SelectableText(
            text,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 12),
          AdminPillButton(
            label: _copyLabel(),
            onPress: text == '—' ? null : onCopy,
          ),
        ],
      ),
    );
  }

  Widget _block(String title, List<Widget> lines) {
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: LaniPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            const SizedBox(height: 8),
            ...lines,
          ],
        ),
      ),
    );
  }

  String _yesNo(Object? value) {
    if (value == true) return _t('yes', 'Yes');
    if (value == false) return _t('no', 'No');
    return '—';
  }

  List<Widget> _hardwareLines(Object? raw) {
    if (raw is! List || raw.isEmpty) {
      return [
        _line(
          _t('people_hardware', 'Device ban'),
          _t('people_ban_empty', 'This account has not opened the app yet'),
        ),
      ];
    }
    return [
      for (final item in raw)
        if (item is Map)
          _line(
            _hardwareLabel(item['platform']?.toString(), item['kind']?.toString()),
            '${item['banned'] == true ? _t('people_ban_done', 'Devices blocked') : _t('people_unban_done', 'Devices allowed')}'
            '${item['lastSeenAt'] != null ? ' · ${item['lastSeenAt']}' : ''}',
          ),
    ];
  }

  String _hardwareLabel(String? platform, String? kind) {
    if (kind == 'account') return _t('people_account', 'Account');
    if (kind == 'install' && (platform == null || platform.isEmpty)) {
      return _t('people_install', 'App install');
    }
    final key = switch (platform) {
      'android' => 'platform_android',
      'ios' => 'platform_ios',
      'macos' => 'platform_macos',
      'windows' => 'platform_windows',
      'linux' => 'platform_linux',
      'web' => 'platform_web',
      _ => '',
    };
    final fallback = switch (platform) {
      'android' => 'Android',
      'ios' => 'iPhone',
      'macos' => 'Mac',
      'windows' => 'Windows',
      'linux' => 'Linux',
      'web' => 'Web',
      _ => '',
    };
    if (key.isEmpty) return _t('people_install', 'App install');
    return _t(key, fallback);
  }

  List<Widget> _deviceLines(Object? raw) {
    if (raw is! Map) return const [];
    final row = Map<String, dynamic>.from(raw);
    final deviceId = '${row['deviceId'] ?? ''}'.trim();
    return [
      _line(
        _t('people_devices', 'Devices'),
        _hardwareLabel(row['platform']?.toString(), null),
      ),
      if (row['model'] != null) _line(_t('people_model', 'Model'), row['model']),
      if (row['os'] != null) _line(_t('people_os', 'System'), row['os']),
      if (deviceId.isNotEmpty) _line(_t('people_device_id', 'Device id'), deviceId),
      if (row['ip'] != null) _line(_t('people_ip', 'IP'), row['ip']),
      if (row['label'] != null) _line(_t('name', 'Name'), row['label']),
      if (row['updatedAt'] != null)
        _line(_t('people_updated', 'Updated'), row['updatedAt']),
    ];
  }

  List<Widget> _kycLines(Object? raw) {
    if (raw is! Map) return const [];
    final row = Map<String, dynamic>.from(raw);
    return [
      _line(_t('people_legal_name', 'Full name'), row['legalFullName']),
      _line(_t('people_national_id', 'National id'), row['nationalIdNumber']),
      _line(_t('phone', 'Phone'), row['phoneE164']),
      _line(_t('people_address', 'Address'),
          '${row['governorate'] ?? ''} ${row['city'] ?? ''} ${row['district'] ?? ''} ${row['addressDetail'] ?? ''} ${row['storeAddress'] ?? ''}'),
      _line(
        _t('people_wallet', 'Wallet'),
        '${paymentMethodLabel(ref.watch(stringsProvider), '${row['walletRail'] ?? ''}')} ${row['walletNumber'] ?? ''}',
      ),
      if (row['storeLat'] != null)
        _line(_t('location', 'Location'), '${row['storeLat']}, ${row['storeLng']}'),
    ];
  }

  List<Widget> _staffLines(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          _line(
            '${item['publicId'] ?? ''} ${item['name'] ?? ''}',
            '${item['phoneNumber'] ?? item['phone'] ?? ''} · ${item['email'] ?? ''} · ${_roleLabel('${item['role'] ?? ''}', store: true)}',
          ),
    ];
  }

  List<Widget> _addressLines(Map<String, dynamic>? dossier) {
    final addresses = dossier?['addresses'];
    if (addresses is! List) return const [];
    return [
      for (final item in addresses)
        if (item is Map)
          _line(
            '${item['fullName'] ?? ''} ${item['phone'] ?? ''}',
            '${item['governorate'] ?? ''} ${item['district'] ?? ''} ${item['landmark'] ?? ''}'
            '${item['latitude'] != null ? ' · ${item['latitude']}, ${item['longitude']}' : ''}',
          ),
    ];
  }

  List<Widget> _listLines(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          _line(
            '${item['platform'] == null || '${item['platform']}'.isEmpty ? item['label'] ?? '' : _hardwareLabel('${item['platform']}', null)}',
            item['model'] ?? item['ip'] ?? item['updatedAt'] ?? item['lastSeenAt'],
          ),
    ];
  }

  List<Widget> _orderLines(Map<String, dynamic>? dossier) {
    final orders = dossier?['orders'];
    if (orders is! List) return const [];
    return [
      for (final item in orders)
        if (item is Map)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${orderStatusLabel(ref.watch(stringsProvider), '${item['status'] ?? ''}')} · ${paymentMethodLabel(ref.watch(stringsProvider), '${item['paymentMethod'] ?? ''}')} · ${item['totalIqd'] ?? ''} IQD · ${item['phone'] ?? ''}',
                ),
                Text(
                  '${item['governorate'] ?? ''} ${item['district'] ?? ''} ${item['landmark'] ?? ''}',
                ),
                if (item['notReceivedAt'] != null)
                  Text(_t('people_flagged', 'Marked as not received'))
                else
                  TextButton(
                    onPressed: _busy ? null : () => _flag('${item['id']}'),
                    child: Text(_t('people_not_received', 'Did not receive')),
                  ),
              ],
            ),
          ),
    ];
  }

  List<Widget> _reviewLines(Map<String, dynamic>? dossier) {
    final flags = dossier?['flags'];
    final reviews = dossier?['reviews'];
    final lines = <Widget>[];
    if (flags is List) {
      for (final item in flags) {
        if (item is Map) {
          lines.add(_line('${item['rating'] ?? ''}', item['comment']));
        }
      }
    }
    if (reviews is Map) {
      for (final key in reviews.keys) {
        final list = reviews[key];
        if (list is! List) continue;
        for (final item in list) {
          if (item is Map) lines.add(_line('$key ${item['rating'] ?? ''}', item['comment']));
        }
      }
    } else if (reviews is List) {
      for (final item in reviews) {
        if (item is Map) lines.add(_line('${item['rating'] ?? ''}', item['comment']));
      }
    }
    final sessions = dossier?['sessions'];
    if (sessions is List) {
      for (final item in sessions) {
        if (item is Map) {
          lines.add(
            _line(
              '${_t('people_ip', 'IP')} ${item['ip'] ?? '—'}',
              item['model'] ?? item['label'],
            ),
          );
        }
      }
    }
    return lines;
  }
}
