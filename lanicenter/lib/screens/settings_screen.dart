// File: lib/screens/settings_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lanicenter/core/constants/app_info.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/app_rating.dart';
import 'package:lanicenter/services/app_version_resolver.dart';
import 'package:lanicenter/services/biometric_lock.dart';
import 'package:lanicenter/services/local_push_service.dart';
import 'package:lanicenter/services/notification_prefs.dart';
import 'package:lanicenter/services/session_idle_prefs.dart';
import 'package:lanicenter/widgets/force_update_gate.dart';

import 'package:lanicenter/widgets/language_flag.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final auth = ref.watch(authProvider);

    return LaniPage(
      nested: true,
      childPad: false,
      title: Text(s.tr('settings_title')),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          LaniStagger(
            children: [
              LaniTgSection(
            header: s.tr('settings_section_general'),
            children: [
              _ChipPreference(
                title: s.tr('language'),
                child: LaniChoiceGroup(
                  children: [
                    for (final l in AppLang.buyerPicker)
                      LaniFilterChip(
                        label: s.tr('lang_${l.code}'),
                        avatar: LanguageFlag(l, size: 22),
                        selected: lang == l,
                        onSelected: (_) {
                          LaniMotion.lightHaptic();
                          ref.read(localeProvider.notifier).setLang(l);
                        },
                      ),
                  ],
                ),
              ),
              const LaniDivider(indent: 14, endIndent: 14),
              _ChipPreference(
                title: s.tr('currency'),
                child: LaniChoiceGroup(
                  children: [
                    for (final entry in [
                      ('IQD', s.tr('currency_iqd')),
                      ('USD', s.tr('currency_usd')),
                      ('EUR', s.tr('currency_eur')),
                    ])
                      LaniFilterChip(
                        label: entry.$2,
                        selected:
                            ref.watch(displayCurrencyProvider) == entry.$1,
                        onSelected: (_) {
                          LaniMotion.lightHaptic();
                          ref
                              .read(displayCurrencyProvider.notifier)
                              .setCurrency(entry.$1);
                        },
                      ),
                  ],
                ),
              ),
              const LaniDivider(indent: 14, endIndent: 14),
              _ChipPreference(
                title: s.tr('style_font'),
                child: LaniChoiceGroup(
                  children: [
                    for (final font in LaniUiFont.settingsChoices)
                      LaniFilterChip(
                        label: font.labelFor(lang.code),
                        selected: (ref.watch(uiFontProvider) ??
                                LaniUiFont.defaultForLang(lang.code).id) ==
                            font.id,
                        onSelected: (_) {
                          LaniMotion.lightHaptic();
                          ref.read(uiFontProvider.notifier).setFont(
                                font,
                                lang: lang.code,
                              );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
          LaniTgSection(
            header: s.tr('settings_section_security'),
            children: [
              _BiometricTile(s: s),
              _IdleTimeoutTile(s: s),
            ],
          ),
          LaniTgSection(
            header: s.tr('settings_section_alerts'),
            children: [
              _NotifyTile(s: s),
            ],
          ),
          LaniTgSection(
            header: s.tr('settings_section_data'),
            children: [
              _SettingsCell(
                icon: FLucideIcons.brushCleaning,
                title: s.tr('settings_clear_cache'),
                subtitle: s.tr('settings_clear_cache_sub'),
                onTap: () => _clearCache(context, s),
              ),
              _SettingsCell(
                icon: FLucideIcons.gavel,
                title: s.tr('legal_title'),
                subtitle: s.tr('privacy_policy'),
                onTap: () {
                  LaniMotion.lightHaptic();
                  context.push('/legal');
                },
              ),
              _SettingsCell(
                icon: FLucideIcons.sparkles,
                title: s.tr('ai_assistant_title'),
                subtitle: s.tr('ai_assistant_hint'),
                onTap: () {
                  LaniMotion.lightHaptic();
                  context.push('/ai');
                },
              ),
              _SettingsCell(
                icon: FLucideIcons.headset,
                title: s.tr('support_live_chat'),
                subtitle: s.tr('support_live_chat_sub'),
                onTap: () {
                  LaniMotion.lightHaptic();
                  context.push('/support/chat');
                },
              ),
              _SettingsCell(
                icon: FLucideIcons.messageCircle,
                title: s.tr('support_whatsapp'),
                subtitle: s.tr('support_whatsapp_sub'),
                onTap: () => _openWhatsApp(context, s),
                showDivider: auth.isAuthenticated,
              ),
              if (auth.isAuthenticated)
                _SettingsCell(
                  icon: FLucideIcons.trash2,
                  title: s.tr('settings_delete_account'),
                  subtitle: s.tr('settings_delete_account_sub'),
                  destructive: true,
                  onTap: () => _deleteAccount(context, ref, s),
                  showDivider: false,
                ),
            ],
          ),
          LaniTgSection(
            header: s.tr('settings_section_about'),
            children: [
              _SettingsCell(
                icon: FLucideIcons.star,
                title: s.tr('rate_app'),
                subtitle: s.tr('rate_app_sub'),
                onTap: () => _rateApp(context, s),
              ),
              _SettingsCell(
                icon: FLucideIcons.refreshCw,
                title: s.tr('settings_check_update'),
                subtitle: s.tr('settings_check_update_sub'),
                onTap: () => _checkForUpdates(context, ref),
              ),
              FutureBuilder<String>(
                future: AppVersionResolver.resolve(
                  fallback: AppInfo.version,
                ),
                builder: (context, snap) {
                  final ver = snap.data ?? AppInfo.version;
                  return _SettingsCell(
                    icon: FLucideIcons.info,
                    title: s.tr('settings_app_version'),
                    subtitle: ver,
                    showDivider: false,
                  );
                },
              ),
            ],
          ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _checkForUpdates(BuildContext context, WidgetRef ref) async {
    LaniMotion.mediumHaptic();
    await ForceUpdateGate.checkAndPrompt(
      context,
      ref,
      ignoreSoftDismiss: true,
      notifyIfCurrent: true,
    );
  }

  Future<void> _clearCache(
    BuildContext context,
    AsyncValue<AppStrings> s,
  ) async {
    LaniMotion.mediumHaptic();
    final ok = await showLaniConfirmDialog(
      context,
      title: s.tr('settings_clear_cache'),
      message: s.tr('settings_clear_cache_confirm'),
      confirmLabel: s.tr('settings_clear_cache'),
      cancelLabel: s.tr('profile_cancel'),
    );
    if (ok != true || !context.mounted) return;
    try {
      await DefaultCacheManager().emptyCache();
      // Keep auth/locale/biometric prefs — only drop soft UI caches.
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        if (k.startsWith('lani_cache_') || k.startsWith('dio_cache_')) {
          await prefs.remove(k);
        }
      }
      if (!context.mounted) return;
      showLaniToast(context, title: s.tr('settings_cache_cleared'));
    } catch (_) {
      if (!context.mounted) return;
      showLaniErrorToast(context, s.tr('settings_cache_failed'));
    }
  }

  Future<void> _rateApp(
    BuildContext context,
    AsyncValue<AppStrings> s,
  ) async {
    LaniMotion.lightHaptic();
    final ok = await AppRating.openStore();
    if (!ok && context.mounted) {
      showLaniErrorToast(context, s.tr('rate_app_failed'));
    }
  }

  Future<void> _openWhatsApp(
    BuildContext context,
    AsyncValue<AppStrings> s,
  ) async {
    LaniMotion.lightHaptic();
    var digits = '';
    try {
      digits = (dotenv.env['SUPPORT_WHATSAPP'] ?? '').replaceAll(
        RegExp(r'\D'),
        '',
      );
    } catch (e) {
      debugPrint('[settings] SUPPORT_WHATSAPP env read failed: $e');
    }
    final uri = Uri.parse('https://wa.me/$digits');
    if (digits.isEmpty) {
      if (context.mounted) {
        showLaniErrorToast(context, s.tr('support_open_failed'));
      }
      return;
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      showLaniErrorToast(context, s.tr('support_open_failed'));
    }
  }

  Future<void> _deleteAccount(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<AppStrings> s,
  ) async {
    LaniMotion.mediumHaptic();
    final ok = await showLaniConfirmDialog(
      context,
      title: s.tr('settings_delete_account'),
      message: s.tr('settings_delete_step_body'),
      confirmLabel: s.tr('continue'),
      cancelLabel: s.tr('profile_cancel'),
      destructive: true,
    );
    if (ok != true || !context.mounted) return;
    final typed = TextEditingController();
    final typedOk = await showLaniConfirmDialog(
      context,
      title: s.tr('settings_delete_account'),
      message: s.tr('settings_delete_step_body'),
      confirmLabel: s.tr('settings_delete_account'),
      cancelLabel: s.tr('profile_cancel'),
      destructive: true,
      fieldLabel: s.tr('settings_delete_type_hint'),
      fieldController: typed,
    );
    if (typedOk != true || !context.mounted) return;
    if (typed.text.trim() != 'DELETE') {
      showLaniErrorToast(context, s.tr('settings_delete_type_mismatch'));
      return;
    }
    final deleted = await ref.read(authProvider.notifier).deleteAccount();
    if (!context.mounted) return;
    if (!deleted) {
      showLaniErrorToast(
        context,
        ref.read(authProvider).error ?? s.tr('err_generic'),
      );
      return;
    }
    await BiometricLock().disable();
    await ref.read(cartProvider.notifier).refresh();
    await ref.read(wishlistProvider.notifier).refresh();
    if (!context.mounted) return;
    showLaniToast(context, title: s.tr('settings_delete_account_done'));
    context.go('/profile');
  }
}

class _ChipPreference extends StatelessWidget {
  const _ChipPreference({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _SettingsCell extends StatelessWidget {
  const _SettingsCell({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.destructive = false,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? LaniColors.danger : LaniColors.primary;
    return LaniTgCell(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      destructive: destructive,
      showDivider: showDivider,
      leading: SizedBox(
        width: 42,
        height: 42,
        child: DecoratedBox(
          decoration: destructive
              ? BoxDecoration(
                  color: LaniOcean.danger.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
                  boxShadow: LaniSurfaces.elevationSoft,
                )
              : LaniSurfaces.compactM3(Theme.of(context).colorScheme, selected: true),
          child: Center(
            child: Icon(icon, color: color, size: 22),
          ),
        ),
      ),
      trailing: onTap == null
          ? const SizedBox.shrink()
          : LaniDirectionalIcons.chevronForward(
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
    );
  }
}

class _IdleTimeoutTile extends StatefulWidget {
  const _IdleTimeoutTile({required this.s});
  final AsyncValue<AppStrings> s;

  @override
  State<_IdleTimeoutTile> createState() => _IdleTimeoutTileState();
}

class _IdleTimeoutTileState extends State<_IdleTimeoutTile> {
  final _prefs = SessionIdlePrefs();
  int _minutes = 15;

  @override
  void initState() {
    super.initState();
    _prefs.minutes.then((v) {
      if (mounted) setState(() => _minutes = v);
    });
  }

  String _label(int m) {
    if (m <= 0) return widget.s.tr('session_idle_off');
    return widget.s.tr('session_idle_minutes', {'m': '$m'});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LaniTgCell(
          title: widget.s.tr('session_idle_title'),
          subtitle: widget.s.tr('session_idle_sub'),
          onTap: null,
          showDivider: false,
          leading: SizedBox(
            width: 42,
            height: 42,
            child: DecoratedBox(
              decoration: LaniSurfaces.compactM3(Theme.of(context).colorScheme, selected: true),
              child: Center(
                child: Icon(
                  FLucideIcons.timer,
                  color: Theme.of(context).colorScheme.primary,
                  size: 22,
                ),
              ),
            ),
          ),
          trailing: const SizedBox.shrink(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: LaniChoiceGroup(
            children: [
              for (final m in SessionIdlePrefs.defaults)
                LaniFilterChip(
                  label: _label(m),
                  selected: _minutes == m,
                  onSelected: (_) async {
                    LaniMotion.lightHaptic();
                    setState(() => _minutes = m);
                    await _prefs.setMinutes(m);
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NotifyTile extends StatefulWidget {
  const _NotifyTile({required this.s});
  final AsyncValue<AppStrings> s;

  @override
  State<_NotifyTile> createState() => _NotifyTileState();
}

class _NotifyTileState extends State<_NotifyTile> {
  bool _on = true;
  final _prefs = NotificationPrefs();

  @override
  void initState() {
    super.initState();
    _prefs.orderAlerts.then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LaniTgCell(
      title: widget.s.tr('notifications_orders'),
      onTap: null,
      showDivider: false,
      leading: SizedBox(
        width: 42,
        height: 42,
        child: DecoratedBox(
          decoration: LaniSurfaces.compactM3(Theme.of(context).colorScheme, selected: true),
          child: Center(
            child: Icon(
              FLucideIcons.bellRing,
              color: Theme.of(context).colorScheme.primary,
              size: 22,
            ),
          ),
        ),
      ),
      trailing: LaniSwitch(
        value: _on,
        onChange: (v) async {
          if (v) {
            final allowed =
                await LocalPushService.instance.requestPermission();
            if (!context.mounted) return;
            if (!allowed) {
              setState(() => _on = false);
              showLaniErrorToast(
                context,
                widget.s.tr('notifications_permission_denied'),
              );
              return;
            }
          }
          if (!context.mounted) return;
          setState(() => _on = v);
          await _prefs.setOrderAlerts(v);
        },
      ),
    );
  }
}

class _BiometricTile extends StatefulWidget {
  const _BiometricTile({required this.s});
  final AsyncValue<AppStrings> s;

  @override
  State<_BiometricTile> createState() => _BiometricTileState();
}

class _BiometricTileState extends State<_BiometricTile> {
  final _lock = BiometricLock();
  bool _on = false;
  bool _ready = false;
  String _subtitle = '';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final enabled = await _lock.enabled;
    final can = await _lock.canUse;
    final types = await _lock.enrolledTypes();
    final lang = widget.s.valueOrNull?.lang ?? AppLang.ckb;
    if (!mounted) return;
    setState(() {
      _on = enabled;
      _ready = can;
      _subtitle = can
          ? _lock.methodsSummary(types, rtl: lang.isRtl)
          : widget.s.tr('biometric_unavailable');
    });
  }

  Future<void> _onChanged(bool v) async {
    LaniMotion.lightHaptic();
    final s = widget.s;
    if (v) {
      final result = await _lock.enableWithChallenge(
        reason: s.tr('biometric_enable_reason'),
        title: s.tr('app_name'),
        hint: s.tr('biometric_system_hint'),
        cancel: s.tr('profile_cancel'),
        fallbackTitle: s.tr('biometric_use_device_pin'),
      );
      if (!mounted) return;
      if (!result.success) {
        if (!result.canceled) {
          showLaniErrorToast(
            context,
            s.tr(result.errorKey ?? 'biometric_failed'),
          );
        }
        await _refresh();
        return;
      }
    } else {
      await _lock.disable();
    }
    if (mounted) {
      setState(() => _on = v);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final leading = SizedBox(
      width: 42,
      height: 42,
      child: DecoratedBox(
        decoration: LaniSurfaces.compactM3(Theme.of(context).colorScheme, selected: true),
        child: Center(
          child: Icon(
            FLucideIcons.fingerprint,
            color: Theme.of(context).colorScheme.primary,
            size: 22,
          ),
        ),
      ),
    );
    if (!_ready && !_on) {
      return LaniTgCell(
        title: widget.s.tr('biometric_lock'),
        subtitle: widget.s.tr('biometric_unavailable'),
        onTap: null,
        leading: leading,
        trailing: const SizedBox.shrink(),
      );
    }
    return LaniTgCell(
      title: widget.s.tr('biometric_lock'),
      subtitle: _subtitle,
      onTap: null,
      leading: leading,
      trailing: LaniSwitch(
        value: _on,
        onChange: _onChanged,
      ),
    );
  }
}
