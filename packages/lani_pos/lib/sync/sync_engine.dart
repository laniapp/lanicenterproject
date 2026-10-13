import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/database_helper.dart';
import '../helpers/logger.dart';
import '../helpers/app_paths.dart';
import '../helpers/platform_capabilities.dart';
import '../constants/app_constants.dart';
import '../providers/settings_provider.dart';
import 'package:path/path.dart' as p;
import 'package:http/http.dart' as http;
import 'sync_api_client.dart';
import 'sync_outbox.dart';
import 'sync_hooks.dart';

enum SyncConnectionState { offline, online, syncing, error }

/// Background offline-first sync engine (push outbox / pull changes).
class SyncEngine extends ChangeNotifier {
  SyncEngine(this._settings);

  final SettingsProvider _settings;
  SyncApiClient? _client;
  Timer? _timer;
  SyncConnectionState _state = SyncConnectionState.offline;
  String? _lastError;
  DateTime? _lastSyncAt;
  int _pending = 0;
  bool _running = false;
  bool _deviceBlocked = false;

  /// Called after a successful push/pull so UI providers reload from SQLite.
  Future<void> Function()? onCatalogSynced;

  /// Remote security: wipe finished - navigate to login.
  Future<void> Function()? onRemoteWipeCompleted;

  /// Remote security: show update dialog.
  Future<void> Function(Map<String, dynamic> release)? onUpdateAvailable;

  /// Remote security: device blocked by admin.
  Future<void> Function()? onDeviceBlocked;

  SyncConnectionState get state => _state;
  String? get lastError => _lastError;
  DateTime? get lastSyncAt => _lastSyncAt;
  int get pendingCount => _pending;
  bool get deviceBlocked => _deviceBlocked;

  SyncApiClient? get apiClient => _client;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => syncNow());
    // Kick soon after start
    Future.delayed(const Duration(seconds: 2), syncNow);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  Future<void> refreshPending() async {
    _pending = await SyncOutbox.instance.pendingCount();
    notifyListeners();
  }

  Future<bool> testTunnelHealth() async {
    final url = _settings.cloudApiUrl.trim();
    if (url.isEmpty) return false;
    try {
      final client = SyncApiClient(baseUrl: url);
      final h = await client.health();
      return h['status'] == 'ok' || h['tunnelReady'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> loginToCloud(String username, String password) async {
    if (_settings.cloudApiUrl.trim().isEmpty) {
      _settings.setCloudApiUrl(SettingsProvider.defaultCloudApiUrl);
    }
    final client = SyncApiClient(
      baseUrl: _settings.cloudApiUrl.trim(),
      onTokensUpdated: (access, refresh) async {
        await _settings.setCloudTokens(accessToken: access, refreshToken: refresh);
      },
    );
    final body = await client.login(username, password);
    await _settings.setCloudTokens(
      accessToken: body['accessToken'] as String?,
      refreshToken: body['refreshToken'] as String?,
    );
    _settings.setCloudUsername(username);
    final reg = await client.registerDevice(
      deviceId: _settings.ensureDeviceId(),
      name: PosPlatform.deviceDisplayName,
      platform: Platform.operatingSystem,
      appVersion: AppConstants.appVersion,
    );
    await _maybePromptLatestRelease(reg);
    _client = client;
    await syncNow(forceSnapshotIfEmpty: true);
  }

  /// Login with built-in shop credentials (no Settings form).
  Future<void> loginToCloudAutomatically() async {
    await loginToCloud(
      _settings.effectiveCloudUsername,
      _settings.effectiveCloudPassword,
    );
  }

  /// Ensure we have a valid cloud session; auto-login when tokens are missing.
  Future<void> ensureCloudAuthenticated() async {
    if (_settings.cloudApiUrl.trim().isEmpty) {
      _settings.setCloudApiUrl(SettingsProvider.defaultCloudApiUrl);
    }
    if (_settings.hasCloudTokens) return;
    await loginToCloudAutomatically();
  }

  Future<void> syncNow({bool forceSnapshotIfEmpty = false}) async {
    if (_running) return;
    if (_deviceBlocked) {
      _state = SyncConnectionState.error;
      _lastError = 'Device blocked by admin';
      notifyListeners();
      return;
    }
    if (!_settings.cloudSyncEnabled) {
      _state = SyncConnectionState.offline;
      notifyListeners();
      return;
    }
    if (_settings.cloudApiUrl.trim().isEmpty) {
      _settings.setCloudApiUrl(SettingsProvider.defaultCloudApiUrl);
    }

    _running = true;
    _state = SyncConnectionState.syncing;
    notifyListeners();

    try {
      // Auto-login if needed (no manual username/password in Settings).
      if (!_settings.hasCloudTokens) {
        _running = false; // loginToCloud → syncNow; avoid re-entrancy lock
        await loginToCloudAutomatically();
        return;
      }

      _client ??= SyncApiClient(
        baseUrl: _settings.cloudApiUrl.trim(),
        accessToken: _settings.cloudAccessToken,
        refreshToken: _settings.cloudRefreshToken,
        onTokensUpdated: (access, refresh) async {
          await _settings.setCloudTokens(accessToken: access, refreshToken: refresh);
        },
      );
      _client!.baseUrl = _settings.cloudApiUrl.trim();
      _client!.accessToken = _settings.cloudAccessToken;
      _client!.refreshToken = _settings.cloudRefreshToken;

      // Connectivity probe
      final health = await _client!.health();
      if (health['status'] != 'ok' && health['tunnelReady'] != true) {
        throw StateError('Tunnel health degraded');
      }

      final cursorStr = await SyncOutbox.instance.getMeta('pull_cursor');
      var cursor = int.tryParse(cursorStr ?? '0') ?? 0;

      // One-time upgrade: older builds only snapped 4 tables - force a full domain snapshot.
      final fullSnapDone = await SyncOutbox.instance.getMeta('full_domain_snapshot_v1');
      final needsFullSnapshot = forceSnapshotIfEmpty || cursor == 0 || fullSnapDone != '1';

      if (needsFullSnapshot) {
        cursor = await _applySnapshot(preferCoreOnly: false);
        await SyncOutbox.instance.setMeta('pull_cursor', '$cursor');
        await SyncOutbox.instance.setMeta('full_domain_snapshot_v1', '1');
      }

      // Ensure local POS users (and their roles) are published to the cloud once.
      await _seedLocalUsersToOutbox();

      // One-time: re-pull users that older builds skipped (hash-only / no plain password).
      await _repairUsersFromSnapshot();

      await _pushOutbox();
      cursor = await _pullSince(cursor);
      await _recomputeLocalProductStock();
      await _downloadMissingProductImages();

      await SyncOutbox.instance.setMeta('pull_cursor', '$cursor');
      await _settings.setSyncCursor(cursor);

      _lastSyncAt = DateTime.now();
      _lastError = null;
      _state = SyncConnectionState.online;
      await refreshPending();
      await _heartbeatAndProcessCommands(syncedOk: true, syncCursor: cursor);
      try {
        await onCatalogSynced?.call();
      } catch (e) {
        Logger.error('SyncEngine catalog reload: $e');
      }
    } catch (e) {
      Logger.error('SyncEngine: $e');
      final msg = e.toString();
      if (msg.contains('blocked') || msg.contains('403')) {
        _deviceBlocked = true;
        _lastError = 'Device blocked by admin';
        _state = SyncConnectionState.error;
        notifyListeners();
        try {
          await onDeviceBlocked?.call();
        } catch (_) {}
        return;
      }
      // Token expired / invalid → clear and retry once with auto-login
      if (msg.contains('401') || msg.contains('Unauthorized')) {
        await _settings.clearCloudSession();
        _client = null;
        _running = false;
        try {
          await loginToCloudAutomatically();
          return;
        } catch (e2) {
          _lastError = e2.toString();
          _state = SyncConnectionState.error;
          notifyListeners();
          return;
        }
      }
      _lastError = msg;
      _state = SyncConnectionState.error;
      notifyListeners();
      try {
        await _heartbeatAndProcessCommands(syncedOk: false, syncCursor: _settings.syncCursor);
      } catch (_) {}
    } finally {
      _running = false;
    }
  }

  Future<void> _heartbeatAndProcessCommands({
    required bool syncedOk,
    required int syncCursor,
  }) async {
    if (_client == null || !_settings.hasCloudTokens) return;
    await refreshPending();
    final res = await _client!.registerDevice(
      deviceId: _settings.ensureDeviceId(),
      name: PosPlatform.deviceDisplayName,
      platform: Platform.operatingSystem,
      appVersion: AppConstants.appVersion,
      pendingOutbox: _pending,
      lastError: syncedOk ? null : _lastError,
      syncCursor: syncCursor,
      syncedOk: syncedOk,
    );
    await _maybePromptLatestRelease(res);
    final commands = (res['commands'] as List?) ?? [];
    for (final raw in commands) {
      final c = Map<String, dynamic>.from(raw as Map);
      await _applyRemoteCommand(c);
    }
  }

  /// If Device Security published a newer release, surface the same dialog as
  /// `show_update` — works on phone and Windows without a per-device push.
  Future<void> _maybePromptLatestRelease(Map<String, dynamic> registerBody) async {
    final raw = registerBody['latestRelease'];
    if (raw is! Map) return;
    final release = Map<String, dynamic>.from(raw);
    final remoteVersion = release['version']?.toString() ?? '';
    if (remoteVersion.isEmpty) return;
    if (!AppConstants.isRemoteVersionNewer(remoteVersion, AppConstants.appVersion)) {
      return;
    }
    await onUpdateAvailable?.call(release);
  }

  Future<void> _applyRemoteCommand(Map<String, dynamic> command) async {
    final id = command['id']?.toString() ?? '';
    final type = command['command']?.toString() ?? '';
    final payload = Map<String, dynamic>.from(command['payload'] as Map? ?? {});
    if (id.isEmpty || type.isEmpty) return;
    try {
      switch (type) {
        case 'force_sync':
          _running = false;
          await syncNow();
          break;
        case 'force_full_resync':
          _running = false;
          await forceFullResync();
          break;
        case 'clear_session':
          await _settings.clearCloudSession();
          _client = null;
          break;
        case 'block':
          _deviceBlocked = true;
          _settings.setCloudSyncEnabled(false);
          await onDeviceBlocked?.call();
          break;
        case 'unblock':
          _deviceBlocked = false;
          _settings.setCloudSyncEnabled(true);
          break;
        case 'show_update':
          await onUpdateAvailable?.call(payload);
          break;
        case 'wipe_data':
          await _executeRemoteWipe(removeAppHint: payload['removeAppHint'] == true);
          break;
        case 'restore':
          _deviceBlocked = false;
          _settings.setCloudSyncEnabled(true);
          break;
        default:
          break;
      }
      await _client?.ackDeviceCommand(id, status: 'acked', result: 'ok');
    } catch (e) {
      Logger.error('remote command $type failed: $e');
      try {
        await _client?.ackDeviceCommand(id, status: 'failed', result: e.toString());
      } catch (_) {}
    }
  }

  Future<void> _executeRemoteWipe({bool removeAppHint = false}) async {
    try {
      await DatabaseHelper().wipeAllBusinessData();
    } catch (e) {
      Logger.error('wipe tables: $e');
    }
    await _settings.clearCloudSession();
    _settings.setCloudSyncEnabled(false);
    _client = null;
    // Do not set _deviceBlocked: after admin Restores, user can turn sync
    // back on and re-download. Server rejects register while status=wiped.
    _deviceBlocked = false;
    await SyncOutbox.instance.setMeta('pull_cursor', '0');
    await SyncOutbox.instance.setMeta('full_domain_snapshot_v1', '0');
    await SyncOutbox.instance.setMeta('users_seed_v1', '0');
    await SyncOutbox.instance.setMeta('users_pull_fix_v1', '0');
    try {
      await onRemoteWipeCompleted?.call();
    } catch (_) {}
    if (removeAppHint) {
      // Soft hint only - OS uninstall cannot be forced without MDM.
      await onUpdateAvailable?.call({
        'title': 'Device wiped',
        'notes':
            'All shop data was cleared by admin. Ask admin to Restore this device in Device Security, then turn Live Sync back on.',
        'forceUpdate': false,
      });
    }
  }

  // --- Admin security console helpers ---
  Future<List<Map<String, dynamic>>> adminListDevices() async {
    await ensureCloudAuthenticated();
    final res = await _client!.listDevices();
    return ((res['devices'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> adminSendCommand(String deviceId, String command, {Map<String, dynamic>? payload}) async {
    await ensureCloudAuthenticated();
    await _client!.sendDeviceCommand(deviceId, command, payload: payload);
  }

  Future<void> adminSetDeviceStatus(String deviceId, String status) async {
    await ensureCloudAuthenticated();
    await _client!.updateDevice(deviceId, status: status);
  }

  /// Allow a wiped/blocked device to sync again.
  Future<void> adminRestoreDevice(String deviceId) async {
    await adminSetDeviceStatus(deviceId, 'active');
  }

  Future<void> adminRenameDevice(String deviceId, String label) async {
    await ensureCloudAuthenticated();
    await _client!.updateDevice(deviceId, label: label);
  }

  Future<Map<String, dynamic>> adminPublishRelease({
    required String version,
    String platform = 'all',
    String? title,
    String? notes,
    String? downloadUrl,
    bool forceUpdate = false,
  }) async {
    await ensureCloudAuthenticated();
    return _client!.publishRelease(
      version: version,
      platform: platform,
      title: title,
      notes: notes,
      downloadUrl: downloadUrl,
      forceUpdate: forceUpdate,
    );
  }

  Future<void> forceFullResync() async {
    await SyncOutbox.instance.setMeta('pull_cursor', '0');
    await _settings.setSyncCursor(0);
    try {
      await _client?.forceResync();
    } catch (_) {}
    await syncNow(forceSnapshotIfEmpty: true);
  }

  Future<String> triggerCloudDbBackup() async {
    _client ??= SyncApiClient(
      baseUrl: _settings.cloudApiUrl.trim(),
      accessToken: _settings.cloudAccessToken,
      refreshToken: _settings.cloudRefreshToken,
    );
    final res = await _client!.adminBackup();
    return 'Backup: ${res['file'] ?? res} (${res['method'] ?? 'ok'})';
  }

  /// Push every local POS user once so roles/accounts reach other devices.
  /// New/edited users still go through SyncHooks; this covers pre-sync accounts.
  Future<void> _seedLocalUsersToOutbox() async {
    final done = await SyncOutbox.instance.getMeta('users_seed_v1');
    if (done == '1') return;
    try {
      final db = await DatabaseHelper().database;
      final rows = await db.query('users');
      for (final r in rows) {
        final id = (r['id'] ?? '').toString();
        final username = (r['username'] ?? '').toString().trim();
        if (id.isEmpty || username.isEmpty) continue;
        if (id == 'admin-seed-0001') continue;
        await SyncHooks.upsert('users', id, {
          'id': id,
          'username': username,
          'password': r['password'],
          'role': r['role'] ?? 'cashier',
          'name': r['name'] ?? '',
          'phoneNumber': r['phoneNumber'] ?? '',
          'idNumber': r['idNumber'] ?? '',
          'isHidden': r['isHidden'] ?? 0,
          'lastLogin': r['lastLogin'],
          'activityLog': r['activityLog'],
        });
      }
      await SyncOutbox.instance.setMeta('users_seed_v1', '1');
    } catch (e) {
      Logger.error('seedLocalUsersToOutbox: $e');
    }
  }

  /// Older builds skipped cloud users without a plain password. Re-apply once.
  Future<void> _repairUsersFromSnapshot() async {
    final done = await SyncOutbox.instance.getMeta('users_pull_fix_v1');
    if (done == '1') return;
    try {
      final snap = await _client!.snapshot(entities: ['users']);
      final data = Map<String, dynamic>.from(snap['data'] as Map? ?? {});
      final rows = (data['users'] as List?) ?? [];
      final db = await DatabaseHelper().database;
      for (final row in rows) {
        await _upsertLocal(db, 'users', Map<String, dynamic>.from(row as Map));
      }
      await SyncOutbox.instance.setMeta('users_pull_fix_v1', '1');
    } catch (e) {
      Logger.error('repairUsersFromSnapshot: $e');
    }
  }

  Future<void> _pushOutbox() async {
    final pending = await SyncOutbox.instance.pending(limit: 200);
    if (pending.isEmpty) return;

    final changes = <Map<String, dynamic>>[];
    for (final p in pending) {
      var payload = Map<String, dynamic>.from(p['payload'] as Map? ?? {});
      if (p['entityType'] == 'products' && p['operation'] != 'delete') {
        payload = await _uploadProductImagesInPayload(payload);
      }
      changes.add({
        'entityType': p['entityType'],
        'entityId': p['entityId'],
        'operation': p['operation'],
        'payload': payload,
        'rowVersion': p['rowVersion'],
        'deviceId': _settings.deviceId,
        'updatedAt': p['updatedAt'],
      });
    }

    final result = await _client!.push(changes);
    final acked = (result['acked'] as List?)?.map((e) => e.toString()).toSet() ?? {};
    final rejected = (result['rejected'] as List?) ?? [];
    final syncedIds = <String>[];
    for (final p in pending) {
      final key = '${p['entityType']}:${p['entityId']}';
      if (acked.contains(key)) {
        syncedIds.add(p['outboxId'] as String);
      }
    }
    await SyncOutbox.instance.markSynced(syncedIds);

    if (rejected.isNotEmpty) {
      final reasons = <String>[];
      for (final raw in rejected) {
        final r = Map<String, dynamic>.from(raw as Map);
        final entityId = r['entityId']?.toString() ?? '';
        final reason = r['reason']?.toString() ?? 'rejected';
        reasons.add('$entityId: $reason');
        for (final p in pending) {
          if (p['entityId'] == entityId) {
            await SyncOutbox.instance.markError(p['outboxId'] as String, reason);
          }
        }
      }
      Logger.error('SyncEngine push rejected: ${reasons.join('; ')}');
      _lastError = 'Push rejected: ${reasons.first}';
    }
  }

  Future<int> _pullSince(int since) async {
    var cursor = since;
    var hasMore = true;
    final localDevice = _settings.deviceId;
    while (hasMore) {
      final page = await _client!.pull(since: cursor, limit: 500);
      final changes = (page['changes'] as List?) ?? [];
      for (final raw in changes) {
        final c = Map<String, dynamic>.from(raw as Map);
        final entityType = c['entityType'] as String? ?? '';
        if (entityType == 'system') {
          if ((c['payload'] is Map) && (c['payload'] as Map)['force'] == true) {
            await SyncOutbox.instance.setMeta('pull_cursor', '0');
          }
          continue;
        }
        // Skip echo of our own pushed changes (prevents duplicate invoice lines).
        final remoteDevice = c['deviceId']?.toString();
        if (localDevice != null &&
            localDevice.isNotEmpty &&
            remoteDevice != null &&
            remoteDevice == localDevice) {
          continue;
        }
        await _applyRemoteChange(c);
      }
      cursor = (page['nextCursor'] as num?)?.toInt() ?? cursor;
      hasMore = page['hasMore'] == true && changes.isNotEmpty;
    }
    return cursor;
  }

  Future<int> _applySnapshot({required bool preferCoreOnly}) async {
    // Full domain by default - core-only kept for rare low-bandwidth recovery.
    final entities = preferCoreOnly
        ? ['users', 'categories', 'products', 'suppliers', 'locations', 'counters']
        : null;
    final snap = await _client!.snapshot(entities: entities);
    final data = Map<String, dynamic>.from(snap['data'] as Map? ?? {});
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (final entry in data.entries) {
        final rows = (entry.value as List?) ?? [];
        for (final row in rows) {
          await _upsertLocal(txn, entry.key, Map<String, dynamic>.from(row as Map));
        }
      }
    });
    await _recomputeLocalProductStock();
    await _downloadMissingProductImages();
    return (snap['cursor'] as num?)?.toInt() ?? 0;
  }

  Future<void> _applyRemoteChange(Map<String, dynamic> change) async {
    final entityType = change['entityType'] as String? ?? '';
    final entityId = change['entityId'] as String? ?? '';
    final operation = change['operation'] as String? ?? 'upsert';
    final payload = Map<String, dynamic>.from(change['payload'] as Map? ?? {});
    payload['id'] = entityId;

    final db = await DatabaseHelper().database;
    if (operation == 'delete') {
      await _softDeleteLocal(db, entityType, entityId);
      return;
    }
    await _upsertLocal(db, entityType, payload);
  }

  Future<void> _softDeleteLocal(Database db, String entityType, String id) async {
    final table = _localTable(entityType);
    if (table == null) return;
    // Local SQLite may not have deleted_at - physical delete for tombstones
    if (table == 'stock_balances') return;
    if (table == 'counters') {
      await db.delete('counters', where: 'key = ?', whereArgs: [id]);
      return;
    }
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> _upsertLocal(
    DatabaseExecutor db,
    String entityType,
    Map<String, dynamic> serverRow,
  ) async {
    final table = _localTable(entityType);
    if (table == null) return;
    final local = _toLocalMap(entityType, serverRow);
    if (local.isEmpty) return;

    if (table == 'stock_balances') {
      await db.insert(
        'stock_balances',
        local,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }

    // Local POS login uses plain-text passwords. Cloud may only have bcrypt
    // (password_hash) - still upsert profile/role so users sync across devices.
    if (table == 'users') {
      final username = (local['username'] ?? '').toString().trim();
      final incomingId = (local['id'] ?? '').toString();
      if (username.isEmpty || incomingId.isEmpty) return;

      // Cloud API seed account is for JWT login only - never mirror into POS users.
      if (incomingId == 'admin-seed-0001') return;

      final incomingPw = (local['password'] ?? '').toString();
      final usablePassword =
          (incomingPw.isNotEmpty && !incomingPw.startsWith(r'$2')) ? incomingPw : '';

      final byUsername = await db.query(
        'users',
        where: 'username = ?',
        whereArgs: [username],
        limit: 1,
      );
      if (byUsername.isNotEmpty) {
        final existing = Map<String, dynamic>.from(byUsername.first);
        final existingPw = (existing['password'] ?? '').toString();
        final sameRecord = incomingId == existing['id']?.toString();
        final merged = <String, dynamic>{
          ...existing,
          'role': local['role'] ?? existing['role'],
          'name': ((local['name'] as String?)?.isNotEmpty ?? false)
              ? local['name']
              : existing['name'],
          'phoneNumber': ((local['phoneNumber'] as String?)?.isNotEmpty ?? false)
              ? local['phoneNumber']
              : (existing['phoneNumber'] ?? ''),
          'idNumber': ((local['idNumber'] as String?)?.isNotEmpty ?? false)
              ? local['idNumber']
              : (existing['idNumber'] ?? ''),
          // Keep local visibility when colliding with a different remote id (e.g. cloud seed).
          'isHidden': sameRecord
              ? (local['isHidden'] ?? existing['isHidden'] ?? 0)
              : (existing['isHidden'] ?? 0),
          'lastLogin': local['lastLogin'] ?? existing['lastLogin'],
          'activityLog': local['activityLog'] ?? existing['activityLog'],
          'password': usablePassword.isNotEmpty ? usablePassword : existingPw,
        };
        merged.remove('id');
        await db.update('users', merged, where: 'id = ?', whereArgs: [existing['id']]);
        if (incomingId != existing['id']) {
          await db.delete('users', where: 'id = ?', whereArgs: [incomingId]);
        }
        return;
      }

      local['password'] = usablePassword;
      // Fall through to insert even when password is empty (role still syncs;
      // password arrives later via pull payload or a local reset).
    }

    if (table == 'counters') {
      final key = (local['key'] ?? serverRow['key'] ?? serverRow['id'] ?? '').toString();
      final incoming = (local['value'] as num?)?.toInt() ?? 0;
      if (key.isEmpty) return;
      final existing = await db.query('counters', where: 'key = ?', whereArgs: [key]);
      final current = existing.isEmpty ? 0 : ((existing.first['value'] as int?) ?? 0);
      final next = incoming > current ? incoming : current;
      await db.insert(
        'counters',
        {'key': key, 'value': next},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }

    if (table == 'sale_invoice_items' ||
        table == 'purchase_invoice_items' ||
        table == 'return_invoice_items') {
      final remoteId = (serverRow['id'] ?? local['id'] ?? '').toString();
      final copy = Map<String, dynamic>.from(local)..remove('id');
      if (remoteId.isNotEmpty) copy['remoteId'] = remoteId;

      if (remoteId.isNotEmpty) {
        final existing = await db.query(
          table,
          columns: ['id'],
          where: 'remoteId = ?',
          whereArgs: [remoteId],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          await db.update(
            table,
            copy,
            where: 'remoteId = ?',
            whereArgs: [remoteId],
          );
          return;
        }
      }

      final parentKey = table == 'return_invoice_items' ? 'returnInvoiceId' : 'invoiceId';
      if (copy[parentKey] == null) return;
      await db.insert(table, copy);
      return;
    }

    await db.insert(table, local, conflictAlgorithm: ConflictAlgorithm.replace);
    await _hydrateInventoryLines(db, entityType, local, serverRow);
  }

  Future<void> _hydrateInventoryLines(
    DatabaseExecutor db,
    String entityType,
    Map<String, dynamic> local,
    Map<String, dynamic> serverRow,
  ) async {
    final parentId = (local['id'] ?? serverRow['id'] ?? '').toString();
    if (parentId.isEmpty) return;

    dynamic raw = serverRow['lines_json'] ??
        serverRow['linesJson'] ??
        local['linesJson'] ??
        local['lines_json'];
    if (raw == null) return;
    List<dynamic> lines;
    try {
      if (raw is String) {
        if (raw.trim().isEmpty) return;
        lines = jsonDecode(raw) as List<dynamic>;
      } else if (raw is List) {
        lines = raw;
      } else {
        return;
      }
    } catch (_) {
      return;
    }

    Future<void> replaceLines(String lineTable, String parentCol, List<String> keepCols) async {
      await db.delete(lineTable, where: '$parentCol = ?', whereArgs: [parentId]);
      for (final item in lines) {
        if (item is! Map) continue;
        final m = <String, dynamic>{};
        for (final e in item.entries) {
          final k = e.key.toString();
          // snake_case → camelCase for local SQLite
          final cam = k.contains('_')
              ? k.split('_').first +
                  k
                      .split('_')
                      .skip(1)
                      .map((s) => s.isEmpty ? '' : '${s[0].toUpperCase()}${s.substring(1)}')
                      .join()
              : k;
          if (keepCols.contains(cam) || cam == parentCol) {
            m[cam] = e.value;
          }
        }
        m[parentCol] = parentId;
        m.remove('id'); // local line PKs are AUTOINCREMENT
        if (m['productId'] == null) continue;
        await db.insert(lineTable, m);
      }
    }

    switch (entityType) {
      case 'stock_transfers':
        await replaceLines('stock_transfer_lines', 'transferId', const ['productId', 'qty']);
        break;
      case 'stock_adjustments':
        await replaceLines('stock_adjustment_lines', 'adjustmentId', const ['productId', 'qtyChange']);
        break;
      case 'stock_counts':
        await replaceLines('stock_count_lines', 'countId', const [
          'productId',
          'systemQty',
          'countedQty',
          'variance',
          'varianceValue',
          'matchStatus',
          'note',
          'countedBy',
          'countedAt',
        ]);
        break;
      case 'supplier_returns':
        await replaceLines('supplier_return_lines', 'returnId', const [
          'productId',
          'qty',
          'unitCost',
          'lotId',
        ]);
        break;
    }
  }

  /// Keep products.stock aligned with ledger balances after remote sync.
  Future<void> _recomputeLocalProductStock() async {
    try {
      final db = await DatabaseHelper().database;
      await db.execute('''
        UPDATE products SET stock = COALESCE((
          SELECT SUM(sb.qty) FROM stock_balances sb
          WHERE sb.productId = products.id
        ), 0)
      ''');
    } catch (e) {
      Logger.error('recomputeLocalProductStock: $e');
    }
  }

  Future<Map<String, dynamic>> _uploadProductImagesInPayload(
    Map<String, dynamic> payload,
  ) async {
    if (_client == null) return payload;
    final out = Map<String, dynamic>.from(payload);
    Future<String?> uploadOne(String? ref) async {
      if (ref == null || ref.trim().isEmpty) return ref;
      final value = ref.trim();
      if (value.startsWith('http://') || value.startsWith('https://')) {
        return p.basename(Uri.parse(value).path);
      }
      final local = await AppPaths.resolveImage(value);
      if (local == null || !File(local).existsSync()) return p.basename(value);
      try {
        final res = await _client!.uploadImage(File(local));
        return (res['path'] ?? res['url'] ?? p.basename(value)).toString().split('/').last;
      } catch (e) {
        Logger.error('image upload failed: $e');
        return p.basename(value);
      }
    }

    if (out['imagePath'] != null) {
      out['imagePath'] = await uploadOne(out['imagePath']?.toString());
    }
    final imagesJson = out['imagesJson']?.toString();
    if (imagesJson != null && imagesJson.trim().isNotEmpty) {
      final parts = imagesJson.split('|').map((s) => s.trim()).where((s) => s.isNotEmpty);
      final uploaded = <String>[];
      for (final part in parts) {
        final name = await uploadOne(part);
        if (name != null && name.isNotEmpty) uploaded.add(name);
      }
      out['imagesJson'] = uploaded.join('|');
      if (uploaded.isNotEmpty) out['imagePath'] = uploaded.first;
    }
    return out;
  }

  Future<void> _downloadMissingProductImages() async {
    if (_client == null) return;
    try {
      final db = await DatabaseHelper().database;
      final rows = await db.query('products', columns: ['id', 'imagePath', 'imagesJson']);
      final dir = await AppPaths.productImagesDir();
      final base = SettingsProvider.normalizeCloudApiUrl(_settings.cloudApiUrl);

      Future<void> ensureFile(String name) async {
        final safe = p.basename(name);
        if (safe.isEmpty) return;
        final dest = File(p.join(dir, safe));
        if (await dest.exists()) return;
        try {
          final res = await http.get(Uri.parse('$base/images/$safe'));
          if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
            await dest.writeAsBytes(res.bodyBytes);
          }
        } catch (e) {
          Logger.error('image download $safe: $e');
        }
      }

      for (final row in rows) {
        final single = row['imagePath']?.toString();
        if (single != null && single.isNotEmpty) await ensureFile(single);
        final multi = row['imagesJson']?.toString();
        if (multi != null && multi.isNotEmpty) {
          for (final part in multi.split('|')) {
            if (part.trim().isNotEmpty) await ensureFile(part.trim());
          }
        }
      }
    } catch (e) {
      Logger.error('downloadMissingProductImages: $e');
    }
  }

  String? _localTable(String entityType) {
    const map = {
      'users': 'users',
      'categories': 'categories',
      'products': 'products',
      'suppliers': 'suppliers',
      'customers': 'customers',
      'debt_transactions': 'debt_transactions',
      'sale_invoices': 'sale_invoices',
      'sale_invoice_items': 'sale_invoice_items',
      'purchase_invoices': 'purchase_invoices',
      'purchase_invoice_items': 'purchase_invoice_items',
      'return_invoices': 'return_invoices',
      'return_invoice_items': 'return_invoice_items',
      'expenditures': 'expenditures',
      'bank_accounts': 'bank_accounts',
      'bank_transactions': 'bank_transactions',
      'locations': 'locations',
      'stock_balances': 'stock_balances',
      'stock_movements': 'stock_movements',
      'stock_lots': 'stock_lots',
      'stock_reservations': 'stock_reservations',
      'stock_transfers': 'stock_transfers',
      'stock_adjustments': 'stock_adjustments',
      'stock_counts': 'stock_counts',
      'supplier_returns': 'supplier_returns',
      'deliveries': 'deliveries',
      'counters': 'counters',
    };
    return map[entityType];
  }

  Map<String, dynamic> _toLocalMap(String entityType, Map<String, dynamic> row) {
    // Convert snake_case server columns → camelCase / local SQLite columns
    String cam(String s) {
      final parts = s.split('_');
      if (parts.length == 1) return s;
      return parts.first + parts.skip(1).map((p) => p.isEmpty ? '' : '${p[0].toUpperCase()}${p.substring(1)}').join();
    }

    final converted = <String, dynamic>{};
    for (final e in row.entries) {
      if (e.key == 'password_hash') {
        // Keep password column as hash for cloud-synced users (local login still compares string)
        converted['password'] = e.value;
        continue;
      }
      // Nest multi-tenant column — local SQLite is single-shop (boundSellerId in settings).
      if (e.key == 'deleted_at' ||
          e.key == 'row_version' ||
          e.key == 'device_id' ||
          e.key == 'updated_at' ||
          e.key == 'seller_id') {
        continue;
      }
      converted[cam(e.key)] = e.value is bool ? ((e.value as bool) ? 1 : 0) : e.value;
    }
    converted.remove('sellerId');

    // Entity-specific fixes
    switch (entityType) {
      case 'users':
        // Cloud API stores bcrypt in password_hash - never treat that as the local POS password.
        final password = (converted['password'] ?? '').toString();
        return <String, dynamic>{
          'id': converted['id'],
          'username': converted['username'],
          'password': password.startsWith(r'$2') ? '' : password,
          'role': converted['role'] ?? 'cashier',
          'name': (converted['name'] ?? '').toString(),
          'phoneNumber': (converted['phoneNumber'] ?? '').toString(),
          'idNumber': (converted['idNumber'] ?? '').toString(),
          'isHidden': converted['isHidden'] ?? 0,
          'lastLogin': converted['lastLogin'],
          'activityLog': converted['activityLog'],
        };
      case 'categories':
        return <String, dynamic>{
          'id': converted['id'],
          'name': converted['name'],
          'iconCodePoint': converted['iconCodePoint'],
          'colorValue': converted['colorValue'],
          'description': converted['description'],
          'orderIndex': converted['orderIndex'] ?? 0,
        };
      case 'products':
        return <String, dynamic>{
          'id': converted['id'],
          'barcode': converted['barcode'],
          'name': converted['name'],
          'categoryId': converted['categoryId'],
          'categoryName': converted['categoryName'],
          'summary': converted['summary'],
          'size': converted['size'],
          'stock': converted['stock'] ?? 0,
          'currentWac': converted['currentWac'] ?? 0,
          'price': converted['price'] ?? 0,
          'wholesalePrice': converted['wholesalePrice'] ?? 0,
          'wholesalerPrice': converted['wholesalerPrice'] ?? 0,
          'imagePath': converted['imagePath'],
          'imagesJson': converted['imagesJson'],
          'lowStockThreshold': converted['lowStockThreshold'] ?? 5,
          'unitsPerPack': converted['unitsPerPack'] ?? 1,
          'trackLots': converted['trackLots'] ?? 0,
          'reorderPoint': converted['reorderPoint'],
          'reorderQty': converted['reorderQty'],
        };
      case 'sale_invoices':
        return <String, dynamic>{
          'id': converted['id'],
          'customerId': converted['customerId'],
          'customerName': converted['customerName'],
          'paymentMethod': converted['paymentMethod'],
          'totalAmount': converted['totalAmount'] ?? 0,
          'totalAmountUsd': converted['totalAmountUsd'] ?? 0,
          'totalAmountIqd': converted['totalAmountIqd'] ?? converted['totalAmount'] ?? 0,
          'discount': converted['discount'] ?? 0,
          'discountUsd': converted['discountUsd'] ?? 0,
          'discountIqd': converted['discountIqd'] ?? converted['discount'] ?? 0,
          'amountPaid': converted['amountPaid'] ?? 0,
          'amountPaidUsd': converted['amountPaidUsd'] ?? 0,
          'amountPaidIqd': converted['amountPaidIqd'] ?? converted['amountPaid'] ?? 0,
          'changeDue': converted['changeDue'] ?? 0,
          'changeDueUsd': converted['changeDueUsd'] ?? 0,
          'changeDueIqd': converted['changeDueIqd'] ?? converted['changeDue'] ?? 0,
          'date': converted['date']?.toString(),
          'userId': converted['userId'],
          'status': converted['status'],
          'accountantNotes': converted['accountantNotes'],
        };
      case 'sale_invoice_items':
      case 'purchase_invoice_items':
      case 'return_invoice_items':
        converted.removeWhere((k, v) => v is Map || v is List);
        return converted;
      case 'debt_transactions':
        return <String, dynamic>{
          'id': converted['id'],
          'customerId': converted['customerId'],
          'description': converted['description'],
          'amount': converted['amount'] ?? converted['amountIqd'],
          'amountIqd': converted['amountIqd'] ?? converted['amount'],
          'amountUsd': converted['amountUsd'],
          'exchangeRate': converted['exchangeRate'],
          'type': converted['type'],
          'date': converted['date']?.toString(),
        };
      case 'stock_movements':
        return <String, dynamic>{
          'id': converted['id'],
          'productId': converted['productId'],
          'locationId': converted['locationId'],
          'toLocationId': converted['toLocationId'],
          'lotId': converted['lotId'],
          'qty': converted['qty'] ?? 0,
          'type': converted['type'],
          'refType': converted['refType'],
          'refId': converted['refId'],
          'userId': converted['userId'],
          'note': converted['note'],
          'createdAt': converted['createdAt']?.toString() ?? DateTime.now().toIso8601String(),
          'unitCost': converted['unitCost'] ?? 0,
        };
      case 'stock_balances':
        return <String, dynamic>{
          'productId': converted['productId'],
          'locationId': converted['locationId'],
          'qty': converted['qty'] ?? 0,
          'updatedAt': converted['updatedAt']?.toString() ?? DateTime.now().toIso8601String(),
        };
      case 'locations':
        return <String, dynamic>{
          'id': converted['id'],
          'name': converted['name'] ?? '',
          'code': converted['code'] ?? '',
          'type': converted['type'] ?? 'store',
          'isSellable': converted['isSellable'] ?? 1,
          'isActive': converted['isActive'] ?? 1,
          'isDefaultSale': converted['isDefaultSale'] ?? 0,
          'sortOrder': converted['sortOrder'] ?? 0,
        };
      case 'counters':
        return <String, dynamic>{
          'key': converted['key'] ?? converted['id'],
          'value': converted['value'] ?? 0,
        };
      case 'deliveries':
        return <String, dynamic>{
          'id': converted['id'],
          'customerName': converted['customerName'],
          'address': converted['address'],
          'phone': converted['phone'],
          'status': converted['status'],
          'deliveredDate': converted['deliveredDate']?.toString(),
          'itemsJson': converted['itemsJson'] ??
              (converted['items'] != null ? jsonEncode(converted['items']) : '[]'),
          'deliveryFee': converted['deliveryFee'] ?? 0,
          'subtotal': converted['subtotal'] ?? 0,
          'discount': converted['discount'] ?? 0,
          'total': converted['total'] ?? 0,
          'saleInvoiceId': converted['saleInvoiceId'],
        };
      default:
        // Pass through converted keys for invoice/customer/bank/inventory tables
        converted.removeWhere((k, v) => v is Map || v is List);
        return converted;
    }
  }
}
