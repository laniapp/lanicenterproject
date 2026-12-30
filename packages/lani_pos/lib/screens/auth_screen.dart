import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../providers/user_provider.dart';
import '../providers/settings_provider.dart';
import '../services/pos_supplier_auth.dart';
import './home_screen.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../helpers/database_helper.dart';
import '../models/user.dart';

enum _AuthMode { local, supplier }

class AuthScreen extends StatefulWidget {
  static const routeName = '/auth';
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _totpController = TextEditingController();
  final _auth = PosSupplierAuth();

  _AuthMode _mode = _AuthMode.local;
  bool _isLoading = false;
  String? _fieldError;
  String? _pendingChallengeId;
  bool _awaiting2fa = false;

  @override
  void initState() {
    super.initState();
    // Debug tills skip typing the local seed login. Release stays blank.
    if (kDebugMode) {
      _usernameController.text = UserProvider.seedAdminUsername;
      _passwordController.text = UserProvider.seedAdminPassword;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _totpController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_awaiting2fa) {
      await _submit2fa();
      return;
    }
    if (_mode == _AuthMode.supplier) {
      await _submitSupplier();
      return;
    }
    await _submitLocal();
  }

  Future<void> _submitLocal() async {
    final loc = AppLocalizations.of(context);
    final fillMsg = loc?.pleaseFillField ?? 'تکایە خانەکە پڕ بکەوە';
    final user = _usernameController.text.trim();
    final pass = _passwordController.text;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final users = Provider.of<UserProvider>(context, listen: false);

    if (user.isEmpty || pass.isEmpty) {
      setState(() => _fieldError = fillMsg);
      return;
    }

    if (settings.isPosEntitlementExpired) {
      setState(() {
        _fieldError =
            'POS access expired. Reconnect with supplier owner account';
        users.entitlementBlocked = true;
      });
      return;
    }
    users.entitlementBlocked = false;

    setState(() {
      _fieldError = null;
      _isLoading = true;
    });
    try {
      final success = await users.login(user, pass);
      if (!mounted) return;
      if (success) {
        LaniMotion.lightHaptic();
        Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              loc?.invalidCredentials ?? 'ناوی بەکارھێنەر یان وشەی نھێنی ھەڵەیە',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Login error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitSupplier() async {
    final fillMsg = 'تکایە خانەکە پڕ بکەوە';
    final id = _usernameController.text.trim();
    final pass = _passwordController.text;
    if (id.isEmpty || pass.isEmpty) {
      setState(() => _fieldError = fillMsg);
      return;
    }
    setState(() {
      _fieldError = null;
      _isLoading = true;
    });
    try {
      final body = await _auth.login(identifier: id, password: pass);
      if (!mounted) return;
      await _handleSupplierBody(body);
    } catch (e) {
      if (mounted) {
        setState(() => _fieldError = 'Network error: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submit2fa() async {
    final code = _totpController.text.trim();
    if (code.isEmpty || _pendingChallengeId == null) {
      setState(() => _fieldError = 'Enter authenticator code');
      return;
    }
    setState(() {
      _fieldError = null;
      _isLoading = true;
    });
    try {
      final body = await _auth.verify2fa(
        challengeId: _pendingChallengeId!,
        code: code,
      );
      if (!mounted) return;
      await _handleSupplierBody(body);
    } catch (e) {
      if (mounted) setState(() => _fieldError = '2FA error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleSupplierBody(Map<String, dynamic> body) async {
    if (body['requires2FA'] == true) {
      setState(() {
        _awaiting2fa = true;
        _pendingChallengeId = '${body['challengeId'] ?? ''}';
        _fieldError = null;
      });
      return;
    }

    final ok = body['_ok'] == true && body['accessToken'] != null;
    if (!ok) {
      setState(() {
        _fieldError = '${body['error'] ?? 'Supplier POS login failed'}';
        _awaiting2fa = false;
        _pendingChallengeId = null;
      });
      return;
    }

    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final users = Provider.of<UserProvider>(context, listen: false);
    final sellerId = '${body['sellerId'] ?? ''}';
    final expires = '${body['entitlementExpiresAt'] ?? ''}';
    final access = '${body['accessToken']}';
    final refresh = '${body['refreshToken'] ?? ''}';
    final nestUser = body['user'] is Map
        ? Map<String, dynamic>.from(body['user'] as Map)
        : <String, dynamic>{};

    await settings.applyPosSupplierSession(
      sellerId: sellerId,
      accessToken: access,
      refreshToken: refresh,
      entitlementExpiresAt: expires,
    );
    users.entitlementBlocked = false;

    // Ensure a local admin exists for offline till after bind.
    await users.loadUsers();
    final uname = '${nestUser['username'] ?? _usernameController.text.trim()}'
        .trim()
        .toLowerCase();
    var local = users.getUserByUsername(uname);
    if (local == null) {
      // Random local password — owner re-enters via Supplier tab; cashiers get separate users.
      final tempPass = 'pos-${DateTime.now().millisecondsSinceEpoch}';
      await users.addUser(
        username: uname.isEmpty ? 'owner' : uname,
        password: tempPass,
        role: UserRole.admin,
        name: '${nestUser['name'] ?? uname}',
        phoneNumber: '${nestUser['phoneNumber'] ?? ''}',
        idNumber: '',
        isHidden: false,
      );
      await users.loadUsers();
      local = users.getUserByUsername(uname.isEmpty ? 'owner' : uname);
    } else if (local.role != UserRole.admin) {
      await users.updateUser(local.copyWith(role: UserRole.admin));
      await users.loadUsers();
      local = users.getUserByUsername(local.username);
    }

    if (local != null) {
      users.setSessionUser(local);
      final now = DateTime.now().toIso8601String();
      await DatabaseHelper().updateUser(
        local.copyWith(lastLogin: now),
      );
    }

    if (!mounted) return;
    LaniMotion.lightHaptic();
    Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
  }

  @override
  Widget build(BuildContext context) {
    final deviceSize = MediaQuery.sizeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = AppResponsive.isCompact(context);
    final logoSize = AppResponsive.logoSize(context).clamp(48.0, 72.0);
    final cardWidth = deviceSize.width > 500
        ? 400.0
        : (deviceSize.width * (compact ? 0.92 : 0.88));
    final hPad = compact ? 14.0 : 18.0;
    final vPad = compact ? 16.0 : 20.0;
    final loc = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final bg = isDark
        ? LaniOcean.darkCanvas
        : Color.lerp(LaniPos.primarySoft, LaniOcean.surface2, 0.4)!;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 14,
              vertical: 12,
            ),
            child: LaniFadeRise(
              duration: LaniMotion.normal,
              offset: 0.03,
              child: SizedBox(
                width: cardWidth,
                child: LaniPanel(
                  padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LaniBrandMark(
                        size: logoSize,
                        brand: LaniAppBrand.pos,
                      ),
                      SizedBox(height: compact ? 6 : 8),
                      Text(
                        'Lani POS',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.primary,
                              letterSpacing: -0.2,
                            ),
                      ),
                      SizedBox(height: compact ? 12 : 14),
                      SegmentedButton<_AuthMode>(
                        segments: const [
                          ButtonSegment(
                            value: _AuthMode.local,
                            label: Text('Local'),
                            icon: Icon(Icons.storefront_outlined, size: 16),
                          ),
                          ButtonSegment(
                            value: _AuthMode.supplier,
                            label: Text('Supplier'),
                            icon: Icon(Icons.business_outlined, size: 16),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: _isLoading
                            ? null
                            : (s) {
                                setState(() {
                                  _mode = s.first;
                                  _awaiting2fa = false;
                                  _pendingChallengeId = null;
                                  _fieldError = null;
                                  _totpController.clear();
                                });
                              },
                      ),
                      SizedBox(height: compact ? 14 : 18),
                      if (_awaiting2fa) ...[
                        Text(
                          'Enter authenticator code',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 10),
                        LaniTextField(
                          controller: _totpController,
                          label: 'TOTP',
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) {
                            if (!_isLoading) _submit();
                          },
                          prefix: Icon(
                            FLucideIcons.lock,
                            size: 18,
                            color: scheme.primary,
                          ),
                        ),
                      ] else ...[
                        LaniTextField(
                          controller: _usernameController,
                          label: _mode == _AuthMode.supplier
                              ? 'Email / phone / username'
                              : (loc?.username ?? 'ناوی بەکارھێنەر'),
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          prefix: Icon(
                            FLucideIcons.user,
                            size: 18,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        LaniTextField(
                          controller: _passwordController,
                          label: loc?.password ?? 'وشەی نھێنی',
                          obscure: true,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) {
                            if (!_isLoading) _submit();
                          },
                          prefix: Icon(
                            FLucideIcons.lock,
                            size: 18,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                      if (_fieldError != null) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            _fieldError!,
                            style: TextStyle(
                              color: scheme.error,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      SizedBox(height: compact ? 14 : 18),
                      if (_isLoading)
                        SizedBox(
                          height: 48,
                          child: Center(
                            child: CircularProgressIndicator(
                              color: scheme.primary,
                              strokeWidth: 2.5,
                            ),
                          ),
                        )
                      else
                        LaniPrimaryButton(
                          label: _awaiting2fa
                              ? 'Verify'
                              : (loc?.login ?? 'چوونەژوورەوە'),
                          onPress: _submit,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
