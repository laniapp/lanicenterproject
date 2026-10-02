import 'package:flutter_riverpod/flutter_riverpod.dart';

/// When false, the shell hides the primary action (e.g. while a sheet is open).
final shellFabVisibleProvider = StateProvider<bool>((ref) => true);
