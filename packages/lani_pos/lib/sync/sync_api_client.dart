import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../providers/settings_provider.dart';
import 'pos_distribution.dart';

/// HTTP client for the NestJS tunnel API.
class SyncApiClient {
  SyncApiClient({
    required this.baseUrl,
    this.accessToken,
    this.refreshToken,
    this.onTokensUpdated,
    http.Client? client,
  }) : _client = client ?? http.Client();

  String baseUrl;
  String? accessToken;
  String? refreshToken;
  final Future<void> Function(String? access, String? refresh)? onTokensUpdated;
  final http.Client _client;

  Uri _uri(String path, [Map<String, String>? query]) {
    // Always normalize so missing https:// or leftover /health never breaks Uri.parse.
    final root = SettingsProvider.normalizeCloudApiUrl(baseUrl);
    baseUrl = root;
    final p = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$root$p').replace(queryParameters: query);
  }

  /// Identity headers for api.lanicenter.com/api/pos proxy (see server posProxy).
  /// Do not put Content-Type here — Nest returns 400 on GET /health if JSON
  /// Content-Type is set with an empty body.
  static const Map<String, String> posClientHeaders = {
    'Accept': 'application/json',
    'X-Client': 'LaniCenter-POS',
    'User-Agent': 'LaniCenter-POS',
  };

  String? _distributionTicket;

  Map<String, String> get _jsonHeaders => {
        ...posClientHeaders,
        if (Platform.isAndroid) 'X-Platform': 'android',
        if (_distributionTicket != null && _distributionTicket!.isNotEmpty)
          'X-Distribution': _distributionTicket!,
        'Content-Type': 'application/json',
      };

  Map<String, String> get _authHeaders => {
        ..._jsonHeaders,
        if (accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      };

  Future<void> _ensureDistribution() async {
    if (!Platform.isAndroid) return;
    if (_distributionTicket != null && _distributionTicket!.isNotEmpty) return;
    _distributionTicket = await posDistributionTicket(baseUrl);
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    await _ensureDistribution();
    final res = await _client.post(
      _uri('/auth/login'),
      headers: _jsonHeaders,
      body: jsonEncode({'username': username, 'password': password}),
    );
    final body = _decode(res);
    accessToken = body['accessToken'] as String?;
    refreshToken = body['refreshToken'] as String?;
    await onTokensUpdated?.call(accessToken, refreshToken);
    return body;
  }

  Future<void> refreshAccessToken() async {
    if (refreshToken == null || refreshToken!.isEmpty) {
      throw StateError('No refresh token');
    }
    final res = await _client.post(
      _uri('/auth/refresh'),
      headers: _jsonHeaders,
      body: jsonEncode({'refreshToken': refreshToken}),
    );
    final body = _decode(res);
    accessToken = body['accessToken'] as String?;
    await onTokensUpdated?.call(accessToken, refreshToken);
  }

  Future<Map<String, dynamic>> health() async {
    await _ensureDistribution();
    final res = await _client
        .get(_uri('/health'), headers: posClientHeaders)
        .timeout(const Duration(seconds: 8));
    return _decode(res);
  }

  Future<Map<String, dynamic>> registerDevice({
    required String deviceId,
    String? name,
    String? platform,
    String? appVersion,
    String? label,
    int? pendingOutbox,
    String? lastError,
    int? syncCursor,
    bool syncedOk = false,
  }) async {
    final res = await _authed(
      () => _client.post(
        _uri('/devices/register'),
        headers: _authHeaders,
        body: jsonEncode({
          'id': deviceId,
          'name': name,
          'platform': platform ?? Platform.operatingSystem,
          'appVersion': appVersion,
          'label': label,
          'pendingOutbox': pendingOutbox,
          'lastError': lastError,
          'syncCursor': syncCursor,
          'syncedOk': syncedOk,
        }),
      ),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> listDevices() async {
    final res = await _authed(() => _client.get(_uri('/devices'), headers: _authHeaders));
    return _decode(res);
  }

  Future<Map<String, dynamic>> updateDevice(
    String deviceId, {
    String? label,
    String? status,
  }) async {
    final res = await _authed(
      () => _client.post(
        _uri('/devices/$deviceId/update'),
        headers: _authHeaders,
        body: jsonEncode({
          if (label != null) 'label': label,
          if (status != null) 'status': status,
        }),
      ),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> sendDeviceCommand(
    String deviceId,
    String command, {
    Map<String, dynamic>? payload,
  }) async {
    final res = await _authed(
      () => _client.post(
        _uri('/devices/$deviceId/commands'),
        headers: _authHeaders,
        body: jsonEncode({
          'command': command,
          if (payload != null) 'payload': payload,
        }),
      ),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> ackDeviceCommand(
    String commandId, {
    String status = 'acked',
    String? result,
  }) async {
    final res = await _authed(
      () => _client.post(
        _uri('/devices/commands/$commandId/ack'),
        headers: _authHeaders,
        body: jsonEncode({'status': status, 'result': result}),
      ),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> listReleases() async {
    final res = await _authed(() => _client.get(_uri('/devices/releases'), headers: _authHeaders));
    return _decode(res);
  }

  Future<Map<String, dynamic>> publishRelease({
    required String version,
    String platform = 'all',
    String? title,
    String? notes,
    String? downloadUrl,
    bool forceUpdate = false,
    bool notifyAllDevices = true,
  }) async {
    final res = await _authed(
      () => _client.post(
        _uri('/devices/releases'),
        headers: _authHeaders,
        body: jsonEncode({
          'version': version,
          'platform': platform,
          'title': title,
          'notes': notes,
          'downloadUrl': downloadUrl,
          'forceUpdate': forceUpdate,
          'notifyAllDevices': notifyAllDevices,
        }),
      ),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> push(List<Map<String, dynamic>> changes) async {
    final res = await _authed(
      () => _client.post(
        _uri('/sync/push'),
        headers: _authHeaders,
        body: jsonEncode({'changes': changes}),
      ),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> pull({required int since, int limit = 500}) async {
    final res = await _authed(
      () => _client.get(
        _uri('/sync/pull', {'since': '$since', 'limit': '$limit'}),
        headers: _authHeaders,
      ),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> snapshot({List<String>? entities}) async {
    final query = <String, String>{};
    if (entities != null && entities.isNotEmpty) {
      query['entities'] = entities.join(',');
    }
    final res = await _authed(
      () => _client.get(_uri('/sync/snapshot', query.isEmpty ? null : query), headers: _authHeaders),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> forceResync() async {
    final res = await _authed(
      () => _client.post(_uri('/sync/force-resync-token'), headers: _authHeaders),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> adminBackup() async {
    final res = await _authed(
      () => _client.post(_uri('/admin/backup'), headers: _authHeaders),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> uploadImage(File file) async {
    await _ensureDistribution();
    Future<http.StreamedResponse> send() async {
      final req = http.MultipartRequest('POST', _uri('/images/upload'));
      req.headers['Accept'] = 'application/json';
      req.headers['X-Client'] = 'LaniCenter-POS';
      req.headers['User-Agent'] = 'LaniCenter-POS';
      if (Platform.isAndroid) req.headers['X-Platform'] = 'android';
      if (_distributionTicket != null && _distributionTicket!.isNotEmpty) {
        req.headers['X-Distribution'] = _distributionTicket!;
      }
      if (accessToken != null) {
        req.headers['Authorization'] = 'Bearer $accessToken';
      }
      req.files.add(await http.MultipartFile.fromPath('file', file.path));
      return _client.send(req);
    }

    var streamed = await send();
    if (streamed.statusCode == 401 && refreshToken != null) {
      await refreshAccessToken();
      streamed = await send();
    }
    final res = await http.Response.fromStream(streamed);
    return _decode(res);
  }

  Future<http.Response> _authed(Future<http.Response> Function() call) async {
    await _ensureDistribution();
    var res = await call();
    if (res.statusCode == 401 && refreshToken != null) {
      await refreshAccessToken();
      res = await call();
    }
    return res;
  }

  Map<String, dynamic> _decode(http.Response res) {
    final raw = res.body.isEmpty ? '{}' : res.body;
    final decoded = jsonDecode(raw);
    if (res.statusCode >= 400) {
      final msg = decoded is Map ? (decoded['message'] ?? raw) : raw;
      throw HttpException('API ${res.statusCode}: $msg', uri: res.request?.url);
    }
    if (decoded is Map<String, dynamic>) return decoded;
    return {'data': decoded};
  }

  static String newDeviceId() => const Uuid().v4();
}
