import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

String _trOr(AsyncValue<AppStrings> strings, String key, String fallback) {
  final v = strings.tr(key);
  return v == key ? fallback : v;
}

/// Maps API rank codes (SUPER_ADMIN, …) to localized friendly labels.
String formatSystemRoleLabel(AsyncValue<AppStrings> strings, String? roleRaw) {
  final role = (roleRaw ?? '').trim().toUpperCase();
  switch (role) {
    case 'SUPER_ADMIN':
      return _trOr(strings, 'role_super_admin', 'Owner');
    case 'ADMIN':
      return _trOr(strings, 'role_admin', 'Admin');
    case 'WAREHOUSE_STAFF':
      return _trOr(strings, 'role_warehouse_staff', 'Warehouse');
    case 'LOGISTICS_DRIVER':
      return _trOr(strings, 'role_logistics_driver', 'Logistics');
    case 'SUPPORT_AGENT':
      return _trOr(strings, 'role_support_agent', 'Support');
    case '':
      return '—';
    default:
      return roleRaw!.trim();
  }
}

/// Prefer custom org-role name; otherwise friendly system rank.
String staffDisplayRole(
  AsyncValue<AppStrings> strings, {
  required String role,
  String? sellerRoleName,
}) {
  final named = sellerRoleName?.trim();
  if (named != null && named.isNotEmpty) return named;
  return formatSystemRoleLabel(strings, role);
}

/// Create/edit/delete/import imply view — return keys with `.read` filled in.
Set<String> withImpliedReadPermissions(Iterable<String> keys) {
  final next = <String>{
    for (final k in keys)
      if (k.trim().isNotEmpty) k.trim().toLowerCase(),
  };
  for (final key in [...next]) {
    final dot = key.indexOf('.');
    if (dot <= 0) continue;
    final module = key.substring(0, dot);
    final action = key.substring(dot + 1);
    if (action == 'read' || action.isEmpty) continue;
    next.add('$module.read');
  }
  return next;
}

bool moduleHasElevatedPermission(Set<String> selected, String module) {
  for (final action in const ['write', 'delete', 'import']) {
    if (selected.contains('$module.$action')) return true;
  }
  return false;
}
