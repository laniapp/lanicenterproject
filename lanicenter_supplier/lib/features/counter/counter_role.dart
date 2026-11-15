import 'package:lanicenter_supplier/models/staff_user.dart';

/// One person, one counter role. Phase 1 only opens the till for Owner and Counter.
enum CounterRole { owner, counter, shelf, driver, books }

CounterRole counterRoleOf(StaffUser? user) {
  if (user == null) return CounterRole.counter;
  if (user.canAdmin || user.fullAccess) return CounterRole.owner;
  final role = user.role.toLowerCase();
  if (role.contains('account')) return CounterRole.books;
  if (role.contains('driver')) return CounterRole.driver;
  if (role.contains('stock') || role.contains('shelf')) return CounterRole.shelf;
  return CounterRole.counter;
}

bool counterCanSell(CounterRole role) =>
    role == CounterRole.owner || role == CounterRole.counter;

bool counterCanClose(CounterRole role) => role == CounterRole.owner;
