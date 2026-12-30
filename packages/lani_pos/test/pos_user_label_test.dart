import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/pos_user_label.dart';
import 'package:lani_pos/models/user.dart';
import 'package:lani_pos/providers/user_provider.dart';
import 'package:flutter/material.dart';

void main() {
  test('staff labels use the name or role, never the internal id', () {
    final users = UserProvider();
    users.debugSetCurrentUserForTest(
      User(
        id: 'u1',
        username: 'admin',
        password: '',
        role: UserRole.admin,
        name: 'شەنکار مەردان',
        phoneNumber: '',
        idNumber: '',
        isHidden: true,
      ),
    );
    final loc = AppLocalizations(const Locale('en'));
    expect(posUserLabel(users, 'u1', loc: loc), 'شەنکار مەردان');
    expect(posUserLabel(users, 'missing', loc: loc), 'Unknown');
    expect(posUserLabel(users, 'missing', loc: loc).contains('u1'), isFalse);
  });

  test('a staff row with no name falls back to the role', () {
    final users = UserProvider();
    users.debugSetCurrentUserForTest(
      User(
        id: 'u9',
        username: 'u9',
        password: '',
        role: UserRole.cashier,
        name: '',
        phoneNumber: '',
        idNumber: '',
      ),
    );
    final loc = AppLocalizations(const Locale('en'));
    expect(posUserLabel(users, 'u9', loc: loc), 'Cashier');
  });
}
