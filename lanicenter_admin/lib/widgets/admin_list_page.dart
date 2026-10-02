import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';

/// Shared list chrome: AdminPage + empty / loading / list body.
class AdminListPage extends StatelessWidget {
  const AdminListPage({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.onRefresh,
    this.empty = false,
    this.emptyMessage = 'Nothing here yet',
    this.emptyIcon = FLucideIcons.inbox,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final Future<void> Function()? onRefresh;
  final bool empty;
  final String emptyMessage;
  final IconData emptyIcon;

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: title,
      actions: actions,
      onRefresh: onRefresh,
      child: empty
          ? LaniEmptyBody(message: emptyMessage, icon: emptyIcon)
          : child,
    );
  }
}
