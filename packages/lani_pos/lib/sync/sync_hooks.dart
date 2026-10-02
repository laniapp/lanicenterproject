import 'sync_outbox.dart';

/// Convenience helpers for providers to enqueue sync outbox rows.
class SyncHooks {
  static Future<void> upsert(
    String entityType,
    String entityId,
    Map<String, dynamic> payload, {
    String? deviceId,
    int rowVersion = 1,
  }) {
    return SyncOutbox.instance.enqueue(
      entityType: entityType,
      entityId: entityId,
      operation: 'upsert',
      payload: payload,
      deviceId: deviceId,
      rowVersion: rowVersion,
    );
  }

  static Future<void> delete(
    String entityType,
    String entityId, {
    String? deviceId,
  }) {
    return SyncOutbox.instance.enqueue(
      entityType: entityType,
      entityId: entityId,
      operation: 'delete',
      payload: {'id': entityId},
      deviceId: deviceId,
    );
  }
}
