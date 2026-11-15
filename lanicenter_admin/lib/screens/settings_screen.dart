import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/widgets/admin_optimistic_switch.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/app_update_gate.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final platformSettingsProvider =
    FutureProvider.autoDispose<Map<String, String>>((ref) {
  return ref.watch(platformApiProvider).getSettings();
});

final remoteConfigProvider =
    FutureProvider.autoDispose<Map<String, String>>((ref) {
  return ref.watch(platformApiProvider).getRemoteConfig();
});

final featureFlagsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(platformApiProvider).listFeatureFlags();
});

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _ctrls = <String, TextEditingController>{};
  final _remoteCtrls = <String, TextEditingController>{};
  bool _saving = false;
  bool _savingRemote = false;

  static const _remoteKeys = [
    'apiBase',
    'apiPool',
    'sections',
    'rotateMinutes',
    'siteBase',
    'releasesHost',
  ];

  static const _keys = [
    'defaultFeePercent',
    'minBuyerAppVersion',
    'minSupplierAppVersion',
    'minAdminAppVersion',
    'storefrontChrome',
  ];

  String _label(AsyncValue<AppStrings> s, String key) => s.tr('setting_$key');

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    for (final c in _remoteCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrl(String key, String value) {
    return _ctrls.putIfAbsent(key, () => TextEditingController(text: value));
  }

  Future<void> _save() async {
    LaniMotion.lightHaptic();
    final s = ref.read(stringsProvider).valueOrNull;
    setState(() => _saving = true);
    try {
      final map = <String, String>{
        for (final k in _keys) k: (_ctrls[k]?.text ?? '').trim(),
      };
      await ref.read(platformApiProvider).saveSettings(map);
      ref.invalidate(platformSettingsProvider);
      if (mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  TextEditingController _remoteCtrl(String key, String value) {
    return _remoteCtrls.putIfAbsent(
      key,
      () => TextEditingController(text: value),
    );
  }

  Future<void> _saveRemote() async {
    LaniMotion.lightHaptic();
    final s = ref.read(stringsProvider).valueOrNull;
    setState(() => _savingRemote = true);
    try {
      final map = <String, String>{
        for (final k in _remoteKeys) k: (_remoteCtrls[k]?.text ?? '').trim(),
      };
      await ref.read(platformApiProvider).saveRemoteConfig(map);
      ref.invalidate(remoteConfigProvider);
      if (mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _savingRemote = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final settingsAsync = ref.watch(platformSettingsProvider);
    final remoteAsync = ref.watch(remoteConfigProvider);
    final flagsAsync = ref.watch(featureFlagsProvider);

    return AdminPage(
      title: s.tr('settings'),
      onRefresh: () async {
        ref.invalidate(platformSettingsProvider);
        ref.invalidate(remoteConfigProvider);
        ref.invalidate(featureFlagsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          LaniTgSection(
            header: s.tr('settings_section_about'),
            children: [
              LaniTgCell(
                leading: Icon(
                  FLucideIcons.refreshCw,
                  color: context.theme.colors.mutedForeground,
                  size: 22,
                ),
                title: s.tr('settings_check_update'),
                subtitle: s.tr('settings_check_update_sub'),
                onTap: () async {
                  LaniMotion.mediumHaptic();
                  await AppUpdateGate.checkAndPrompt(
                    context,
                    ref,
                    ignoreSoftDismiss: true,
                    notifyIfCurrent: true,
                  );
                },
                showDivider: false,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              s.tr('settings_help'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: LaniOcean.muted,
                    height: 1.35,
                  ),
            ),
          ),
          LaniTgSection(
            header: s.tr('platform_settings'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: AsyncBody(
                  async: settingsAsync,
                  onRetry: () => ref.invalidate(platformSettingsProvider),
                  builder: (settings) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final k in _keys)
                              SizedBox(
                                width: 320,
                                child: LaniTextField(
                                  controller: _ctrl(k, settings[k] ?? ''),
                                  label: _label(s, k),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        LaniPrimaryButton(
                          onPress: _saving ? null : _save,
                          label: s.tr('save'),
                        ),
                        if (_saving) ...[
                          const SizedBox(height: 10),
                          const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: FCircularProgress(),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
          LaniTgSection(
            header: s.tr('remote_config_section'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: AsyncBody(
                  async: remoteAsync,
                  onRetry: () => ref.invalidate(remoteConfigProvider),
                  builder: (config) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s.tr('remote_config_help'),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: LaniOcean.muted,
                                height: 1.35,
                              ),
                        ),
                        const SizedBox(height: 12),
                        for (final k in _remoteKeys) ...[
                          LaniTextField(
                            controller: _remoteCtrl(k, config[k] ?? ''),
                            label: s.tr('remote_$k'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        LaniPrimaryButton(
                          onPress: _savingRemote ? null : _saveRemote,
                          label: s.tr('save'),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
          LaniTgSection(
            header: s.tr('feature_flags'),
            children: [
              AsyncBody(
                async: flagsAsync,
                onRetry: () => ref.invalidate(featureFlagsProvider),
                builder: (flags) {
                  if (flags.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(14, 20, 14, 20),
                      child: LaniEmptyBody(
                        message: s.tr('empty'),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < flags.length; i++)
                        AdminOptimisticSwitch(
                          title: '${flags[i]['key']}',
                          value: flags[i]['enabled'] == true,
                          onSync: (v) => ref
                              .read(platformApiProvider)
                              .upsertFeatureFlag(
                                key: '${flags[i]['key']}',
                                enabled: v,
                              ),
                          onSynced: () =>
                              ref.invalidate(featureFlagsProvider),
                          onError: (e) {
                            if (context.mounted) {
                              ApiErrors.showSnack(context, ref, e);
                            }
                          },
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
