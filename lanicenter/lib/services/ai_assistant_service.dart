import 'package:dio/dio.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';

class AiChatTurn {
  AiChatTurn({required this.role, required this.content});

  final String role; // user | assistant
  final String content;

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

class AiChatAction {
  AiChatAction({required this.type, this.query, this.productId});

  final String type;
  final String? query;
  final String? productId;

  factory AiChatAction.fromJson(Map<String, dynamic> json) {
    return AiChatAction(
      type: (json['type'] ?? '').toString(),
      query: json['query']?.toString(),
      productId: json['productId']?.toString(),
    );
  }
}

class AiChatReply {
  AiChatReply({
    required this.reply,
    required this.productIds,
    required this.suggestions,
    required this.actions,
    this.searchQuery,
    this.tookMs = 0,
    this.modelUsed = false,
    this.remaining,
    this.limit,
    this.plusActive = false,
    this.dialectFamily,
    this.subDialect,
  });

  final String reply;
  final String? searchQuery;
  final List<String> productIds;
  final List<String> suggestions;
  final List<AiChatAction> actions;
  final int tookMs;
  final bool modelUsed;
  final int? remaining;
  final int? limit;
  final bool plusActive;
  final String? dialectFamily;
  final String? subDialect;

  factory AiChatReply.fromJson(Map<String, dynamic> json) {
    final products = (json['productIds'] as List? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final suggestions = (json['suggestions'] as List? ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final actions = (json['actions'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => AiChatAction.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final tookRaw = json['tookMs'];
    final dialect = json['dialectDetected'];
    Map<String, dynamic>? dialectMap;
    if (dialect is Map) {
      dialectMap = Map<String, dynamic>.from(dialect);
    }
    return AiChatReply(
      reply: (json['reply'] ?? '').toString().trim(),
      searchQuery: json['searchQuery']?.toString(),
      productIds: products,
      suggestions: suggestions,
      actions: actions,
      tookMs: tookRaw is num
          ? tookRaw.toInt()
          : int.tryParse('$tookRaw') ?? 0,
      modelUsed: json['modelUsed'] == true,
      remaining: json['remaining'] is num
          ? (json['remaining'] as num).toInt()
          : int.tryParse('${json['remaining']}'),
      limit: json['limit'] is num
          ? (json['limit'] as num).toInt()
          : int.tryParse('${json['limit']}'),
      plusActive: json['plusActive'] == true,
      dialectFamily: dialectMap?['family']?.toString(),
      subDialect: dialectMap?['subDialect']?.toString(),
    );
  }
}

class AiAssistantService {
  AiAssistantService(this._client);

  final ApiClient _client;

  Future<AiChatReply> chat({
    required String message,
    required String locale,
    List<AiChatTurn> history = const [],
    CancelToken? cancelToken,
  }) async {
    final res = await _client.dio.post(
      ApiConstants.aiChat,
      data: {
        'message': message.trim(),
        'locale': locale,
        'history': history.map((e) => e.toJson()).toList(),
      },
      cancelToken: cancelToken,
      options: Options(
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 35),
      ),
    );
    return AiChatReply.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}
