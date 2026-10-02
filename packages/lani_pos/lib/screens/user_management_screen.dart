import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../providers/user_provider.dart';
import '../models/user.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class UserManagementScreen extends StatelessWidget {
  // --- FIX: Add a static routeName for safe navigation ---
  static const String routeName = 'users';

  final bool embedded;
  const UserManagementScreen({super.key, this.embedded = false});
  void _showAddEditUserDialog(BuildContext context, {User? user}) {
  final usernameController = TextEditingController(text: user?.username);
  final passwordController = TextEditingController();
  final nameController = TextEditingController(text: user?.name);
  final phoneController = TextEditingController(text: user?.phoneNumber);
  final idNumberController = TextEditingController(text: user?.idNumber);
  UserRole selectedRole = user?.role ?? UserRole.cashier;
  final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: Text(user == null ? (AppLocalizations.of(context)?.translate('add_user') ?? 'Addی بەکارهێنەر') : (AppLocalizations.of(context)?.translate('edit_user') ?? 'گۆڕینی بەکارهێنەر')),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameController,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('full_name') ?? 'Full Name'),
                      validator: (v) => v!.isEmpty ? (AppLocalizations.of(context)?.translate('name_required') ?? 'Name نابێت بەتاڵ بێت') : null,
                    ),
                    TextFormField(
                      controller: phoneController,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('phone_number') ?? 'Phone Number'),
                      validator: (v) => v!.isEmpty ? (AppLocalizations.of(context)?.translate('phone_required') ?? 'Phone نابێت بەتاڵ بێت') : null,
                    ),
                    TextFormField(
                      controller: idNumberController,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('id_number') ?? 'ID Number'),
                      validator: (v) => v!.isEmpty ? (AppLocalizations.of(context)?.translate('id_required') ?? 'ID نابێت بەتاڵ بێت') : null,
                    ),
                    TextFormField(
                      controller: usernameController,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('username') ?? 'Nameی بەکارهێنەر'),
                      enabled: user == null, // Can't change username
                      validator: (v) => v!.isEmpty ? (AppLocalizations.of(context)?.translate('username_required') ?? 'Name نابێت بەتاڵ بێت') : null,
                    ),
                    TextFormField(
                      controller: passwordController,
                      decoration: InputDecoration(labelText: user == null ? (AppLocalizations.of(context)?.translate('password') ?? 'وشەی نهێنی') : (AppLocalizations.of(context)?.translate('new_password_optional') ?? 'وشەی نهێنی نوێ (ئەگەر دەتەوێ بیگۆڕی)')),
                      obscureText: true,
                      validator: (v) => user == null && v!.isEmpty ? (AppLocalizations.of(context)?.translate('password_required') ?? 'وشەی نهێنی نابێت بەتاڵ بێت') : null,
                    ),
                    DropdownButtonFormField<UserRole>(
                      value: selectedRole,
                      items: UserRole.values.map((role) {
                        final loc = AppLocalizations.of(context);
                        String label;
                        switch (role) {
                          case UserRole.admin:
                            label = loc?.admin ?? 'Admin';
                            break;
                          case UserRole.itemSupervisor:
                            label = loc?.itemSupervisor ?? 'Item Supervisor';
                            break;
                          case UserRole.cashier:
                            label = loc?.cashier ?? 'Cashier';
                            break;
                          case UserRole.accountant:
                            label = loc?.accountant ?? 'Accountant';
                            break;
                          case UserRole.accountantChecker:
                            label = loc?.accountantChecker ?? 'Accountant Checker';
                            break;
                          case UserRole.stockCounter:
                            label = loc?.translate('stock_counter') ?? 'Stock Counter (Phone)';
                            break;
                        }
                        return DropdownMenuItem(value: role, child: Text(label));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            selectedRole = val;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(AppLocalizations.of(context)?.translate('cancel') ?? 'پاشگەزبوونەوە'),
              ),
              ElevatedButton(
                child: Text(AppLocalizations.of(context)?.translate('save') ?? 'پاشەکەوتکردن'),
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final userProvider = Provider.of<UserProvider>(context, listen: false);
                  if (user == null) {
                    await userProvider.addUser(
                      username: usernameController.text,
                      password: passwordController.text,
                      role: selectedRole,
                      name: nameController.text,
                      phoneNumber: phoneController.text,
                      idNumber: idNumberController.text,
                    );
                  } else {
                    // Update user logic would go here
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showUserProfileDialog(BuildContext context, User user) {
    final loc = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${user.name} (${user.username})'),
        content: SizedBox(
          width: AppResponsive.dialogWidth(context),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${loc?.translate('role') ?? 'Role'}: ${user.role.toString().split('.').last}'),
                Text('${loc?.phone ?? 'Phone'}: ${user.phoneNumber}'),
                Text('${loc?.translate('id_number') ?? 'ID Number'}: ${user.idNumber}'),
                Text('${loc?.translate('last_login') ?? 'Last Login'}: ${user.lastLogin ?? "-"}'),
                const SizedBox(height: 12),
                Text('${loc?.translate('activity_log') ?? 'Activity Log'}:', style: const TextStyle(fontWeight: FontWeight.bold)),
                if (user.activityLog != null && user.activityLog!.isNotEmpty)
                  ...user.activityLog!.split('\n').map((log) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.0),
                    child: Text(log, style: const TextStyle(fontSize: 13)),
                  ))
                else
                  Text(loc?.translate('no_activity_log_yet') ?? '(No activity log yet)'),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.lock_reset),
                  label: Text(loc?.translate('reset_password') ?? 'Reset Password'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _showPasswordResetDialog(context, user);
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(loc?.close ?? 'Close'),
          ),
        ],
      ),
    );
  }

  void _showPasswordResetDialog(BuildContext context, User user) {
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final loc = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          bool dialogMounted = true;
          return AlertDialog(
            title: Text('${loc?.translate('reset_password_for') ?? 'Reset Password for'} ${user.username}'),
            content: Form(
              key: formKey,
              child: TextFormField(
                controller: passwordController,
                decoration: InputDecoration(labelText: loc?.translate('new_password') ?? 'New Password'),
                obscureText: true,
                validator: (v) => v == null || v.isEmpty ? (loc?.translate('password_required') ?? 'Password required') : null,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  dialogMounted = false;
                  Navigator.of(ctx).pop();
                },
                child: Text(loc?.cancel ?? 'Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  // Capture provider outside of async operation using outer context
                  final userProvider = Provider.of<UserProvider>(context, listen: false);
                  // Capture the dialog's navigator so we can safely pop after await
                  final dialogNavigator = Navigator.of(ctx);
                  await userProvider.updateUser(user.copyWith(password: passwordController.text));
                  if (!dialogMounted) return;
                  dialogNavigator.pop();
                },
                child: Text(loc?.save ?? 'Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _exportUsersToCsv(BuildContext context) async {
    final loc = AppLocalizations.of(context);
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final users = userProvider.allUsers;
    final csvBuffer = StringBuffer();
    csvBuffer.writeln(loc?.translate('name_username_role_phone_id') ?? 'Name,Username,Role,Phone,ID Number');
    for (final user in users) {
      csvBuffer.writeln('"${user.name}","${user.username}","${user.role.toString().split('.').last}","${user.phoneNumber}","${user.idNumber}"');
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/users_export.csv');
    await file.writeAsString(csvBuffer.toString());
    await Share.shareXFiles([XFile(file.path)], text: loc?.translate('user_export') ?? 'User export');
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = Provider.of<UserProvider>(context);
    final exportButton = IconButton(
      icon: const Icon(Icons.download),
      tooltip: AppLocalizations.of(context)?.translate('export_users') ?? 'Export Users',
      onPressed: () => _exportUsersToCsv(context),
    );
    final body = Column(
      children: [
        if (embedded)
          Align(
            alignment: Alignment.centerRight,
            child: exportButton,
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 800;
              if (isWide) {
                // Grid for desktop/tablet
                return Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 88),
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 3.5,
                      crossAxisSpacing: 24,
                      mainAxisSpacing: 16,
                    ),
                    itemCount: userProvider.allUsers.length,
                    itemBuilder: (ctx, i) {
                      final user = userProvider.allUsers[i];
                      return LaniPanel(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: Icon(Icons.person, color: Theme.of(context).colorScheme.primary),
                          title: Text(user.username),
                          subtitle: Text(() {
                            final loc = AppLocalizations.of(context);
                            switch (user.role) {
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
                                return loc?.translate('stock_counter') ?? 'Stock Counter (Phone)';
                            }
                          }()),
                          onTap: () => _showUserProfileDialog(context, user),
                          trailing: IconButton(
                            icon: Icon(Icons.delete, color: Theme.of(context).colorScheme.error),
                            onPressed: userProvider.currentUser?.id == user.id ? null : () {
                              showDialog(
                                context: context,
                                builder: (dCtx) => AlertDialog(
                                  title: Text(AppLocalizations.of(dCtx)?.translate('are_you_sure') ?? 'دڵنیایت؟'),
                                  content: Text('${AppLocalizations.of(dCtx)?.translate('confirm_delete_user') ?? 'ئایا دڵنیایت لە Deleteی'} ${user.username}?'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.of(dCtx).pop(), child: Text(AppLocalizations.of(dCtx)?.translate('no') ?? 'نەخێر')),
                                    TextButton(
                                      child: Text(AppLocalizations.of(dCtx)?.translate('yes') ?? 'بەیە'),
                                      onPressed: () async {
                                        Navigator.of(dCtx).pop();
                                        final deleted = await userProvider.deleteUser(user.id);
                                        if (!deleted && dCtx.mounted) {
                                          showDialog(
                                            context: dCtx,
                                            builder: (ctx2) => AlertDialog(
                                              title: Text(AppLocalizations.of(ctx2)?.translate('cannot_delete_user') ?? 'ناتوانرێت بەکارهێنەر بسڕدرێت'),
                                              content: Text(AppLocalizations.of(ctx2)?.translate('user_has_activity') ?? 'ئەم بەکارهێنەرە چالاکی هەیە و ناتوانرێت بسڕدرێت'),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.of(ctx2).pop(),
                                                  child: Text(AppLocalizations.of(ctx2)?.translate('ok') ?? 'باشە'),
                                                ),
                                              ],
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
                );
              } else {
                // List for mobile
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: userProvider.allUsers.length,
                  itemBuilder: (ctx, i) {
                    final user = userProvider.allUsers[i];
                    return ListTile(
                      leading: const Icon(Icons.person),
                      title: Text(user.username),
                      subtitle: Text(() {
                        final loc = AppLocalizations.of(context);
                        switch (user.role) {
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
                            return loc?.translate('stock_counter') ?? 'Stock Counter (Phone)';
                        }
                      }()),
                      onTap: () => _showUserProfileDialog(context, user),
                      trailing: IconButton(
                        icon: Icon(Icons.delete, color: Theme.of(context).colorScheme.error),
                        onPressed: userProvider.currentUser?.id == user.id ? null : () {
                          showDialog(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              title: Text(AppLocalizations.of(context)?.translate('are_you_sure') ?? 'دڵنیایت؟'),
                              content: Text('${AppLocalizations.of(context)?.translate('confirm_delete_user') ?? 'ئایا دڵنیایت لە Deleteی'} ${user.username}?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(dCtx).pop(), child: Text(AppLocalizations.of(context)?.translate('no') ?? 'نەخێر')),
                                TextButton(
                                  child: Text(AppLocalizations.of(context)?.translate('yes') ?? 'بەڵێ'),
                                  onPressed: () async {
                                    Navigator.of(dCtx).pop();
                                    final deleted = await userProvider.deleteUser(user.id);
                                    if (!deleted && context.mounted) {
                                      showDialog(
                                        context: context,
                                        builder: (ctx2) => AlertDialog(
                                          title: Text(AppLocalizations.of(context)?.translate('cannot_delete_user') ?? 'ناتوانرێت بەکارهێنەر بسڕدرێتەوە'),
                                          content: Text(AppLocalizations.of(context)?.translate('user_has_activity') ?? 'ئەم بەکارهێنەرە چالاکی هەیە و ناتوانرێت بسڕدرێتەوە'),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.of(ctx2).pop(),
                                              child: Text(AppLocalizations.of(context)?.translate('ok') ?? 'باشە'),
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              }
            },
          ),
        ),
      ],
    );
    final fab = FloatingActionButton(
      backgroundColor: Theme.of(context).colorScheme.primary,
      foregroundColor: LaniPos.onPrimary,
      onPressed: () => _showAddEditUserDialog(context),
      child: const Icon(Icons.add),
    );
    if (embedded) {
      return Scaffold(body: LaniFadeRise(child: body), floatingActionButton: fab);
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(AppLocalizations.of(context)?.translate('user_management') ?? 'User Management'),
        actions: [exportButton],
      ),
      body: LaniFadeRise(child: body),
      floatingActionButton: fab,
    );
  }
}
