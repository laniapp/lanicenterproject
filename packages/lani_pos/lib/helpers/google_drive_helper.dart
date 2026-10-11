// lib/helpers/google_drive_helper.dart
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../helpers/database_helper.dart';
import '../helpers/backup_package_helper.dart';
import '../helpers/platform_capabilities.dart';

class GoogleDriveHelper {
  /// Web OAuth client (desktop consent + mobile browser fallback).
  /// Prefer renaming the Google Cloud consent app to "Lani POS".
  static const _clientIdString =
      '197905611697-f3tock7n4et6n5t2em10bbalhcpr4lkb.apps.googleusercontent.com';
  static const _clientSecret = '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';
  static final _clientId = ClientId(_clientIdString, _clientSecret);

  /// Reverse-DNS scheme Google expects for installed-app OAuth redirects.
  static const _oauthCallbackScheme =
      'com.googleusercontent.apps.197905611697-f3tock7n4et6n5t2em10bbalhcpr4lkb';
  static const _oauthRedirectUri = '$_oauthCallbackScheme:/';

  /// Visible Drive folder + backup file names (Lani POS branding).
  static const driveFolderName = 'Lani POS';
  /// Zip = database + product_images (phone ↔ PC photos).
  static const backupFileName = 'Lani_POS_Backup.zip';
  static const phoneBridgeFileName = 'Lani_POS_Bridge_phone.zip';
  static const pcBridgeFileName = 'Lani_POS_Bridge_pc.zip';

  /// This device publishes under this name (phone ↔ PC never overwrite each other).
  static String get deviceBridgeFileName =>
      PosPlatform.isMobile ? phoneBridgeFileName : pcBridgeFileName;

  /// Prefer the other device's package when importing (safe phone↔PC bridge).
  static String get peerBridgeFileName =>
      PosPlatform.isMobile ? pcBridgeFileName : phoneBridgeFileName;

  /// Ordered remote names for Drive download (no network).
  ///
  /// When [preferPeerBridge] is true (safe product import), peer zip is first
  /// so phone↔PC never fight over the same file.
  static List<String> bridgeDownloadNamePriority({
    required bool preferPeerBridge,
  }) {
    return <String>[
      if (preferPeerBridge) peerBridgeFileName,
      deviceBridgeFileName,
      if (!preferPeerBridge) peerBridgeFileName,
      backupFileName,
    ];
  }

  /// Alternate Lani Drive folder names still accepted when restoring.
  static const _legacyFolderNames = <String>[
    'Lani Center POS',
  ];
  /// No alternate backup filenames — Lani POS names only.
  static const _legacyBackupNames = <String>[];

  /// Full Drive access so PC can read backups created on the phone
  /// (drive.file alone cannot see files created by another OAuth client).
  static final _scopes = <String>[
    drive.DriveApi.driveScope,
    drive.DriveApi.driveAppdataScope,
    'email',
  ];

  /// Bump when OAuth scopes / persistence strategy change so old tokens are cleared.
  static const _authScopeVersion = 3;
  static const _authScopeVersionKey = 'google_drive_scope_version';
  static const _credsKey = 'google_creds';
  static const _signedInKey = 'google_drive_signed_in';
  static const _emailKey = 'google_drive_email';

  AuthClient? _client;
  StreamSubscription<AccessCredentials>? _credSub;
  final ValueNotifier<String?> userEmailNotifier = ValueNotifier(null);
  bool _mobileSignInInitialized = false;
  Future<void>? _initializeFuture;

  /// Test-only override for [isSignedIn] (null = use real [_client]).
  bool? _debugSignedInOverride;

  /// Last human-readable error from [signIn], for UI snackbars.
  String? lastSignInError;

  /// Last human-readable error from download/restore, for UI snackbars.
  String? lastDownloadError;

  /// Remote Drive file name used by the last successful download (for UI feedback).
  String? lastDownloadedRemoteName;

  /// Remote Drive file name used by the last successful upload.
  String? lastUploadedRemoteName;

  GoogleDriveHelper._privateConstructor();
  static final GoogleDriveHelper _instance = GoogleDriveHelper._privateConstructor();
  factory GoogleDriveHelper() => _instance;

  bool get isSignedIn => _debugSignedInOverride ?? _client != null;

  /// Fake Drive signed-in state for unit/widget tests (no OAuth).
  @visibleForTesting
  void debugSetSignedInForTest(bool? signedIn) {
    _debugSignedInOverride = signedIn;
    if (signedIn == true && userEmailNotifier.value == null) {
      userEmailNotifier.value = 'e8-test@example.com';
    }
    if (signedIn != true && userEmailNotifier.value == 'e8-test@example.com') {
      userEmailNotifier.value = null;
    }
  }

  /// One-line phone ↔ PC bridge explanation for Settings.
  static String bridgeWorkflowSummary() {
    return 'This device publishes "$deviceBridgeFileName". '
        'Safe import prefers peer "$peerBridgeFileName" '
        '(same Google account on phone and Windows).';
  }

  Future<void> initialize() {
    return _initializeFuture ??= _doInitialize();
  }

  Future<void> _doInitialize() async {
    final prefs = await SharedPreferences.getInstance();
    final storedEmail = prefs.getString(_emailKey);
    if (storedEmail != null && storedEmail.isNotEmpty) {
      userEmailNotifier.value = storedEmail;
    }

    final storedVersion = prefs.getInt(_authScopeVersionKey) ?? 0;
    if (storedVersion != _authScopeVersion) {
      // Force re-consent after scope / persistence upgrade (need offline refresh tokens).
      await signOut();
      await prefs.setInt(_authScopeVersionKey, _authScopeVersion);
      return;
    }
    if (prefs.getBool(_signedInKey) ?? false) {
      await _silentSignIn();
    }
  }

  Future<bool> signIn() async {
    lastSignInError = null;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        return await _signInMobileWithFallback();
      }
      return await _signInDesktop();
    } catch (e) {
      debugPrint('GoogleDrive: Sign-in failed: $e');
      lastSignInError = _friendlyError(e);
      await signOut();
      return false;
    }
  }

  String _friendlyError(Object e) {
    final text = e.toString();
    if (text.contains('canceled') || text.contains('Account reauth failed')) {
      return 'Google sign-in was cancelled or needs setup. '
          'Add an Android OAuth client in Google Cloud for package '
          'com.lanicenter.pos (and any older client still registered for this SHA-1: '
          '8C:B7:67:A1:3A:0B:A5:3C:64:79:FD:D5:74:4F:ED:E4:7F:81:11:23), '
          'then try again. Browser sign-in will be used as fallback.';
    }
    return text;
  }

  /// Desktop OAuth with offline refresh token so login survives app restarts.
  Future<bool> _signInDesktop() async {
    debugPrint('GoogleDrive: Starting desktop offline sign-in...');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://localhost:${server.port}';
    try {
      final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'response_type': 'code',
        'client_id': _clientIdString,
        'redirect_uri': redirectUri,
        'scope': _scopes.join(' '),
        'access_type': 'offline',
        'prompt': 'consent',
        'include_granted_scopes': 'true',
      });
      debugPrint('GoogleDrive: Opening browser for consent: $authUrl');
      await launchUrl(authUrl, mode: LaunchMode.externalApplication);

      final request = await server.first.timeout(const Duration(minutes: 5));
      final code = request.uri.queryParameters['code'];
      final error = request.uri.queryParameters['error'];
      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType.html
        ..write(
          error != null
              ? '<html><body><h2>Sign-in failed</h2><p>$error</p><p>You can close this window.</p></body></html>'
              : '<html><body><h2>Connected to Lani POS</h2><p>You can close this window and return to the app.</p></body></html>',
        );
      await request.response.close();

      if (error != null) {
        throw Exception('Google sign-in error: $error');
      }
      if (code == null || code.isEmpty) {
        throw Exception('No authorization code returned from Google.');
      }

      final credentials = await _exchangeAuthCode(
        code: code,
        redirectUri: redirectUri,
      );
      if (credentials.refreshToken == null || credentials.refreshToken!.isEmpty) {
        throw Exception(
          'Google did not return a refresh token. Try signing out of Google in the browser, then connect again.',
        );
      }
      final client = autoRefreshingClient(_clientId, credentials, http.Client());
      await _onAuthenticated(client);
      return true;
    } finally {
      await server.close(force: true);
    }
  }

  Future<AccessCredentials> _exchangeAuthCode({
    required String code,
    required String redirectUri,
  }) async {
    final tokenResponse = await http.post(
      Uri.https('oauth2.googleapis.com', '/token'),
      body: {
        'client_id': _clientIdString,
        'client_secret': _clientSecret,
        'redirect_uri': redirectUri,
        'grant_type': 'authorization_code',
        'code': code,
      },
    );

    if (tokenResponse.statusCode < 200 || tokenResponse.statusCode >= 300) {
      throw Exception(
        'Token exchange failed (${tokenResponse.statusCode}): ${tokenResponse.body}',
      );
    }

    final body = jsonDecode(tokenResponse.body) as Map<String, dynamic>;
    final accessToken = body['access_token'] as String?;
    final refreshToken = body['refresh_token'] as String?;
    final expiresIn = body['expires_in'];
    if (accessToken == null) {
      throw Exception('No access_token in Google token response.');
    }

    final expiry = DateTime.now().toUtc().add(
      Duration(seconds: (expiresIn is int) ? expiresIn : int.tryParse('$expiresIn') ?? 3600),
    );

    return AccessCredentials(
      AccessToken('Bearer', accessToken, expiry),
      refreshToken,
      _scopes,
    );
  }

  Future<void> _ensureMobileInitialized() async {
    if (_mobileSignInInitialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: _clientIdString,
    );
    _mobileSignInInitialized = true;
  }

  Future<bool> _signInMobileWithFallback() async {
    // Prefer restoring existing offline credentials without wiping them.
    final restored = await _tryRestoreStoredCredentials();
    if (restored) return true;

    // Browser OAuth with offline refresh is the durable path (survives restarts).
    try {
      final ok = await _signInMobileBrowser();
      if (ok) return true;
    } catch (e) {
      debugPrint('GoogleDrive: Browser OAuth failed, trying native: $e');
      lastSignInError = _friendlyError(e);
    }

    try {
      await _ensureMobileInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}

    return await _signInMobileNative();
  }

  Future<bool> _signInMobileNative() async {
    debugPrint('GoogleDrive: Starting mobile Google Sign-In...');
    await _ensureMobileInitialized();

    final account = await GoogleSignIn.instance.authenticate(
      scopeHint: _scopes,
    );
    var authorization =
        await account.authorizationClient.authorizationForScopes(_scopes);
    authorization ??=
        await account.authorizationClient.authorizeScopes(_scopes);

    final client = authorization.authClient(scopes: _scopes);
    await _onAuthenticated(client, emailHint: account.email);
    return true;
  }

  /// Browser-based OAuth using the existing Web client (works without Android OAuth client).
  Future<bool> _signInMobileBrowser() async {
    debugPrint('GoogleDrive: Starting browser OAuth fallback...');
    final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'response_type': 'code',
      'client_id': _clientIdString,
      'redirect_uri': _oauthRedirectUri,
      'scope': _scopes.join(' '),
      'access_type': 'offline',
      'prompt': 'consent select_account',
      'include_granted_scopes': 'true',
    });

    final result = await FlutterWebAuth2.authenticate(
      url: authUrl.toString(),
      callbackUrlScheme: _oauthCallbackScheme,
    );

    final code = Uri.parse(result).queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw Exception('No authorization code returned from Google.');
    }

    final credentials = await _exchangeAuthCode(
      code: code,
      redirectUri: _oauthRedirectUri,
    );
    if (credentials.refreshToken == null || credentials.refreshToken!.isEmpty) {
      // Merge with previously stored refresh token if Google omitted it.
      final prefs = await SharedPreferences.getInstance();
      final old = prefs.getString(_credsKey);
      String? oldRefresh;
      if (old != null) {
        try {
          oldRefresh = AccessCredentials.fromJson(jsonDecode(old)).refreshToken;
        } catch (_) {}
      }
      final merged = AccessCredentials(
        credentials.accessToken,
        oldRefresh ?? credentials.refreshToken,
        credentials.scopes,
      );
      final client = (merged.refreshToken != null && merged.refreshToken!.isNotEmpty)
          ? autoRefreshingClient(_clientId, merged, http.Client())
          : authenticatedClient(http.Client(), merged);
      await _onAuthenticated(client);
    } else {
      final client = autoRefreshingClient(_clientId, credentials, http.Client());
      await _onAuthenticated(client);
    }
    lastSignInError = null;
    return true;
  }

  Future<bool> _tryRestoreStoredCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    final credsString = prefs.getString(_credsKey);
    if (credsString == null) return false;
    try {
      final credentials = AccessCredentials.fromJson(jsonDecode(credsString));
      if (credentials.refreshToken == null || credentials.refreshToken!.isEmpty) {
        return false;
      }
      final client = autoRefreshingClient(_clientId, credentials, http.Client());
      // Touch an API to force refresh if access token expired.
      try {
        await client.get(
          Uri.parse('https://www.googleapis.com/oauth2/v1/userinfo?alt=json'),
        );
      } catch (e) {
        debugPrint('GoogleDrive: stored credential probe failed: $e');
        client.close();
        return false;
      }
      await _onAuthenticated(client);
      return true;
    } catch (e) {
      debugPrint('GoogleDrive: restore stored creds failed: $e');
      return false;
    }
  }

  Future<void> _silentSignIn() async {
    try {
      if (await _tryRestoreStoredCredentials()) return;

      if (Platform.isAndroid || Platform.isIOS) {
        await _ensureMobileInitialized();
        final future = GoogleSignIn.instance.attemptLightweightAuthentication();
        if (future != null) {
          final account = await future;
          if (account != null) {
            final authorization = await account.authorizationClient
                .authorizationForScopes(_scopes);
            if (authorization != null) {
              final client = authorization.authClient(scopes: _scopes);
              await _onAuthenticated(client, emailHint: account.email);
              return;
            }
          }
        }
      }

      debugPrint('GoogleDrive: Silent sign-in could not restore session');
      await _clearSession(keepEmailHint: true);
    } catch (e) {
      debugPrint('GoogleDrive: Silent sign-in failed: $e');
      await _clearSession(keepEmailHint: true);
    }
  }

  Future<void> _persistCredentials(AccessCredentials credentials) async {
    final prefs = await SharedPreferences.getInstance();
    var toSave = credentials;
    // Never overwrite a stored refresh token with null.
    try {
      final existingRaw = prefs.getString(_credsKey);
      if (existingRaw != null &&
          (toSave.refreshToken == null || toSave.refreshToken!.isEmpty)) {
        final existing = AccessCredentials.fromJson(jsonDecode(existingRaw));
        if (existing.refreshToken != null && existing.refreshToken!.isNotEmpty) {
          toSave = AccessCredentials(
            toSave.accessToken,
            existing.refreshToken,
            toSave.scopes,
          );
        }
      }
    } catch (_) {}

    await prefs.setString(_credsKey, jsonEncode(toSave.toJson()));
    await prefs.setBool(_signedInKey, true);
    await prefs.setInt(_authScopeVersionKey, _authScopeVersion);
  }

  Future<void> _onAuthenticated(
    AuthClient client, {
    String? emailHint,
  }) async {
    await _credSub?.cancel();
    _credSub = null;
    _client?.close();
    _client = client;

    try {
      await _persistCredentials(client.credentials);
    } catch (_) {}

    if (client is AutoRefreshingAuthClient) {
      _credSub = client.credentialUpdates.listen((creds) async {
        try {
          await _persistCredentials(creds);
          debugPrint('GoogleDrive: refreshed credentials persisted');
        } catch (e) {
          debugPrint('GoogleDrive: failed to persist refreshed credentials: $e');
        }
      });
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_signedInKey, true);
    await prefs.setInt(_authScopeVersionKey, _authScopeVersion);

    if (emailHint != null && emailHint.isNotEmpty) {
      userEmailNotifier.value = emailHint;
      await prefs.setString(_emailKey, emailHint);
      return;
    }

    try {
      final userInfoResponse = await _client!.get(
        Uri.parse('https://www.googleapis.com/oauth2/v1/userinfo?alt=json'),
      );
      final userInfo = jsonDecode(userInfoResponse.body);
      final email = userInfo['email'] as String?;
      userEmailNotifier.value = email;
      if (email != null && email.isNotEmpty) {
        await prefs.setString(_emailKey, email);
      }
    } catch (e) {
      final cached = prefs.getString(_emailKey);
      userEmailNotifier.value = cached;
      debugPrint('GoogleDrive: Failed to get user info: $e');
    }
  }

  Future<void> _clearSession({bool keepEmailHint = false}) async {
    await _credSub?.cancel();
    _credSub = null;
    _client?.close();
    _client = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_signedInKey);
    await prefs.remove(_credsKey);
    if (!keepEmailHint) {
      userEmailNotifier.value = null;
      await prefs.remove(_emailKey);
    }
  }

  Future<void> signOut() async {
    await _clearSession(keepEmailHint: false);
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        await _ensureMobileInitialized();
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  Future<String?> _findFolderIdByName(
    drive.DriveApi driveApi,
    String folderName,
  ) async {
    final existing = await driveApi.files.list(
      q: "mimeType='application/vnd.google-apps.folder' and name='$folderName' and trashed=false",
      spaces: 'drive',
      $fields: 'files(id,name)',
      pageSize: 1,
    );
    if (existing.files != null && existing.files!.isNotEmpty) {
      return existing.files!.first.id;
    }
    return null;
  }

  /// Prefer the shared "Lani POS" folder (phone + PC). Reuse legacy
  /// folders if that is where an older backup already lives.
  Future<String> _ensureBackupFolderId(drive.DriveApi driveApi) async {
    final primary = await _findFolderIdByName(driveApi, driveFolderName);
    if (primary != null) return primary;

    for (final legacy in _legacyFolderNames) {
      final id = await _findFolderIdByName(driveApi, legacy);
      if (id != null) return id;
    }

    final folder = drive.File()
      ..name = driveFolderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await driveApi.files.create(folder);
    return created.id!;
  }

  Future<List<String>> _allBackupFolderIds(drive.DriveApi driveApi) async {
    final ids = <String>[];
    for (final name in [driveFolderName, ..._legacyFolderNames]) {
      final id = await _findFolderIdByName(driveApi, name);
      if (id != null && !ids.contains(id)) ids.add(id);
    }
    return ids;
  }

  Future<drive.File?> _findBackupInFolder(
    drive.DriveApi driveApi,
    String folderId,
    String fileName,
  ) async {
    final list = await driveApi.files.list(
      q: "name='$fileName' and '$folderId' in parents and trashed=false",
      spaces: 'drive',
      $fields: 'files(id,name)',
      pageSize: 1,
    );
    if (list.files == null || list.files!.isEmpty) return null;
    return list.files!.first;
  }

  Future<drive.File?> _findAnyCloudBackup(
    drive.DriveApi driveApi, {
    bool preferPeerBridge = false,
  }) async {
    final orderedNames = [
      ...bridgeDownloadNamePriority(preferPeerBridge: preferPeerBridge),
      ..._legacyBackupNames,
    ];

    // 1) Known backup folders (phone + PC).
    final folderIds = await _allBackupFolderIds(driveApi);
    for (final folderId in folderIds) {
      for (final name in orderedNames) {
        final found = await _findBackupInFolder(driveApi, folderId, name);
        if (found != null) return found;
      }
    }

    // 2) Anywhere in My Drive by exact file name (covers older uploads).
    for (final name in orderedNames) {
      try {
        final list = await driveApi.files.list(
          q: "name='$name' and trashed=false",
          spaces: 'drive',
          $fields: 'files(id,name,modifiedTime)',
          orderBy: 'modifiedTime desc',
          pageSize: 5,
        );
        if (list.files != null && list.files!.isNotEmpty) {
          return list.files!.first;
        }
      } catch (e) {
        debugPrint('GoogleDrive: global search for $name failed: $e');
      }
    }

    // 3) Legacy hidden appDataFolder backups.
    return _findLegacyAppDataBackup(driveApi);
  }

  Future<drive.File?> _findLegacyAppDataBackup(drive.DriveApi driveApi) async {
    for (final name in [backupFileName, ..._legacyBackupNames]) {
      try {
        final list = await driveApi.files.list(
          q: "name='$name' and 'appDataFolder' in parents",
          spaces: 'appDataFolder',
          $fields: 'files(id,name)',
          pageSize: 1,
        );
        if (list.files != null && list.files!.isNotEmpty) {
          return list.files!.first;
        }
      } catch (e) {
        debugPrint('GoogleDrive: appDataFolder lookup for $name: $e');
      }
    }
    return null;
  }

  Future<void> upload(File file, {String? fileName}) async {
    if (!isSignedIn) throw Exception('Not connected to Google Drive.');
    if (!await file.exists()) throw Exception('Backup file not found.');

    final driveApi = drive.DriveApi(_client!);
    final folderId = await _ensureBackupFolderId(driveApi);
    final name = fileName ?? deviceBridgeFileName;

    // Prefer updating this device's bridge file; never overwrite the peer device zip.
    drive.File? existing =
        await _findBackupInFolder(driveApi, folderId, name);

    final driveFile = drive.File()..name = name;
    final media = drive.Media(file.openRead(), await file.length());

    if (existing?.id != null) {
      await driveApi.files.update(
        driveFile,
        existing!.id!,
        uploadMedia: media,
      );
    } else {
      driveFile.parents = [folderId];
      await driveApi.files.create(driveFile, uploadMedia: media);
    }

    // Verify the device zip is visible for the peer to import.
    final verified = await _findBackupInFolder(driveApi, folderId, name);
    if (verified?.id == null) {
      throw Exception(
        'Upload finished but "$name" was not found in Drive folder "$driveFolderName". '
        'Check Google account permissions and try again.',
      );
    }
    lastUploadedRemoteName = name;
    debugPrint(
      'GoogleDrive: Uploaded+verified $name into folder "$driveFolderName"',
    );
  }

  /// Full restore: download cloud package and replace local DB + images.
  Future<bool> download() async {
    final localDbPath = await DatabaseHelper.getDbPath();
    return downloadAndApply(localDbPath);
  }

  /// Download backup package and apply into [dbDestPath] (+ product images).
  Future<bool> downloadAndApply(String dbDestPath) async {
    lastDownloadError = null;
    if (!isSignedIn) {
      lastDownloadError = 'Not connected to Google Drive.';
      return false;
    }

    try {
      final rawPath = await _downloadRemoteToTemp();
      if (rawPath == null) return false;

      final ok = await BackupPackageHelper.applyCloudPackage(
        downloadedPath: rawPath,
        dbDestPath: dbDestPath,
      );
      try {
        await File(rawPath).delete();
      } catch (_) {}

      if (!ok) {
        lastDownloadError ??= 'Could not apply cloud backup package.';
      }
      return ok;
    } catch (e) {
      lastDownloadError ??= e.toString();
      debugPrint('GoogleDrive downloadAndApply failed: $e');
      return false;
    }
  }

  /// Download for product import: returns a local `.db` path and installs images.
  /// Prefers the **other** device's bridge zip so phone↔PC never fight.
  Future<String?> downloadForProductImport() async {
    lastDownloadError = null;
    if (!isSignedIn) {
      lastDownloadError = 'Not connected to Google Drive.';
      return null;
    }

    try {
      final rawPath = await _downloadRemoteToTemp(preferPeerBridge: true);
      if (rawPath == null) return null;

      final tempDir = await getTemporaryDirectory();
      final importDb = p.join(
        tempDir.path,
        'lani_pos_cloud_import_${DateTime.now().millisecondsSinceEpoch}.db',
      );

      final lower = rawPath.toLowerCase();
      if (lower.endsWith('.zip')) {
        final ok = await BackupPackageHelper.applyCloudPackage(
          downloadedPath: rawPath,
          dbDestPath: importDb,
          closeLiveDatabase: false,
        );
        try {
          await File(rawPath).delete();
        } catch (_) {}
        if (!ok) {
          lastDownloadError ??= 'Could not unpack cloud backup.';
          return null;
        }
        return importDb;
      }

      await File(rawPath).copy(importDb);
      try {
        await File(rawPath).delete();
      } catch (_) {}
      await BackupPackageHelper.remapImagePathsInDatabase(importDb);
      return importDb;
    } catch (e) {
      lastDownloadError ??= e.toString();
      debugPrint('GoogleDrive downloadForProductImport failed: $e');
      return null;
    }
  }

  /// Legacy helper used by older callers — downloads raw file to [localPath].
  Future<bool> downloadToPath(String localPath) async {
    return downloadAndApply(localPath);
  }

  Future<String?> _downloadRemoteToTemp({bool preferPeerBridge = false}) async {
    final driveApi = drive.DriveApi(_client!);
    final remote = await _findAnyCloudBackup(
      driveApi,
      preferPeerBridge: preferPeerBridge,
    );

    if (remote?.id == null) {
      lastDownloadError =
          'No Drive bridge found. On the other device: Settings → Phone ↔ PC Drive Bridge → '
          'Publish this device to Drive as "$peerBridgeFileName" (same Google account). '
          'This device looks for that peer zip first.';
      return null;
    }

    lastDownloadedRemoteName = remote!.name;
    debugPrint(
      'GoogleDrive: Downloading backup "${remote.name}" (${remote.id})',
    );

    final media = await driveApi.files.get(
      remote.id!,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final tempDir = await getTemporaryDirectory();
    final ext = (remote.name ?? '').toLowerCase().endsWith('.zip') ? '.zip' : '.db';
    final outPath = p.join(
      tempDir.path,
      'lani_pos_drive_dl_${DateTime.now().millisecondsSinceEpoch}$ext',
    );

    final outFile = File(outPath);
    await outFile.parent.create(recursive: true);
    final sink = outFile.openWrite();
    await sink.addStream(media.stream);
    await sink.close();
    return outPath;
  }

  Future<String?> uploadFile(String filePath, String fileName) async {
    try {
      final file = File(filePath);
      await upload(file);
      return 'success';
    } catch (e) {
      return null;
    }
  }

  Future<bool> downloadFile(String fileId, String localPath) async {
    return await downloadAndApply(localPath);
  }
}
