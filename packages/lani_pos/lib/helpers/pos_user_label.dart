import '../models/user.dart';
import '../providers/user_provider.dart';
import 'app_localizations.dart';

String posRoleLabel(UserRole role, AppLocalizations? loc) {
  switch (role) {
    case UserRole.admin:
      return loc?.admin ?? 'Admin';
    case UserRole.itemSupervisor:
      return loc?.itemSupervisor ?? 'Item Supervisor';
    case UserRole.cashier:
      return loc?.cashier ?? 'Cashier';
    case UserRole.accountant:
      return loc?.accountant ?? 'Accountant';
    case UserRole.accountantChecker:
      return loc?.accountantChecker ?? 'Accountant Checker';
    case UserRole.stockCounter:
      return loc?.translate('stock_counter') ?? 'Stock Counter';
  }
}

/// Show the staff name or role. Never show an internal id such as u1.
String posUserLabel(
  UserProvider users,
  String rawId, {
  AppLocalizations? loc,
}) {
  final id = rawId.trim();
  if (id.isEmpty) return '—';
  final user = users.getUserById(id) ?? users.getUserByUsername(id);
  if (user == null) return loc?.unknown ?? 'Unknown';
  final name = user.name.trim();
  if (name.isNotEmpty && name != user.id) return name;
  final username = user.username.trim();
  if (username.isNotEmpty && username != user.id) return username;
  return posRoleLabel(user.role, loc);
}
