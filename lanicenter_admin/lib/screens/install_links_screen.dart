import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/services/platform_api.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:url_launcher/url_launcher.dart';

/// Mint / copy / revoke installer SSO links (admin or supplier APK download).
class InstallLinksScreen extends ConsumerStatefulWidget {
  const InstallLinksScreen({super.key});

  @override
  ConsumerState<InstallLinksScreen> createState() => _InstallLinksScreenState();
}

class _InstallLinksScreenState extends ConsumerState<InstallLinksScreen> {
  final _labelCtrl = TextEditingController();
  String _audience = 'ADMIN';
  String _artifact = 'android';
  int _hours = 24;
  int _maxUses = 5;
  bool _oneTime = false;
  bool _busy = false;
  List<AppInstallInvite> _invites = [];
  String? _lastUrl;

  PlatformApi get _api => ref.read(platformApiProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final list = await _api.listInstallInvites();
      if (!mounted) return;
      setState(() => _invites = list);
    } catch (e) {
      if (!mounted) return;
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _generate() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final invite = await _api.createInstallInvite(
        audience: _audience,
        artifact: _artifact,
        expiresInHours: _hours,
        maxUses: _oneTime ? 1 : _maxUses,
        oneTime: _oneTime,
        label: _labelCtrl.text.trim().isEmpty ? null : _labelCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _lastUrl = invite.url;
        _busy = false;
      });
      await _reload();
      if (invite.url != null && invite.url!.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: invite.url!));
        if (!mounted) return;
        final s = ref.read(stringsProvider).valueOrNull;
        ApiErrors.showMessage(
          context,
          s?.tr('install_link_copied') ?? 'Link copied',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _revoke(AppInstallInvite invite) async {
    try {
      await _api.revokeInstallInvite(invite.id);
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ApiErrors.showSnack(context, ref, e);
    }
  }

  String _inviteStatus(AsyncValue<AppStrings> s, String raw) {
    final key = switch (raw.toLowerCase()) {
      'active' => 'invite_status_active',
      'exhausted' => 'invite_status_exhausted',
      'revoked' => 'invite_status_revoked',
      'expired' => 'invite_status_expired',
      _ => '',
    };
    if (key.isEmpty) return raw;
    final v = s.tr(key);
    return v == key ? raw : v;
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    final s = ref.read(stringsProvider).valueOrNull;
    ApiErrors.showMessage(context, s?.tr('copied') ?? 'copied');
  }

  String _inviteAudience(AsyncValue<AppStrings> s, String raw) {
    final key = switch (raw.toUpperCase()) {
      'ADMIN' => 'install_audience_admin',
      'SUPPLIER' => 'install_audience_supplier',
      'BUYER' => 'install_audience_buyer',
      _ => '',
    };
    if (key.isEmpty) return raw;
    final v = s.tr(key);
    return v == key ? raw : v;
  }

  String _inviteArtifact(AsyncValue<AppStrings> s, String raw) {
    final key = 'install_artifact_${raw.toLowerCase()}';
    final v = s.tr(key);
    return v == key ? raw : v;
  }

  String _expiresLabel(AsyncValue<AppStrings> s, int h) {
    if (h == 1) return s.tr('support_expires_1h');
    if (h == 24) return s.tr('support_expires_24h');
    return s.tr('support_expires_7d');
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final fmt = DateFormat.yMMMd().add_Hm();

    return AdminPage(
      title: s.tr('install_links'),
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
              s.tr('install_intro'),
              style: TextStyle(color: LaniOcean.muted, height: 1.4),
            ),
          const SizedBox(height: 16),
          LaniPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.tr('install_app'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    LaniFilterChip(
                      label: s.tr('install_audience_admin'),
                      selected: _audience == 'ADMIN',
                      onSelected: (_) => setState(() => _audience = 'ADMIN'),
                    ),
                    LaniFilterChip(
                      label: s.tr('install_audience_supplier'),
                      selected: _audience == 'SUPPLIER',
                      onSelected: (_) =>
                          setState(() => _audience = 'SUPPLIER'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  s.tr('install_artifact'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in [
                      ('android', s.tr('install_artifact_android')),
                      ('windows', s.tr('install_artifact_windows')),
                      ('macos', s.tr('install_artifact_macos')),
                      ('linux', s.tr('install_artifact_linux')),
                    ])
                      LaniFilterChip(
                        label: entry.$2,
                        selected: _artifact == entry.$1,
                        onSelected: (_) =>
                            setState(() => _artifact = entry.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                LaniTextField(
                  controller: _labelCtrl,
                  label: s.tr('support_label_optional'),
                  hint: s.tr('install_label_hint'),
                ),
                const SizedBox(height: 12),
                Text(
                  s.tr('support_expires_in'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final h in [1, 24, 168])
                      LaniFilterChip(
                        label: _expiresLabel(s, h),
                        selected: _hours == h,
                        onSelected: (_) => setState(() => _hours = h),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                LaniSwitchTile(
                  title: s.tr('support_one_time_use'),
                  subtitle: s.tr('support_single_open'),
                  value: _oneTime,
                  onChange: (v) => setState(() => _oneTime = v),
                ),
                if (!_oneTime) ...[
                  Text(
                    s.tr('support_max_opens', {'count': '$_maxUses'}),
                  ),
                  Slider(
                    value: _maxUses.toDouble(),
                    min: 1,
                    max: 20,
                    divisions: 19,
                    label: '$_maxUses',
                    onChanged: (v) =>
                        setState(() => _maxUses = v.round().clamp(1, 20)),
                  ),
                ],
                const SizedBox(height: 8),
                LaniPrimaryButton(
                  label: _busy
                      ? s.tr('support_generating')
                      : s.tr('support_generate_copy'),
                  onPress: _busy ? null : _generate,
                ),
                if (_lastUrl != null && _lastUrl!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SelectableText(
                    _lastUrl!,
                    style: const TextStyle(fontSize: 13),
                  ),
                  LaniSpringTap(
                    onTap: () => _open(_lastUrl!),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        s.tr('open_link'),
                        style: const TextStyle(
                          color: LaniStaff.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  LaniSpringTap(
                    onTap: () => _copy(_lastUrl!),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        s.tr('support_copy_again'),
                        style: const TextStyle(
                          color: LaniStaff.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
              s.tr('support_recent_invites'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          const SizedBox(height: 8),
          if (_invites.isEmpty)
            Text(
                s.tr('support_no_invites'),
                style: TextStyle(color: LaniOcean.muted),
              )
          else
            for (var i = 0; i < _invites.length; i++)
              LaniPanel(
                margin: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _invites[i].label?.isNotEmpty == true
                          ? '${_invites[i].label} · ${_inviteAudience(s, _invites[i].audience)} · ${_inviteArtifact(s, _invites[i].artifact)}'
                          : '${_inviteAudience(s, _invites[i].audience)} · ${_inviteArtifact(s, _invites[i].artifact)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.tr('support_invite_line', {
                        'status': _inviteStatus(s, _invites[i].status),
                        'uses': '${_invites[i].useCount}/${_invites[i].maxUses}',
                      }),
                      style: TextStyle(color: LaniOcean.muted, fontSize: 13),
                    ),
                    Text(
                      s.tr('support_expires_at', {
                        'date': fmt.format(_invites[i].expiresAt.toLocal()),
                      }),
                      style: TextStyle(color: LaniOcean.muted, fontSize: 12),
                    ),
                    if ((_invites[i].url ?? '').isNotEmpty)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: LaniSpringTap(
                          onTap: () => _open(_invites[i].url!),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              s.tr('open_link'),
                              style: const TextStyle(
                                color: LaniStaff.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_invites[i].status == 'active')
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: LaniSpringTap(
                          onTap: () => _revoke(_invites[i]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              s.tr('support_revoke'),
                              style: const TextStyle(
                                color: LaniStaff.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
