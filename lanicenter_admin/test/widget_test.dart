import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';
import 'package:lanicenter_admin/screens/shell_screen.dart';
import 'package:flutter/material.dart';

void main() {
  group('PlatformOperator', () {
    test('parses permissions and owner role', () {
      final u = PlatformOperator.fromJson({
        'id': '1',
        'email': 'a@b.c',
        'name': 'Ada',
        'role': 'OWNER',
        'isActive': true,
        'permissions': ['money.write', 'orders.read'],
      });
      expect(u.isOwner, isTrue);
      expect(u.permissions, contains('money.write'));
    });
  });

  group('AdminNav RBAC', () {
    test('owner sees security destinations', () {
      final owner = PlatformOperator.fromJson({
        'id': '1',
        'email': 'o@x.com',
        'name': 'Owner',
        'role': 'OWNER',
        'isActive': true,
        'permissions': <String>[],
      });
      final security = AdminNavItem(
        id: 'security',
        path: '/security',
        icon: Icons.shield,
        labelKey: 'security',
        ownerOnly: true,
      );
      expect(security.visibleFor(owner), isTrue);

      final staff = PlatformOperator.fromJson({
        'id': '2',
        'email': 's@x.com',
        'name': 'Staff',
        'role': 'STAFF',
        'isActive': true,
        'permissions': ['orders.read'],
      });
      expect(security.visibleFor(staff), isFalse);

      final orders = AdminNavItem(
        id: 'orders',
        path: '/orders',
        icon: Icons.receipt,
        labelKey: 'orders',
        anyPermission: const ['orders.read', 'orders.write'],
      );
      // Staff has no ops navigation after the office door.
      expect(orders.visibleFor(staff), isFalse);
      expect(
        orders.visibleFor(
          PlatformOperator.fromJson({
            'id': '3',
            'email': 'n@x.com',
            'name': 'No',
            'role': 'STAFF',
            'isActive': true,
            'permissions': ['catalog.write'],
          }),
        ),
        isFalse,
      );
    });

    test('inactive owner has no ops navigation', () {
      final inactive = PlatformOperator.fromJson({
        'id': '9',
        'email': 'rand.bahadinpsn@gmail.com',
        'name': 'Rand',
        'role': 'OWNER',
        'isActive': false,
        'permissions': <String>[],
      });
      final dash = AdminNavItem(
        id: 'dashboard',
        path: '/',
        icon: Icons.home,
        labelKey: 'dashboard',
      );
      expect(dash.visibleFor(inactive), isFalse);
    });

    test('indexOfPath matches suppliers aliases', () {
      final items = [
        AdminNavItem(
          id: 'dashboard',
          path: '/',
          icon: Icons.home,
          labelKey: 'dashboard',
        ),
        AdminNavItem(
          id: 'suppliers',
          path: '/suppliers',
          icon: Icons.store,
          labelKey: 'supporters',
        ),
      ];
      expect(AdminNav.indexOfPath(items, '/suppliers/abc'), 1);
      expect(AdminNav.indexOfPath(items, '/sellers/abc'), 1);
      expect(AdminNav.indexOfPath(items, '/'), 0);
    });
  });
}
