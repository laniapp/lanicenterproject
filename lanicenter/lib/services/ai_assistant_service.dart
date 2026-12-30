import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';

class AiChatTurn {
  AiChatTurn({required this.role, required this.content});

  final String role; // user | assistant
  final String content;

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

class AiShopCard {
  AiShopCard({
    required this.type,
    this.id = '',
    this.name = '',
    this.price = 0,
    this.image,
    this.total = 0,
    this.count = 0,
    this.day = '',
    this.status = '',
    this.items = '',
    this.lines = const [],
    this.variants = const [],
    this.rows = const [],
    this.steps = const [],
    this.isDefault = false,
    this.average,
    this.summary = '',
    this.plan = '',
    this.orderId = '',
    this.label = '',
  });

  final String type;
  final String id;
  final String name;
  final num price;
  final String? image;
  final num total;
  final int count;
  final String day;
  final String status;
  final String items;
  final List<AiShopLine> lines;
  final List<AiShopLine> variants;
  final List<AiShopCard> rows;
  final List<AiShopLine> steps;
  final bool isDefault;
  final num? average;
  final String summary;
  final String plan;
  final String orderId;
  final String label;

  factory AiShopCard.fromJson(Map<String, dynamic> json) {
    final type = (json['type'] ?? '').toString();
    final rawLines = json['lines'];
    final lines = rawLines is List
        ? rawLines
            .whereType<Map>()
            .map((e) => AiShopLine.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <AiShopLine>[];
    return AiShopCard(
      type: type,
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      price: json['price'] is num ? json['price'] as num : num.tryParse('${json['price']}') ?? 0,
      image: json['image']?.toString(),
      total: json['total'] is num ? json['total'] as num : num.tryParse('${json['total']}') ?? 0,
      count: json['count'] is num ? (json['count'] as num).toInt() : int.tryParse('${json['count']}') ?? 0,
      day: (json['day'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      items: (json['items'] ?? json['summary'] ?? '').toString(),
      lines: lines,
      variants: _lines(json['variants']),
      rows: json['rows'] is List
          ? (json['rows'] as List)
              .whereType<Map>()
              .map((e) => AiShopCard.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <AiShopCard>[],
      steps: _lines(json['steps']),
      isDefault: json['isDefault'] == true,
      average: json['average'] is num ? json['average'] as num : num.tryParse('${json['average']}'),
      summary: (json['summary'] ?? '').toString(),
      plan: (json['plan'] ?? '').toString(),
      orderId: (json['orderId'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
    );
  }

  static List<AiShopLine> _lines(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) {
          final map = Map<String, dynamic>.from(e);
          if (map['name'] == null && map['label'] != null) map['name'] = map['label'];
          if (map['name'] == null && map['status'] != null) map['name'] = map['status'];
          return AiShopLine.fromJson(map);
        })
        .toList();
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'id': id,
        'name': name,
        'price': price,
        'image': image,
        'total': total,
        'count': count,
        'day': day,
        'status': status,
        'items': items,
        'lines': lines.map((e) => e.toJson()).toList(),
        'variants': variants.map((e) => e.toJson()).toList(),
        'rows': rows.map((e) => e.toJson()).toList(),
        'steps': steps.map((e) => e.toJson()).toList(),
        'isDefault': isDefault,
        'average': average,
        'summary': summary,
        'plan': plan,
        'orderId': orderId,
        'label': label,
      };
}

class AiShopLine {
  AiShopLine({required this.name, required this.qty, required this.price, this.id = ''});

  final String id;
  final String name;
  final int qty;
  final num price;

  factory AiShopLine.fromJson(Map<String, dynamic> json) {
    return AiShopLine(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      qty: json['qty'] is num ? (json['qty'] as num).toInt() : int.tryParse('${json['qty']}') ?? 0,
      price: json['price'] is num ? json['price'] as num : num.tryParse('${json['price']}') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'qty': qty,
        'price': price,
      };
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

  Map<String, dynamic> toJson() => {
        'type': type,
        if (query != null) 'query': query,
        if (productId != null) 'productId': productId,
      };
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
    this.cards = const [],
    this.openCheckout = false,
    this.openPlus = false,
  });

  final String reply;
  final String? searchQuery;
  final List<String> productIds;
  final List<String> suggestions;
  final List<AiChatAction> actions;
  final List<AiShopCard> cards;
  final bool openCheckout;
  final bool openPlus;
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
    final cards = (json['cards'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => AiShopCard.fromJson(Map<String, dynamic>.from(e)))
        .where((c) =>
            c.type == 'product' ||
            c.type == 'cart' ||
            c.type == 'order' ||
            c.type == 'compare' ||
            c.type == 'reviews' ||
            c.type == 'address' ||
            c.type == 'track' ||
            c.type == 'plan')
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
      cards: cards,
      openCheckout: json['openCheckout'] == true,
      openPlus: json['openPlus'] == true,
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
    List<String> focusProductIds = const [],
    String? variantId,
    String? orderId,
    Map<String, dynamic>? command,
    String? imageBase64,
    bool spoken = false,
    CancelToken? cancelToken,
  }) async {
    final res = await _client.dio.post(
      ApiConstants.aiChat,
      data: {
        'message': message.trim(),
        'locale': locale,
        'history': history.map((e) => e.toJson()).toList(),
        if (focusProductIds.isNotEmpty) 'focusProductIds': focusProductIds,
        if (variantId != null && variantId.isNotEmpty) 'variantId': variantId,
        if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
        if (command != null) 'command': command,
        if (imageBase64 != null && imageBase64.isNotEmpty) 'imageBase64': imageBase64,
        if (spoken) 'spoken': true,
      },
      cancelToken: cancelToken,
      options: Options(
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: Duration(seconds: spoken ? 45 : 35),
      ),
    );
    return AiChatReply.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// هەڤین audio for one reply. The Giggy key stays on the server.
  Future<Uint8List> speak(String text) async {
    final res = await _client.dio.post<List<int>>(
      ApiConstants.aiSpeech,
      data: {'text': text.trim()},
      options: Options(
        responseType: ResponseType.bytes,
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 25),
      ),
    );
    final data = res.data;
    if (data == null || data.length < 32) {
      throw StateError('speech');
    }
    return Uint8List.fromList(data);
  }

  /// Spoken PCM starts before the sentence is finished. 24 kHz, 16-bit, mono.
  Future<Stream<List<int>>> speakPcm(String text) async {
    final res = await _client.dio.post<ResponseBody>(
      ApiConstants.aiSpeech,
      queryParameters: const {'stream': '1'},
      data: {'text': text.trim()},
      options: Options(
        responseType: ResponseType.stream,
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 25),
      ),
    );
    final body = res.data;
    if (body == null) throw StateError('speech');
    return body.stream;
  }

  /// Giggy hears the wav. The phone's own speech engine is not used.
  Future<String> transcribe(Uint8List wav) async {
    final res = await _client.dio.post<Map<String, dynamic>>(
      ApiConstants.aiTranscribe,
      data: {'wavBase64': base64Encode(wav)},
      options: Options(
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    return (res.data?['text'] ?? '').toString().trim();
  }
}
