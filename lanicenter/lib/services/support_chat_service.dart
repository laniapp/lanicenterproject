import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';

class SupportChatSession {
  SupportChatSession({
    required this.authToken,
    this.pubsubToken,
    this.contactId,
    this.welcomeTitle = 'Lani Center Support',
    this.welcomeTagline = '',
    this.outOfOfficeMessage = '',
    this.csatEnabled = false,
    this.workingHoursEnabled = false,
    this.cableUrl,
  });

  final String authToken;
  final String? pubsubToken;
  final int? contactId;
  final String welcomeTitle;
  final String welcomeTagline;
  final String outOfOfficeMessage;
  final bool csatEnabled;
  final bool workingHoursEnabled;
  final String? cableUrl;
}

class SupportAttachment {
  SupportAttachment({
    required this.dataUrl,
    this.thumbUrl,
    this.fileType = 'file',
    this.extension,
  });

  final String dataUrl;
  final String? thumbUrl;
  final String fileType;
  final String? extension;

  bool get isImage =>
      fileType == 'image' ||
      (extension != null &&
          RegExp(r'^(jpe?g|png|gif|webp|heic)$', caseSensitive: false)
              .hasMatch(extension!));
}

class SupportChatMessage {
  SupportChatMessage({
    required this.id,
    required this.content,
    required this.isFromBuyer,
    required this.createdAt,
    this.senderName,
    this.contentType = 'text',
    this.attachments = const [],
    this.conversationStatus,
  });

  final int id;
  final String content;
  final bool isFromBuyer;
  final DateTime createdAt;
  final String? senderName;
  final String contentType;
  final List<SupportAttachment> attachments;
  final String? conversationStatus;

  bool get isCsat => contentType == 'input_csat';
  bool get hasVisual =>
      content.trim().isNotEmpty || attachments.isNotEmpty || isCsat;

  factory SupportChatMessage.fromJson(Map<String, dynamic> json) {
    final type = json['message_type'];
    // 0 incoming (buyer), 1 outgoing (agent), 2 activity, 3 template
    final fromBuyer = type == 0 || type == 'incoming' || type == '0';
    final sender = json['sender'];
    String? name;
    if (sender is Map) {
      name = sender['name']?.toString() ?? sender['available_name']?.toString();
    }
    final ts = json['created_at'];
    DateTime created;
    if (ts is int) {
      created = DateTime.fromMillisecondsSinceEpoch(
        ts > 20000000000 ? ts : ts * 1000,
        isUtc: true,
      ).toLocal();
    } else if (ts is num) {
      final n = ts.toInt();
      created = DateTime.fromMillisecondsSinceEpoch(
        n > 20000000000 ? n : n * 1000,
        isUtc: true,
      ).toLocal();
    } else {
      created = DateTime.tryParse(ts?.toString() ?? '')?.toLocal() ??
          DateTime.now();
    }

    final attachments = <SupportAttachment>[];
    final rawAtt = json['attachments'];
    if (rawAtt is List) {
      for (final item in rawAtt) {
        if (item is! Map) continue;
        final url = item['data_url']?.toString() ??
            item['file_url']?.toString() ??
            '';
        if (url.isEmpty) continue;
        attachments.add(
          SupportAttachment(
            dataUrl: url,
            thumbUrl: item['thumb_url']?.toString(),
            fileType: item['file_type']?.toString() ?? 'file',
            extension: item['extension']?.toString(),
          ),
        );
      }
    }

    return SupportChatMessage(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      content: json['content']?.toString() ?? '',
      isFromBuyer: fromBuyer,
      createdAt: created,
      senderName: name,
      contentType: json['content_type']?.toString() ?? 'text',
      attachments: attachments,
      conversationStatus: json['conversation'] is Map
          ? (json['conversation'] as Map)['status']?.toString()
          : json['conversation_status']?.toString(),
    );
  }
}

class SupportChatService {
  SupportChatService(this._client) {
    _supportDio = Dio(
      BaseOptions(
        baseUrl: supportBaseUrl(),
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Accept': 'application/json',
          'X-Client': 'lanicenter-flutter',
        },
      ),
    );
  }

  // Kept for constructor compatibility with existing call sites.
  // ignore: unused_field
  final ApiClient _client;
  late final Dio _supportDio;

  /// Support BFF is served on support.* (same Node as desk), not always on API_BASE.
  static String supportBaseUrl() {
    try {
      final fromEnv = (dotenv.env['SUPPORT_CHAT_BASE'] ?? '').trim();
      if (fromEnv.isNotEmpty) {
        return fromEnv.replaceAll(RegExp(r'/$'), '');
      }
    } catch (_) {}
    return ApiConstants.baseUrl.replaceAll(RegExp(r'/$'), '');
  }

  Dio get _dio => _supportDio;

  static String defaultCableUrl() {
    try {
      final fromEnv = (dotenv.env['SUPPORT_CHAT_BASE'] ?? '').trim();
      if (fromEnv.isNotEmpty) {
        final u = Uri.parse(fromEnv);
        final scheme = u.scheme == 'http' ? 'ws' : 'wss';
        return Uri(
          scheme: scheme,
          host: u.host,
          port: u.hasPort ? u.port : null,
          path: '/cable',
        ).toString();
      }
    } catch (_) {}
    return 'wss://support.lanicenter.com/cable';
  }

  Future<SupportChatSession> openSession({
    String? buyerId,
    String? name,
    String? phone,
    String? email,
    String? orderId,
    String? source,
  }) async {
    final r = await _dio.post(
      '/api/support/chat/session',
      data: {
        if (buyerId != null && buyerId.isNotEmpty) 'buyerId': buyerId,
        if (name != null && name.isNotEmpty) 'name': name,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        if (email != null && email.isNotEmpty) 'email': email,
        if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
        if (source != null && source.isNotEmpty) 'source': source,
      },
    );
    final j = Map<String, dynamic>.from(r.data as Map);
    final token = j['authToken']?.toString() ?? '';
    if (token.isEmpty) {
      throw StateError('Support session missing authToken');
    }
    return SupportChatSession(
      authToken: token,
      pubsubToken: j['pubsubToken']?.toString(),
      contactId: int.tryParse(j['contactId']?.toString() ?? ''),
      welcomeTitle: j['welcomeTitle']?.toString() ?? 'Lani Center Support',
      welcomeTagline: j['welcomeTagline']?.toString() ?? '',
      outOfOfficeMessage: j['outOfOfficeMessage']?.toString() ?? '',
      csatEnabled: j['csatEnabled'] == true,
      workingHoursEnabled: j['workingHoursEnabled'] == true,
      cableUrl: j['cableUrl']?.toString() ?? defaultCableUrl(),
    );
  }

  Future<List<SupportChatMessage>> listMessages(String authToken) async {
    final r = await _dio.get(
      '/api/support/chat/messages',
      options: Options(headers: {'X-Support-Token': authToken}),
    );
    final data = r.data;
    List list;
    if (data is Map && data['payload'] is List) {
      list = data['payload'] as List;
    } else if (data is List) {
      list = data;
    } else {
      list = const [];
    }
    return list
        .whereType<Map>()
        .map((e) => SupportChatMessage.fromJson(Map<String, dynamic>.from(e)))
        .where((m) => m.hasVisual)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<SupportChatMessage?> send(String authToken, String content) async {
    final r = await _dio.post(
      '/api/support/chat/messages',
      data: {'content': content},
      options: Options(headers: {'X-Support-Token': authToken}),
    );
    if (r.data is Map) {
      return SupportChatMessage.fromJson(Map<String, dynamic>.from(r.data as Map));
    }
    return null;
  }

  Future<SupportChatMessage?> sendAttachment({
    required String authToken,
    required String filePath,
    required String fileName,
    String? content,
  }) async {
    final form = FormData.fromMap({
      if (content != null && content.trim().isNotEmpty) 'content': content.trim(),
      'file': await MultipartFile.fromFile(filePath, filename: fileName),
    });
    final r = await _dio.post(
      '/api/support/chat/messages',
      data: form,
      options: Options(
        headers: {'X-Support-Token': authToken},
        contentType: 'multipart/form-data',
      ),
    );
    if (r.data is Map) {
      return SupportChatMessage.fromJson(Map<String, dynamic>.from(r.data as Map));
    }
    return null;
  }

  Future<void> submitCsat({
    required String authToken,
    required int messageId,
    required int rating,
    String? feedback,
  }) async {
    await _dio.patch(
      '/api/support/chat/messages/$messageId/csat',
      data: {
        'rating': rating,
        if (feedback != null && feedback.trim().isNotEmpty)
          'feedback': feedback.trim(),
      },
      options: Options(headers: {'X-Support-Token': authToken}),
    );
  }

  Future<void> setTyping(String authToken, bool typing) async {
    try {
      await _dio.post(
        '/api/support/chat/typing',
        data: {'typing': typing},
        options: Options(headers: {'X-Support-Token': authToken}),
      );
    } catch (e) {
      debugPrint('[support-chat] setTyping failed: $e');
    }
  }

  Future<void> identify({
    required String authToken,
    String? buyerId,
    String? name,
    String? phone,
    String? email,
    String? orderId,
    String? source,
  }) async {
    try {
      await _dio.patch(
        '/api/support/chat/identify',
        data: {
          if (buyerId != null) 'buyerId': buyerId,
          if (name != null) 'name': name,
          if (phone != null) 'phone': phone,
          if (email != null) 'email': email,
          if (orderId != null) 'orderId': orderId,
          if (source != null) 'source': source,
        },
        options: Options(headers: {'X-Support-Token': authToken}),
      );
    } catch (e) {
      debugPrint('[support-chat] identify failed: $e');
    }
  }

  Future<void> postLiveDraft({
    required String key,
    required String text,
    String? buyerId,
    String? phone,
    String? displayName,
    String? contactId,
  }) async {
    try {
      if (text.trim().isEmpty) {
        await _dio.delete(
          '/api/support/live-draft',
          data: {
            'key': key,
            'buyerId': buyerId,
            'phone': phone,
            'contactId': contactId,
          },
        );
        return;
      }
      await _dio.post(
        '/api/support/live-draft',
        data: {
          'key': key,
          'text': text,
          'buyerId': buyerId,
          'phone': phone,
          'displayName': displayName,
          'contactId': contactId,
        },
      );
    } catch (e) {
      debugPrint('[support-chat] postLiveDraft failed: $e');
    }
  }
}
