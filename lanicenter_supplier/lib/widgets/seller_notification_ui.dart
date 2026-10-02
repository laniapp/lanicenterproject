import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/ops_extra.dart';

(IconData, LaniTone, String) sellerNotificationTone(SellerNotificationItem n) {
  final t = n.type.toLowerCase();
  if (t.contains('error') || t.contains('fail')) {
    return (FLucideIcons.circleAlert, LaniTone.danger, 'error');
  }
  if (t.contains('warning') || t.contains('stock')) {
    return (FLucideIcons.triangleAlert, LaniTone.warning, 'warning');
  }
  if (t.contains('chat') || t.contains('order') || t.contains('info')) {
    return (FLucideIcons.zap, LaniTone.primary, 'info');
  }
  return (FLucideIcons.circleCheck, LaniTone.success, 'success');
}

String sellerNotificationMessage(AppStrings strings, SellerNotificationItem n) {
  final key = '${n.payload['key'] ?? ''}'.trim();
  if (key.isNotEmpty) {
    final translated = strings.tr(key);
    if (translated != key) return translated;
  }
  final body = n.body.trim();
  if (body.isNotEmpty) return body;
  return n.title.trim();
}

String sellerNotificationWhen(DateTime? dt) {
  if (dt == null) return '';
  final local = dt.toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '${months[local.month - 1]} ${local.day}, $hh:$mm';
}

Widget sellerNotificationCell({
  required SellerNotificationItem item,
  required AppStrings strings,
  required bool showDivider,
  required VoidCallback onTap,
}) {
  final (icon, tone, _) = sellerNotificationTone(item);
  final msg = sellerNotificationMessage(strings, item);
  final when = sellerNotificationWhen(item.createdAt);
  final title = item.title.trim().isNotEmpty ? item.title.trim() : msg;
  final subtitle = [
    if (item.title.trim().isNotEmpty && item.title.trim() != msg) msg,
    if (when.isNotEmpty) when,
  ].join(' · ');

  return LaniTgCell(
    title: title,
    subtitle: subtitle.isEmpty ? null : subtitle,
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: laniToneBg(tone),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: laniToneFg(tone), size: 20),
    ),
    trailing: item.isUnread
        ? Icon(FLucideIcons.circle, size: 10, color: LaniColors.danger)
        : null,
    showDivider: showDivider,
    onTap: onTap,
  );
}
