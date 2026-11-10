/// Apply UI first, then sync. Revert on failure.
Future<void> runOptimistic({
  required void Function() apply,
  required void Function() revert,
  required Future<void> Function() sync,
  void Function(Object error)? onError,
}) async {
  apply();
  try {
    await sync();
  } catch (e) {
    revert();
    onError?.call(e);
  }
}
