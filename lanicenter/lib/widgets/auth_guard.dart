// File: lib/widgets/auth_guard.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/auth_bottom_sheet.dart';

Future<bool> requireAuth(
  BuildContext context,
  WidgetRef ref, {
  required String reason,
}) async {
  if (ref.read(authProvider).isAuthenticated) return true;
  return showAuthBottomSheet(context, reason: reason);
}
