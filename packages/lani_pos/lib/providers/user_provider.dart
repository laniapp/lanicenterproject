import 'package:flutter/material.dart';
import 'package:lani_pos/models/user.dart';
import '../helpers/database_helper.dart';
import '../helpers/pos_password.dart';
import '../sync/sync_hooks.dart';

class UserProvider with ChangeNotifier {
  /// Local till seed used only to create the first admin on an empty database.
  static const seedAdminUsername = 'admin';
  static const seedAdminPassword = 'Lonaxan21';

  List<User> _users = [];

  /// Set by [AuthScreen] / splash when local till is locked after grace expiry.
  bool entitlementBlocked = false;

  User? _currentUser;

  User? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;

  /// Seed / widget-test login without touching SQLite (phone-shell harness).
  @visibleForTesting
  void debugSetCurrentUserForTest(User? user) => setSessionUser(user);

  /// Establish an in-memory session (e.g. after supplier owner bind).
  void setSessionUser(User? user) {
    _currentUser = user;
    if (user != null && !_users.any((u) => u.id == user.id)) {
      _users = [..._users, user];
    }
    notifyListeners();
  }
  // Only show users that are not hidden (except for admin in logic)
  List<User> get allUsers => _users.where((u) => !u.isHidden).toList();
  UserRole? get userRole => _currentUser?.role;

  /// Returns the user with the given ID, or null if not found
  User? getUserById(String userId) {
    try {
      return _users.firstWhere((u) => u.id == userId);
    } catch (e) {
      return null;
    }
  }

  /// Returns the user with the given username, or null if not found.
  /// This searches the full internal user list (including hidden users)
  /// so callers that need to resolve usernames like 'admin' will succeed.
  User? getUserByUsername(String username) {
    try {
      return _users.firstWhere((u) => u.username == username);
    } catch (e) {
      return null;
    }
  }

  // Load users from DB
  Future<void> loadUsers() async {
    _users = await DatabaseHelper().getAllUsers();
    // If DB is empty, seed with only the admin user
    if (_users.isEmpty) {
      final admin = User(
        id: 'u1',
        username: seedAdminUsername,
        password: hashPosPassword(seedAdminPassword),
        role: UserRole.admin,
        name: 'شەنکار مەردان',
        phoneNumber: '07723853101',
        idNumber: 'B28107322',
        isHidden: true,
        lastLogin: DateTime.now().toIso8601String(),
        activityLog: 'Admin seeded at ${DateTime.now().toIso8601String()}',
      );
      await DatabaseHelper().insertUser(admin);
      _users = await DatabaseHelper().getAllUsers();
    }
    notifyListeners();
  }

  bool get isAdmin => _currentUser?.role == UserRole.admin;
  bool get canManageItems => _currentUser?.role == UserRole.admin || _currentUser?.role == UserRole.itemSupervisor;
  bool get isCashier => _currentUser?.role == UserRole.cashier;
  bool get isAccountant => _currentUser?.role == UserRole.accountant;
  bool get isAccountantChecker => _currentUser?.role == UserRole.accountantChecker;
  bool get isStockCounter => _currentUser?.role == UserRole.stockCounter;
  /// Can open inventory counting UI (phone counters + item managers).
  bool get canCountStock =>
      isAdmin || canManageItems || isStockCounter;
  /// Can approve/post stock counts (not phone counters).
  bool get canApproveStockCount => isAdmin || canManageItems;
  bool get canSeeAccountantPanel => isAdmin || isAccountant || isAccountantChecker;
  bool get canSeeInventoryHub => canCountStock || canSeeAccountantPanel;

  /// Local till login (POS-local users). Supports legacy plain + bcrypt hashes.
  Future<bool> login(String username, String password) async {
    if (entitlementBlocked) return false;
    await loadUsers();
    try {
      final match = _users.firstWhere((u) => u.username == username);
      if (!verifyPosPassword(password, match.password)) return false;
      var updated = match;
      // Upgrade legacy plain passwords to bcrypt on successful login.
      if (!isBcryptHash(match.password)) {
        updated = match.copyWith(password: hashPosPassword(password));
      }
      final now = DateTime.now().toIso8601String();
      final logEntry = 'Login at $now';
      updated = updated.copyWith(
        lastLogin: now,
        activityLog: (updated.activityLog ?? '') +
            ((updated.activityLog?.isNotEmpty ?? false) ? '\n' : '') +
            logEntry,
      );
      await DatabaseHelper().updateUser(updated);
      _currentUser = updated;
      await loadUsers();
      notifyListeners();
      return true;
    } catch (e) {
      return false;
    }
  }

  void logout() {
    if (_currentUser != null) {
      final now = DateTime.now().toIso8601String();
      final logEntry = 'Logout at $now';
      final updatedUser = _currentUser!.copyWith(
        activityLog: (_currentUser!.activityLog ?? '') + ((_currentUser!.activityLog?.isNotEmpty ?? false) ? '\n' : '') + logEntry,
      );
      DatabaseHelper().updateUser(updatedUser);
    }
    _currentUser = null;
    notifyListeners();
  }
  
  Future<bool> addUser({
    required String username,
    required String password,
    required UserRole role,
    required String name,
    required String phoneNumber,
    required String idNumber,
    bool isHidden = false,
  }) async {
    await loadUsers();
    if (_users.any((user) => user.username == username)) {
      return false; 
    }
    final now = DateTime.now().toIso8601String();
    final newUser = User(
      id: DateTime.now().toString(),
      username: username,
      password: hashPosPassword(password),
      role: role,
      name: name,
      phoneNumber: phoneNumber,
      idNumber: idNumber,
      isHidden: role == UserRole.admin ? isHidden : false,
      activityLog: 'User created at $now',
    );
    await DatabaseHelper().insertUser(newUser);
    await SyncHooks.upsert('users', newUser.id, {
      'id': newUser.id,
      'username': newUser.username,
      'password': newUser.password,
      'role': newUser.role.toString().split('.').last,
      'name': newUser.name,
      'phoneNumber': newUser.phoneNumber,
      'idNumber': newUser.idNumber,
      'isHidden': newUser.isHidden,
      'lastLogin': newUser.lastLogin,
      'activityLog': newUser.activityLog,
    });
    await loadUsers();
    return true;
  }

  Future<bool> deleteUser(String userId) async {
    if (_currentUser?.id == userId) return false;

    // Use DB-level checks to avoid context/lifecycle issues from dialog callbacks.
    final hasActivity = await DatabaseHelper().hasUserActivity(userId);
    if (hasActivity) {
      // User has activity, cannot delete
      return false;
    }

    await DatabaseHelper().deleteUser(userId);
    await SyncHooks.delete('users', userId);
    // Record delete event for audit (log in admin's activityLog)
    final adminUser = _users.firstWhere((u) => u.role == UserRole.admin, orElse: () => _currentUser!);
    final now = DateTime.now().toIso8601String();
    final logEntry = 'User $userId deleted at $now';
    final updatedAdmin = adminUser.copyWith(
      activityLog: (adminUser.activityLog ?? '') + ((adminUser.activityLog?.isNotEmpty ?? false) ? '\n' : '') + logEntry,
    );
    await DatabaseHelper().updateUser(updatedAdmin);
    await loadUsers();
    return true;
  }

  Future<void> updateUser(User user) async {
    // Record update event
    final now = DateTime.now().toIso8601String();
    final logEntry = 'User updated at $now';
    final storedPassword = isBcryptHash(user.password)
        ? user.password
        : hashPosPassword(user.password);
    final updatedUser = user.copyWith(
      password: storedPassword,
      activityLog: (user.activityLog ?? '') + ((user.activityLog?.isNotEmpty ?? false) ? '\n' : '') + logEntry,
    );
    await DatabaseHelper().updateUser(updatedUser);
    await SyncHooks.upsert('users', updatedUser.id, {
      'id': updatedUser.id,
      'username': updatedUser.username,
      'password': updatedUser.password,
      'role': updatedUser.role.toString().split('.').last,
      'name': updatedUser.name,
      'phoneNumber': updatedUser.phoneNumber,
      'idNumber': updatedUser.idNumber,
      'isHidden': updatedUser.isHidden,
      'lastLogin': updatedUser.lastLogin,
      'activityLog': updatedUser.activityLog,
    });
    await loadUsers();
  }
}