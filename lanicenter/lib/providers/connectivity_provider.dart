// File: lib/providers/connectivity_provider.dart
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// `true` when any non-none connectivity result is present.
///
/// Optimistic default: treat empty / unknown as online so cloud simulators
/// (Appetize) that mis-report `none` still attempt API calls.
final connectivityOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  try {
    List<ConnectivityResult> last = await connectivity.checkConnectivity();
    yield _online(last);
    await for (final next in connectivity.onConnectivityChanged) {
      last = next;
      yield _online(last);
    }
  } catch (_) {
    yield true;
  }
});

bool _online(List<ConnectivityResult> results) {
  if (results.isEmpty) return true;
  // Only treat as offline when we positively see `none` and nothing else.
  if (results.length == 1 && results.first == ConnectivityResult.none) {
    return false;
  }
  return results.any((r) => r != ConnectivityResult.none);
}
