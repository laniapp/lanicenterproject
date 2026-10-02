import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../providers/user_provider.dart';
import './home_screen.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';

class AuthScreen extends StatefulWidget {
  static const routeName = '/auth';
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  String? _fieldError;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final loc = AppLocalizations.of(context);
    final fillMsg = loc?.pleaseFillField ?? 'تکایە خانەکە پڕ بکەوە';
    final user = _usernameController.text.trim();
    final pass = _passwordController.text;

    if (user.isEmpty || pass.isEmpty) {
      setState(() => _fieldError = fillMsg);
      return;
    }
    setState(() {
      _fieldError = null;
      _isLoading = true;
    });
    try {
      final success = await Provider.of<UserProvider>(context, listen: false)
          .login(user, pass);
      if (!mounted) return;
      if (success) {
        LaniMotion.lightHaptic();
        Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              loc?.invalidCredentials ?? 'ناوی بەکارهێنەر یان وشەی نهێنی هەڵەیە',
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
                      SizedBox(height: compact ? 14 : 18),
                      LaniTextField(
                        controller: _usernameController,
                        label: loc?.username ?? 'ناوی بەکارهێنەر',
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
                        label: loc?.password ?? 'وشەی نهێنی',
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
                          label: loc?.login ?? 'چوونەژوورەوە',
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
