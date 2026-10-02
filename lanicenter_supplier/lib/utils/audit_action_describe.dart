import 'dart:convert';

import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Plain-language activity text — mirrors website `describeAuditAction` in admin.js.
class AuditActionDescribe {
  AuditActionDescribe(this.s);

  final AppStrings s;

  String tr(String key, [Map<String, String>? vars]) => s.tr(key, vars);

  String describe(Map<String, dynamic> row) {
    final action = '${row['action'] ?? ''}'.trim();
    final meta = _asMap(row['metadata']);
    final body = _auditBody(meta);
    final target = _targetLabel(meta);
    final device =
        '${meta['device'] ?? ''}'.trim().replaceAll(RegExp(r'\s*·\s*'), ' · ');
    final status = _asInt(meta['statusCode'] ?? row['statusCode']);
    final failed = status >= 400;
    final failSuffix = failed ? ' (${tr('audit_act_failed')})' : '';

    switch (action) {
      case 'login.success':
        if (device.isEmpty) return tr('audit_act_login') + failSuffix;
        return tr('audit_act_login_device', {'device': device}) + failSuffix;
      case 'staff.deleted':
        return tr('audit_act_staff_deleted', {
              'name': target.isNotEmpty ? target : '${body['email'] ?? '—'}',
            }) +
            failSuffix;
      case 'staff.temp_banned':
        var text = tr('audit_act_staff_temp_ban', {
          'name': target.isNotEmpty ? target : '—',
        });
        final reason = '${body['reason'] ?? meta['reason'] ?? ''}'.trim();
        if (reason.isNotEmpty) text += ' — $reason';
        return text + failSuffix;
      case 'staff.perm_banned':
        var text = tr('audit_act_staff_perm_ban', {
          'name': target.isNotEmpty ? target : '—',
        });
        final reason = '${body['reason'] ?? meta['reason'] ?? ''}'.trim();
        if (reason.isNotEmpty) text += ' — $reason';
        return text + failSuffix;
      case 'staff.reinstated':
        return tr('audit_act_staff_reinstate', {
              'name': target.isNotEmpty ? target : '—',
            }) +
            failSuffix;
    }

    final m = RegExp(r'^(GET|POST|PUT|PATCH|DELETE)\s+(\S+)', caseSensitive: false)
        .firstMatch(action);
    if (m == null) {
      return (action.isEmpty ? tr('audit_act_unknown') : action) + failSuffix;
    }
    final method = m.group(1)!.toUpperCase();
    var path = m.group(2)!.replaceAll(RegExp(r'/+$'), '').split('?').first;
    final params = _asMap(meta['params']);
    final pathId = _pathId(path);
    final idFromParams = '${params['id'] ?? ''}'.trim();
    final idLabel = _shortId(pathId.isNotEmpty ? pathId : idFromParams);

    if (RegExp(r'^/api/settings$', caseSensitive: false).hasMatch(path) &&
        method == 'POST') {
      return _describeSettingsChange(body) + failSuffix;
    }
    if (RegExp(r'^/api/auth/notif-prefs$', caseSensitive: false)
            .hasMatch(path) &&
        method == 'POST') {
      return _describeNotifPrefs(body) + failSuffix;
    }
    if (RegExp(r'^/api/auth/push-token$', caseSensitive: false)
        .hasMatch(path)) {
      return tr('audit_act_push_token_generic') + failSuffix;
    }
    if (RegExp(r'^/api/products$', caseSensitive: false).hasMatch(path) &&
        method == 'POST') {
      final name =
          '${body['name'] ?? body['nameEn'] ?? body['nameCkb'] ?? body['title'] ?? ''}'
              .trim();
      return (name.isNotEmpty
              ? tr('audit_act_product_create_named', {'name': name})
              : tr('audit_act_product_create')) +
          failSuffix;
    }
    if (RegExp(r'^/api/products/[^/]+$', caseSensitive: false).hasMatch(path) &&
        method == 'PUT') {
      final name =
          '${body['name'] ?? body['nameEn'] ?? body['nameCkb'] ?? body['title'] ?? target}'
              .trim();
      if (name.isNotEmpty) {
        return tr('audit_act_product_update_named', {'name': name}) + failSuffix;
      }
      if (idLabel.isNotEmpty) {
        return tr('audit_act_product_update_id', {'id': idLabel}) + failSuffix;
      }
      return tr('audit_act_product_update') + failSuffix;
    }
    if (RegExp(r'^/api/products/[^/]+$', caseSensitive: false).hasMatch(path) &&
        method == 'DELETE') {
      return (idLabel.isNotEmpty
              ? tr('audit_act_product_delete_id', {'id': idLabel})
              : tr('audit_act_product_delete')) +
          failSuffix;
    }
    if (RegExp(r'^/api/products/[^/]+/visibility$', caseSensitive: false)
            .hasMatch(path) &&
        method == 'PATCH') {
      final vis = body['visible'] ?? body['isVisible'] ?? body['hidden'];
      if (vis == true || vis == 'true') {
        return (idLabel.isNotEmpty
                ? tr('audit_act_product_show_id', {'id': idLabel})
                : tr('audit_act_product_show')) +
            failSuffix;
      }
      if (vis == false || vis == 'false') {
        return (idLabel.isNotEmpty
                ? tr('audit_act_product_hide_id', {'id': idLabel})
                : tr('audit_act_product_hide')) +
            failSuffix;
      }
      return tr('audit_act_product_visibility') + failSuffix;
    }
    if (RegExp(r'^/api/categories$', caseSensitive: false).hasMatch(path) &&
        method == 'POST') {
      final name =
          '${body['name'] ?? body['nameEn'] ?? body['nameCkb'] ?? ''}'.trim();
      return (name.isNotEmpty
              ? tr('audit_act_category_create_named', {'name': name})
              : tr('audit_act_category_create')) +
          failSuffix;
    }
    if (RegExp(r'^/api/categories/[^/]+$', caseSensitive: false)
            .hasMatch(path) &&
        (method == 'PUT' || method == 'DELETE')) {
      final name =
          '${body['name'] ?? body['nameEn'] ?? body['nameCkb'] ?? ''}'.trim();
      if (method == 'DELETE') {
        final label = name.isNotEmpty
            ? name
            : (idLabel.isNotEmpty ? '#$idLabel' : '');
        return (label.isNotEmpty
                ? tr('audit_act_category_delete_named', {'name': label})
                : tr('audit_act_category_delete')) +
            failSuffix;
      }
      return (name.isNotEmpty
              ? tr('audit_act_category_update_named', {'name': name})
              : tr('audit_act_category_update')) +
          failSuffix;
    }
    if (RegExp(r'^/api/orders$', caseSensitive: false).hasMatch(path) &&
        method == 'POST') {
      final customer = '${body['customerName'] ?? body['name'] ?? ''}'.trim();
      final phone = '${body['phone'] ?? ''}'.trim();
      final who = [customer, phone].where((e) => e.isNotEmpty).join(' · ');
      return (who.isNotEmpty
              ? tr('audit_act_order_create_named', {'who': who})
              : tr('audit_act_order_create')) +
          failSuffix;
    }
    if (RegExp(r'^/api/orders/[^/]+$', caseSensitive: false).hasMatch(path) &&
        method == 'PATCH') {
      final st = '${body['status'] ?? ''}'.trim().toUpperCase();
      final note = '${body['note'] ?? ''}'.trim();
      final tracking = '${body['trackingCode'] ?? ''}'.trim();
      var text = st.isNotEmpty
          ? tr('audit_act_order_status', {
              'id': idLabel.isNotEmpty ? idLabel : '—',
              'status': tr('status_${st.toLowerCase()}') ==
                      'status_${st.toLowerCase()}'
                  ? st
                  : tr('status_${st.toLowerCase()}'),
            })
          : tr('audit_act_order_update_id', {
              'id': idLabel.isNotEmpty ? idLabel : '—',
            });
      if (tracking.isNotEmpty) {
        text += ' · ${tr('audit_field_tracking')}: $tracking';
      }
      if (note.isNotEmpty) text += ' · $note';
      return text + failSuffix;
    }
    if (RegExp(r'^/api/orders/[^/]+$', caseSensitive: false).hasMatch(path) &&
        method == 'DELETE') {
      return tr('audit_act_order_delete_id', {
            'id': idLabel.isNotEmpty ? idLabel : '—',
          }) +
          failSuffix;
    }
    if (RegExp(r'^/api/orders/[^/]+/messages$', caseSensitive: false)
            .hasMatch(path) &&
        method == 'POST') {
      final msg =
          '${body['message'] ?? body['text'] ?? body['body'] ?? ''}'.trim();
      var text = tr('audit_act_order_message_id', {
        'id': idLabel.isNotEmpty ? idLabel : '—',
      });
      if (msg.isNotEmpty) {
        final clipped = msg.length > 80 ? '${msg.substring(0, 77)}…' : msg;
        text += ': “$clipped”';
      }
      return text + failSuffix;
    }
    if (RegExp(r'^/api/admins$', caseSensitive: false).hasMatch(path) &&
        method == 'POST') {
      final who = '${body['name'] ?? body['email'] ?? ''}'.trim();
      return (who.isNotEmpty
              ? tr('audit_act_staff_create_named', {'name': who})
              : tr('audit_act_staff_create')) +
          failSuffix;
    }
    if (RegExp(r'^/api/admins/[^/]+/status$', caseSensitive: false)
            .hasMatch(path) &&
        method == 'POST') {
      final act = '${body['action'] ?? body['status'] ?? ''}'.trim();
      final who = target.isNotEmpty ? target : idLabel;
      return tr('audit_act_staff_status_exact', {
            'name': who.isNotEmpty ? who : '—',
            'status': act.isNotEmpty ? act : '—',
          }) +
          failSuffix;
    }
    if (RegExp(r'^/api/admins/[^/]+$', caseSensitive: false).hasMatch(path) &&
        method == 'PUT') {
      final who =
          '${body['name'] ?? body['email'] ?? (target.isNotEmpty ? target : idLabel)}'
              .trim();
      return tr('audit_act_staff_update_named', {
            'name': who.isNotEmpty ? who : '—',
          }) +
          failSuffix;
    }
    if (RegExp(r'^/api/admins/[^/]+$', caseSensitive: false).hasMatch(path) &&
        method == 'DELETE') {
      return tr('audit_act_staff_delete_named', {
            'name': target.isNotEmpty
                ? target
                : (idLabel.isNotEmpty ? idLabel : '—'),
          }) +
          failSuffix;
    }
    if (RegExp(r'^/api/auth/update-account$', caseSensitive: false)
            .hasMatch(path) &&
        method == 'POST') {
      if (body['name'] != null) {
        return tr('audit_sent_account_name', {
              'value': '${body['name']}',
            }) +
            failSuffix;
      }
      if (body['phone'] != null) {
        return tr('audit_sent_account_phone', {
              'value': '${body['phone']}',
            }) +
            failSuffix;
      }
      if (body['email'] != null) {
        return tr('audit_sent_account_email', {
              'value': '${body['email']}',
            }) +
            failSuffix;
      }
      return tr('audit_act_account') + failSuffix;
    }

    const rules = <(String, String?, String)>[
      (r'^/api/products/import$', 'POST', 'audit_act_products_import'),
      (r'^/api/products/localize-missing$', 'POST', 'audit_act_products_localize'),
      (r'^/api/products/search-reindex$', 'POST', 'audit_act_products_reindex'),
      (r'^/api/roles/[^/]+$', 'PUT', 'audit_act_role_update'),
      (r'^/api/roles/[^/]+$', 'DELETE', 'audit_act_role_delete'),
      (r'^/api/roles$', 'POST', 'audit_act_role_create'),
      (r'^/api/auth/totp/setup$', 'POST', 'audit_act_totp_setup'),
      (r'^/api/auth/totp/confirm$', 'POST', 'audit_act_totp_confirm'),
      (r'^/api/auth/totp/disable$', 'POST', 'audit_act_totp_disable'),
      (r'^/api/auth/confirm-enable-2fa$', 'POST', 'audit_act_2fa_enable'),
      (r'^/api/auth/disable-2fa$', 'POST', 'audit_act_2fa_disable'),
      (r'^/api/auth/passkey/register/verify$', 'POST', 'audit_act_passkey_add'),
      (r'^/api/auth/passkey/register/options$', 'POST', 'audit_act_passkey_start'),
      (r'^/api/auth/passkeys/[^/]+$', 'DELETE', 'audit_act_passkey_remove'),
      (r'^/api/auth/keys$', 'POST', 'audit_act_api_key_create'),
      (r'^/api/auth/keys/[^/]+$', 'DELETE', 'audit_act_api_key_revoke'),
      (r'^/api/auth/revoke-other-sessions$', 'POST', 'audit_act_sessions'),
      (r'^/api/auth/logout$', 'POST', 'audit_act_logout'),
      (r'^/api/notifications/clear$', 'POST', 'audit_act_notif_clear'),
      (r'^/api/notifications/read-all$', 'POST', 'audit_act_notif_read_all'),
      (r'^/api/coupons', null, 'audit_act_coupon'),
      (r'^/api/branches', null, 'audit_act_branch'),
      (r'^/api/wallet', null, 'audit_act_wallet'),
      (r'^/api/admin/ai/translate-copy$', 'POST', 'audit_act_ai_translate'),
    ];

    for (final rule in rules) {
      final meth = rule.$2;
      if (meth != null && meth != method) continue;
      if (!RegExp(rule.$1, caseSensitive: false).hasMatch(path)) continue;
      var text = tr(rule.$3);
      if (target.isNotEmpty && !text.contains(target)) {
        text = '$text: $target';
      }
      return text + failSuffix;
    }

    final soft = switch (method) {
      'POST' => tr('audit_verb_create'),
      'PUT' || 'PATCH' => tr('audit_verb_update'),
      'DELETE' => tr('audit_verb_delete'),
      _ => tr('audit_verb_did'),
    };
    if (target.isNotEmpty) return '$soft: $target$failSuffix';
    return '$soft$failSuffix';
  }

  String formatWhen(dynamic ts) {
    if (ts == null) return '—';
    final raw = '$ts'.trim();
    if (raw.isEmpty) return '—';
    final d = DateTime.tryParse(raw)?.toLocal();
    if (d == null) {
      return raw.length >= 19 ? raw.substring(0, 19).replaceFirst('T', ' ') : raw;
    }
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${months[d.month - 1]} ${d.day}, ${d.year}, $hh:$mm';
  }

  // --- helpers ---

  Map<String, dynamic> _asMap(dynamic v) {
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return Map<String, dynamic>.from(v);
    return {};
  }

  Map<String, dynamic> _auditBody(Map<String, dynamic> meta) {
    final b = meta['body'];
    if (b is Map && b is! List) return Map<String, dynamic>.from(b);
    return {};
  }

  int _asInt(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  String _pathId(String path) {
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    const skip = {
      'api', 'auth', 'admin', 'visibility', 'status', 'messages',
      'read', 'read-all', 'clear',
    };
    for (var i = parts.length - 1; i >= 0; i--) {
      final p = parts[i];
      if (skip.contains(p)) continue;
      if (RegExp(r'^[0-9a-f-]{8,}$', caseSensitive: false).hasMatch(p) ||
          RegExp(r'^\d+$').hasMatch(p)) {
        return p;
      }
    }
    return '';
  }

  String _shortId(String id) {
    final s = id.trim();
    if (s.isEmpty) return '';
    return s.length > 10 ? s.substring(0, 8) : s;
  }

  String _joinWords(List<String> items) {
    final list = items.map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
    if (list.isEmpty) return '';
    if (list.length == 1) return list[0];
    if (list.length == 2) return '${list[0]} ${tr('audit_and')} ${list[1]}';
    return '${list.sublist(0, list.length - 1).join(', ')} ${tr('audit_and')} ${list.last}';
  }

  String _langName(dynamic code) {
    final c = '$code'.trim().toLowerCase();
    if (c == 'ckb' || c == 'ku' || c == 'kurdish') return tr('audit_lang_ckb');
    if (c == 'en' || c == 'english') return tr('audit_lang_en');
    if (c == 'ar' || c == 'arabic') return tr('audit_lang_ar');
    return '$code';
  }

  String _themeName(dynamic code) {
    final c = '$code'.trim().toLowerCase();
    final key = 'theme_design_$c';
    final named = tr(key);
    if (named != key) return named;
    if (c.isEmpty) return '';
    return '${c[0].toUpperCase()}${c.substring(1)}';
  }

  String _notifLabel(String key) {
    const map = {
      'chat': 'audit_pref_chat',
      'chat_message': 'audit_pref_chat',
      'stock': 'audit_pref_stock',
      'low_stock': 'audit_pref_low_stock',
      'orders': 'audit_pref_orders',
      'new_order': 'pref_new_order',
      'order_status': 'pref_order_status',
      'order_cancelled': 'pref_order_cancelled',
      'payment_received': 'pref_payment_received',
      'review_received': 'pref_review_received',
      'staff_login': 'pref_staff_login',
    };
    final localeKey = map[key] ?? 'pref_$key';
    final label = tr(localeKey);
    if (label != localeKey) return label;
    return key.replaceAll('_', ' ');
  }

  static const _settingLabels = {
    'sysLang': 'audit_field_lang',
    'sysTheme': 'audit_field_theme',
    'sysTimezone': 'audit_field_timezone',
    'companyName': 'audit_field_company',
    'companyLogo': 'audit_field_logo',
    'sysStorePaused': 'audit_field_store_paused',
    'sysSupportPhone': 'audit_field_support_phone',
    'sysSupportWhatsapp': 'audit_field_support_wa',
    'sysExchangeCity': 'audit_field_exchange_city',
    'sysExchangeCurrency': 'audit_field_currency',
    'productIdPrefix': 'audit_field_product_prefix',
    'productIdNext': 'audit_field_product_next',
    'storeBranches': 'audit_field_branches',
    'sys2FA': 'audit_field_2fa',
  };

  static const _settingsNoise = {
    'productIdNext',
    'sysTimezone',
    'productIdPrefix',
  };

  String _settingLabel(String key) {
    final k = _settingLabels[key];
    if (k != null) return tr(k);
    return key
        .replaceFirst(RegExp(r'^sys'), '')
        .replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m[1]}')
        .trim();
  }

  String _humanSettingValue(String key, dynamic val) {
    if (val == null || val == '') return '';
    if (key == 'sysLang') return _langName(val);
    if (key == 'sysTheme') return _themeName(val);
    if (key == 'sysStorePaused' || key == 'sys2FA') {
      final on = val == true || val == 'true' || val == 1 || val == '1';
      final off = val == false || val == 'false' || val == 0 || val == '0';
      if (key == 'sysStorePaused') {
        if (on) return tr('audit_val_paused');
        if (off) return tr('audit_val_open');
        return '$val';
      }
      if (on) return tr('audit_val_on');
      if (off) return tr('audit_val_off');
      return '$val';
    }
    if (key == 'storeBranches') {
      if (val == '[]' ||
          val == '' ||
          (val is List && val.isEmpty)) {
        return tr('audit_val_none');
      }
      if (val is String) {
        try {
          final parsed = jsonDecode(val);
          if (parsed is List) {
            return tr('audit_val_branch_count', {'n': '${parsed.length}'});
          }
        } catch (_) {}
      }
      if (val is List) {
        return tr('audit_val_branch_count', {'n': '${val.length}'});
      }
    }
    if (val is bool) return val ? tr('audit_val_on') : tr('audit_val_off');
    if (val is String) {
      final str = val.trim();
      if (str == 'true') return tr('audit_val_on');
      if (str == 'false') return tr('audit_val_off');
      if (str.length > 48) return '${str.substring(0, 45)}…';
      return str;
    }
    if (val is num) return '$val';
    return '';
  }

  String _describeOneSetting(String key, dynamic val) {
    final value = _humanSettingValue(key, val);
    if (key == 'sysLang' && value.isNotEmpty) {
      return tr('audit_sent_lang', {'value': value});
    }
    if (key == 'sysTheme' && value.isNotEmpty) {
      return tr('audit_sent_theme', {'value': value});
    }
    if (key == 'companyName' && value.isNotEmpty) {
      return tr('audit_sent_company', {'value': value});
    }
    if (key == 'sysStorePaused') {
      final paused = val == true || val == 'true' || val == 1 || val == '1';
      return paused ? tr('audit_sent_store_pause') : tr('audit_sent_store_open');
    }
    if (key == 'sysSupportPhone' && value.isNotEmpty) {
      return tr('audit_sent_support_phone', {'value': value});
    }
    if (key == 'sysSupportWhatsapp' && value.isNotEmpty) {
      return tr('audit_sent_support_wa', {'value': value});
    }
    if (key == 'sysExchangeCity' && value.isNotEmpty) {
      return tr('audit_sent_city', {'value': value});
    }
    if (key == 'sysExchangeCurrency' && value.isNotEmpty) {
      return tr('audit_sent_currency', {'value': value});
    }
    if (key == 'storeBranches') {
      if (val == '[]' || val == '' || (val is List && val.isEmpty)) {
        return tr('audit_sent_branches_clear');
      }
      return value.isNotEmpty
          ? tr('audit_sent_branches', {'value': value})
          : tr('audit_sent_branches_generic');
    }
    if (key == 'sys2FA') {
      final on = val == true || val == 'true';
      return on ? tr('audit_sent_2fa_on') : tr('audit_sent_2fa_off');
    }
    if (key == 'sysTimezone' && value.isNotEmpty) {
      return tr('audit_sent_timezone', {'value': value});
    }
    if (key == 'productIdPrefix' && value.isNotEmpty) {
      return tr('audit_sent_prefix', {'value': value});
    }
    if (key == 'companyLogo') return tr('audit_sent_logo');
    final field = _settingLabel(key);
    if (value.isEmpty) return tr('audit_sent_field', {'field': field});
    return tr('audit_sent_field_value', {'field': field, 'value': value});
  }

  String _cap(String s) {
    if (s.isEmpty) return s;
    return '${s[0].toUpperCase()}${s.substring(1)}';
  }

  String _describeSettingsChange(Map<String, dynamic> body) {
    final entries = body.entries
        .where((e) =>
            !e.key.startsWith('_') && e.value != null && '${e.value}' != '')
        .toList();
    if (entries.isEmpty) return tr('audit_act_settings');

    if (entries.length == 1) {
      return _cap(_describeOneSetting(entries.first.key, entries.first.value));
    }

    const priority = [
      'sysTheme', 'sysLang', 'companyName', 'sysStorePaused',
      'sysSupportPhone', 'sysSupportWhatsapp', 'sysExchangeCity',
      'sysExchangeCurrency', 'storeBranches', 'sys2FA', 'companyLogo',
    ];
    var focus = entries.where((e) => priority.contains(e.key)).toList();
    if (entries.length > 5) {
      focus = focus.where((e) {
        if (_settingsNoise.contains(e.key)) return false;
        if (e.key == 'storeBranches' &&
            (e.value == '[]' || e.value == '')) {
          return false;
        }
        return true;
      }).toList();
    }
    if (focus.isEmpty) {
      focus = entries
          .where((e) => !_settingsNoise.contains(e.key))
          .take(3)
          .toList();
    }
    if (focus.isEmpty) return tr('audit_act_settings_saved');

    if (entries.length > 5) {
      final labels = focus.take(4).map((e) => _settingLabel(e.key)).toList();
      return tr('audit_sent_settings_many', {'list': _joinWords(labels)});
    }

    final clauses =
        focus.take(4).map((e) => _describeOneSetting(e.key, e.value)).toList();
    final sentence = _joinWords(clauses);
    return sentence.isNotEmpty ? _cap(sentence) : tr('audit_act_settings');
  }

  String _describeNotifPrefs(Map<String, dynamic> body) {
    final prefsRaw = body['prefs'];
    final prefs = prefsRaw is Map
        ? Map<String, dynamic>.from(prefsRaw)
        : body;
    if (prefs.isEmpty) return tr('audit_act_notif_prefs');

    final on = <String>[];
    final off = <String>[];
    for (final e in prefs.entries) {
      if (e.value is bool || e.value == 'true' || e.value == 'false') {
        final list = (e.value == true || e.value == 'true') ? on : off;
        list.add(_notifLabel(e.key));
      }
    }

    if (on.isNotEmpty && off.length <= 2 && on.length >= 4) {
      if (off.isEmpty) return tr('audit_sent_notif_all_on');
      return tr('audit_sent_notif_mostly_on', {'off': _joinWords(off)});
    }
    if (on.isNotEmpty && off.isEmpty) {
      return tr('audit_sent_notif_on', {'list': _joinWords(on.take(6).toList())});
    }
    if (off.isNotEmpty && on.isEmpty) {
      return tr('audit_sent_notif_off', {'list': _joinWords(off.take(6).toList())});
    }
    if (on.isNotEmpty || off.isNotEmpty) {
      final parts = <String>[];
      if (on.isNotEmpty) {
        parts.add(tr('audit_sent_notif_on_short', {
          'list': _joinWords(on.take(4).toList()),
        }));
      }
      if (off.isNotEmpty) {
        parts.add(tr('audit_sent_notif_off_short', {
          'list': _joinWords(off.take(4).toList()),
        }));
      }
      return '${tr('audit_act_notif_prefs')} (${parts.join('; ')})';
    }
    return tr('audit_act_notif_prefs');
  }

  String _targetLabel(Map<String, dynamic> meta) {
    final body = _auditBody(meta);
    final name =
        '${meta['name'] ?? meta['productName'] ?? meta['code'] ?? meta['email'] ?? meta['targetName'] ?? body['name'] ?? body['productName'] ?? body['customerName'] ?? body['code'] ?? body['email'] ?? body['title'] ?? ''}'
            .trim();
    final id =
        '${meta['targetId'] ?? meta['id'] ?? meta['orderId'] ?? body['id'] ?? body['orderId'] ?? ''}'
            .trim();
    if (name.isNotEmpty && id.isNotEmpty) return '$name (${_shortId(id)})';
    if (name.isNotEmpty) return name;
    if (id.isNotEmpty) return _shortId(id);
    return '';
  }
}
