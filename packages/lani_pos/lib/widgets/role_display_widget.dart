import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../providers/user_provider.dart';
import '../models/user.dart';

/// A beautiful, design-compatible widget to display the logged-in user's role on all screens.
class RoleDisplayWidget extends StatelessWidget {
  final bool useCard;
  final EdgeInsetsGeometry? padding;
  const RoleDisplayWidget({super.key, this.useCard = false, this.padding});

  String _getRoleFullName(BuildContext context, User? user) {
    if (user == null) return AppLocalizations.of(context)?.unknown ?? AppLocalizations.of(context)?.translate('unknown') ?? 'نەناسراو';
    return user.name;
  }

  IconData _getRoleIcon(UserRole? role) {
    switch (role) {
      case UserRole.admin:
        return Icons.verified_user_rounded;
      case UserRole.itemSupervisor:
        return Icons.supervisor_account_rounded;
      case UserRole.cashier:
        return Icons.point_of_sale_rounded;
      case UserRole.accountant:
        return Icons.account_balance_wallet_rounded;
      case UserRole.accountantChecker:
        return Icons.fact_check_rounded;
      case UserRole.stockCounter:
        return Icons.fact_check_outlined;
      default:
        return Icons.person_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = Provider.of<UserProvider>(context);
    final user = userProvider.currentUser;
    final role = user?.role;
    final roleFullName = _getRoleFullName(context, user);
    final icon = _getRoleIcon(role);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = isDark ? theme.colorScheme.secondary : theme.primaryColor;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 8),
        Text(
          roleFullName,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );

    if (useCard) {
      return Card(
        color: isDark ? theme.cardColor.withOpacity(0.7) : theme.cardColor,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: content,
        ),
      );
    } else {
      return Padding(
        padding: padding ?? const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: content,
      );
    }
  }
}
