import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../helpers/app_localizations.dart';
import '../constants/app_constants.dart';
import '../providers/user_provider.dart';
import '../providers/settings_provider.dart';
import '../sync/sync_engine.dart';

/// PC admin console: devices, remote sync repair, wipe, and update push.
class DeviceSecurityScreen extends StatefulWidget {
  static const routeName = '/device-security';

  final bool embedded;
  const DeviceSecurityScreen({super.key, this.embedded = false});

  @override
  State<DeviceSecurityScreen> createState() => _DeviceSecurityScreenState();
}

class _DeviceSecurityScreenState extends State<DeviceSecurityScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _devices = [];
  final _versionCtrl = TextEditingController(text: AppConstants.appVersion);
  final _titleCtrl = TextEditingController(text: 'Lani POS update');
  final _notesCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  bool _forceUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _versionCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final user = Provider.of<UserProvider>(context, listen: false);
    if (!user.isAdmin) {
      setState(() {
        _loading = false;
        _error = 'Admin only';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      if (!settings.cloudSyncEnabled) {
        settings.setCloudSyncEnabled(true);
      }
      final sync = Provider.of<SyncEngine>(context, listen: false);
      final list = await sync.adminListDevices();
      if (!mounted) return;
      setState(() {
        _devices = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _confirmAndRun({
    required String title,
    required String body,
    required Future<void> Function() action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$title — sent')));
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _rename(Map<String, dynamic> d) async {
    final ctrl = TextEditingController(text: (d['label'] ?? d['name'] ?? '').toString());
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Device label'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Name (e.g. Front cashier phone)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (label == null) return;
    if (!mounted) return;
    final sync = Provider.of<SyncEngine>(context, listen: false);
    await sync.adminRenameDevice(d['id'].toString(), label);
    await _refresh();
  }

  Future<void> _publishUpdate() async {
    final sync = Provider.of<SyncEngine>(context, listen: false);
    try {
      final res = await sync.adminPublishRelease(
        version: _versionCtrl.text.trim(),
        title: _titleCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
        downloadUrl: _urlCtrl.text.trim().isEmpty ? null : _urlCtrl.text.trim(),
        forceUpdate: _forceUpdate,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update published — notified ${res['notified'] ?? 0} device(s)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Publish failed: $e')));
    }
  }

  Color _statusColor(Map<String, dynamic> d) {
    final status = (d['status'] ?? 'active').toString();
    if (status == 'blocked' || status == 'wiped') return LaniOcean.danger;
    if (d['online'] == true) return LaniOcean.success;
    return LaniOcean.warning;
  }

  String _statusText(Map<String, dynamic> d) {
    final status = (d['status'] ?? 'active').toString();
    if (status == 'blocked') return 'Blocked';
    if (status == 'wiped') return 'Wiped';
    if (d['online'] == true) return 'Online';
    return 'Offline';
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final body = RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            loc?.translate('device_security_title') ?? 'Device Security Console',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            loc?.translate('device_security_help') ??
                'See every phone/PC using the shop, fix sync, block or wipe lost devices, and push app updates.',
            style: TextStyle(color: LaniOcean.muted),
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            LaniPanel(
              margin: const EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.error_outline, color: LaniOcean.danger),
                title: Text(_error!),
                trailing: TextButton(onPressed: _refresh, child: const Text('Retry')),
              ),
            ),
          Row(
            children: [
              Text(
                '${_devices.length} device(s)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              IconButton(onPressed: _loading ? null : _refresh, icon: const Icon(Icons.refresh)),
            ],
          ),
          const SizedBox(height: 8),
          ..._devices.map(_deviceCard),
          const SizedBox(height: 24),
          Text(
            loc?.translate('push_app_update') ?? 'Push app update',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _versionCtrl,
            decoration: const InputDecoration(labelText: 'Version (e.g. 2.0.2)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notesCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'What\'s new',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _urlCtrl,
            decoration: const InputDecoration(
              labelText: 'Download URL (APK / installer link)',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Force update notice'),
            subtitle: const Text('Show a strong update prompt on devices'),
            value: _forceUpdate,
            onChanged: (v) => setState(() => _forceUpdate = v),
          ),
          FilledButton.icon(
            onPressed: _publishUpdate,
            icon: const Icon(Icons.system_update),
            label: Text(loc?.translate('publish_update_all') ?? 'Publish & notify all devices'),
          ),
          const SizedBox(height: 24),
          Text(
            loc?.translate('security_extra_features') ?? 'Also included',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const _FeatureTip(
            icon: Icons.sync_problem,
            title: 'Force sync / full resync',
            body: 'Repair phones stuck offline without touching them.',
          ),
          const _FeatureTip(
            icon: Icons.phonelink_erase,
            title: 'Remote wipe',
            body:
                'Clears shop data on a lost phone. Use Restore later to allow that device again; it will re-download from the cloud. Uninstall still needs someone on the device (Android security).',
          ),
          const _FeatureTip(
            icon: Icons.restore,
            title: 'Restore / Un-wipe',
            body: 'After a wipe (or block), Restore sets the device active again so Live Sync can resume.',
          ),
          const _FeatureTip(
            icon: Icons.block,
            title: 'Block device',
            body: 'Stops a device from syncing to your cloud API.',
          ),
          const _FeatureTip(
            icon: Icons.monitor_heart_outlined,
            title: 'Health signals',
            body: 'Online status, pending outbox, last error, app version per device.',
          ),
          const _FeatureTip(
            icon: Icons.campaign_outlined,
            title: 'Update broadcast',
            body: 'Send version + download link to every active till.',
          ),
        ],
      ),
    );

    if (widget.embedded) return LaniFadeRise(child: body);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(loc?.translate('device_security_title') ?? 'Device Security'),
      ),
      body: LaniFadeRise(child: body),
    );
  }

  Widget _deviceCard(Map<String, dynamic> d) {
    final id = d['id']?.toString() ?? '';
    final sync = Provider.of<SyncEngine>(context, listen: false);
    final myId = Provider.of<SettingsProvider>(context, listen: false).deviceId;
    final isMe = myId != null && myId == id;
    final title = (d['label'] ?? d['name'] ?? 'Device').toString();
    final platform = (d['platform'] ?? '?').toString();
    final version = (d['appVersion'] ?? '—').toString();
    final pending = d['pendingOutbox'] ?? 0;
    final err = d['lastError']?.toString();

    return LaniPanel(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  platform.toLowerCase().contains('android') ? Icons.phone_android : Icons.computer,
                  color: _statusColor(d),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$title${isMe ? ' (this PC)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        '$platform · v$version · ${_statusText(d)}',
                        style: TextStyle(fontSize: 12, color: LaniOcean.muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor(d).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_statusText(d), style: TextStyle(color: _statusColor(d), fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('ID: $id', style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
            Text(
              'Pending sync: $pending · Last seen: ${d['lastSeenAt'] ?? '—'}',
              style: TextStyle(fontSize: 12, color: LaniOcean.ink2),
            ),
            if (err != null && err.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Error: $err', style: const TextStyle(color: LaniOcean.danger, fontSize: 12)),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.badge_outlined, size: 18),
                  label: const Text('Rename'),
                  onPressed: () => _rename(d),
                ),
                ActionChip(
                  avatar: const Icon(Icons.sync, size: 18),
                  label: const Text('Force sync'),
                  onPressed: () => _confirmAndRun(
                    title: 'Force sync',
                    body: 'Ask this device to sync now.',
                    action: () => sync.adminSendCommand(id, 'force_sync'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.restart_alt, size: 18),
                  label: const Text('Full resync'),
                  onPressed: () => _confirmAndRun(
                    title: 'Full resync',
                    body: 'Device will re-download the full shop database.',
                    action: () => sync.adminSendCommand(id, 'force_full_resync'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.link_off, size: 18),
                  label: const Text('Clear cloud session'),
                  onPressed: () => _confirmAndRun(
                    title: 'Clear session',
                    body: 'Device will drop tokens and re-login to the API.',
                    action: () => sync.adminSendCommand(id, 'clear_session'),
                  ),
                ),
                if (d['status'] == 'wiped')
                  ActionChip(
                    avatar: const Icon(Icons.restore, size: 18, color: LaniOcean.success),
                    label: const Text('Restore / Un-wipe'),
                    onPressed: () => _confirmAndRun(
                      title: 'Restore wiped device',
                      body:
                          'Allow this device to sync again. On the phone/PC: turn Live Sync back on — shop data will re-download from the cloud.',
                      action: () => sync.adminRestoreDevice(id),
                    ),
                  )
                else ...[
                  ActionChip(
                    avatar: Icon(
                      (d['status'] == 'blocked') ? Icons.lock_open : Icons.block,
                      size: 18,
                    ),
                    label: Text(d['status'] == 'blocked' ? 'Unblock' : 'Block'),
                    onPressed: () => _confirmAndRun(
                      title: d['status'] == 'blocked' ? 'Unblock device' : 'Block device',
                      body: d['status'] == 'blocked'
                          ? 'Allow this device to sync again.'
                          : 'This device will be stopped from using live sync.',
                      action: () => sync.adminSetDeviceStatus(
                        id,
                        d['status'] == 'blocked' ? 'active' : 'blocked',
                      ),
                    ),
                  ),
                  if (!isMe)
                    ActionChip(
                      avatar: const Icon(Icons.delete_forever, size: 18, color: LaniOcean.danger),
                      label: const Text('Wipe data'),
                      onPressed: () => _confirmAndRun(
                        title: 'Wipe device data',
                        body:
                            'Deletes ALL shop data on that device and turns sync off. You can Restore it later from this screen. Cannot force-uninstall without MDM.',
                        action: () => sync.adminSendCommand(id, 'wipe_data', payload: {
                          'removeAppHint': true,
                        }),
                      ),
                    ),
                ],
              ],
            ),
          ],
        ),
    );
  }
}

class _FeatureTip extends StatelessWidget {
  const _FeatureTip({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(body),
    );
  }
}

/// Wire remote security UI callbacks once (home screen).
void bindDeviceSecurityCallbacks(BuildContext context) {
  final sync = Provider.of<SyncEngine>(context, listen: false);
  sync.onDeviceBlocked = () async {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This device was blocked by admin')),
    );
  };
  sync.onRemoteWipeCompleted = () async {
    if (!context.mounted) return;
    final user = Provider.of<UserProvider>(context, listen: false);
    user.logout();
    Navigator.of(context).pushNamedAndRemoveUntil('/auth', (_) => false);
  };
  sync.onUpdateAvailable = (release) async {
    if (!context.mounted) return;
    final url = release['downloadUrl']?.toString();
    await showDialog<void>(
      context: context,
      barrierDismissible: release['forceUpdate'] != true,
      builder: (ctx) => AlertDialog(
        title: Text(release['title']?.toString() ?? 'Update available'),
        content: Text(
          [
            if (release['version'] != null) 'Version: ${release['version']}',
            if (release['notes'] != null) release['notes'].toString(),
          ].where((s) => s.toString().trim().isNotEmpty).join('\n\n'),
        ),
        actions: [
          if (release['forceUpdate'] != true)
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Later')),
          if (url != null && url.isNotEmpty)
            FilledButton(
              onPressed: () async {
                final uri = Uri.tryParse(url);
                if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Download'),
            )
          else
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  };
}
