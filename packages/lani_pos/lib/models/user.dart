enum UserRole {
  admin,
  itemSupervisor,
  cashier,
  accountant,
  accountantChecker,
  /// Phone-only role: stocktaking / product counting only.
  stockCounter,
}

class User {
  User copyWith({
    String? id,
    String? username,
    String? password,
    UserRole? role,
    String? name,
    String? phoneNumber,
    String? idNumber,
    bool? isHidden,
    String? lastLogin,
    String? activityLog,
  }) {
    return User(
      id: id ?? this.id,
      username: username ?? this.username,
      password: password ?? this.password,
      role: role ?? this.role,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      idNumber: idNumber ?? this.idNumber,
      isHidden: isHidden ?? this.isHidden,
      lastLogin: lastLogin ?? this.lastLogin,
      activityLog: activityLog ?? this.activityLog,
    );
  }
  final String id;
  final String username;
  final String password; // In a real app, this should be a hashed password
  final UserRole role;
  final String name;
  final String phoneNumber;
  final String idNumber;
  final bool isHidden;
  final String? lastLogin;
  final String? activityLog;

  User({
    required this.id,
    required this.username,
    required this.password,
    required this.role,
    required this.name,
    required this.phoneNumber,
    required this.idNumber,
    this.isHidden = false,
    this.lastLogin,
    this.activityLog,
  });
}