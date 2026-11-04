import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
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
  bool _saving = false;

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

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final settingsAsync = ref.watch(platformSettingsProvider);
    final flagsAsync = ref.watch(featureFlagsProvider);

    return AdminPage(
      title: s.tr('settings'),
      onRefresh: () async {
        ref.invalidate(platformSettingsProvider);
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
                        LaniTgCell(
                          title: '${flags[i]['key']}',
                          trailing: LaniSwitch(
                            value: flags[i]['enabled'] == true,
                            onChange: (v) async {
                              try {
                                await ref
                                    .read(platformApiProvider)
                                    .upsertFeatureFlag(
                                      key: '${flags[i]['key']}',
                                      enabled: v,
                                    );
                                ref.invalidate(featureFlagsProvider);
                              } catch (e) {
                                if (context.mounted) {
                                  ApiErrors.showSnack(context, ref, e);
                                }
                              }
                            },
                          ),
                          showDivider: i < flags.length - 1,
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
