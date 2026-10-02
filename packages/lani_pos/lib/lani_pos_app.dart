import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lani_design/lani_design.dart';
import 'package:lani_pos/helpers/database_helper.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/main.dart' show MyApp;

/// Host can listen for an explicit exit (supplier AppBar also pops).
class LaniPosHostScope extends InheritedWidget {
  const LaniPosHostScope({
    super.key,
    required this.onExit,
    required super.child,
  });

  final VoidCallback? onExit;

  static LaniPosHostScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LaniPosHostScope>();

  @override
  bool updateShouldNotify(LaniPosHostScope oldWidget) =>
      onExit != oldWidget.onExit;
}

bool _laniPosBootstrapped = false;

Future<void> ensureLaniPosInitialized() async {
  if (_laniPosBootstrapped) return;
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }
  try {
    await initializeDateFormatting('en_US', null);
    await initializeDateFormatting('ar', null);
  } catch (_) {}
  Intl.defaultLocale = 'en_US';
  try {
    await DatabaseHelper().seedAllCategories();
  } catch (e) {
    debugPrint('Category seeding error: $e');
  }
  GoogleDriveHelper().initialize();
  _laniPosBootstrapped = true;
}

/// Full POS UI for embedding inside the supplier app.
class LaniPosApp extends StatefulWidget {
  const LaniPosApp({super.key, this.onExit});

  final VoidCallback? onExit;

  @override
  State<LaniPosApp> createState() => _LaniPosAppState();
}

class _LaniPosAppState extends State<LaniPosApp> {
  late final Future<void> _ready = ensureLaniPosInitialized();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return ColoredBox(
            color: LaniPos.primarySoft,
            child: Center(
              child: CircularProgressIndicator(color: LaniPos.primary),
            ),
          );
        }
        return LaniPosHostScope(
          onExit: widget.onExit,
          child: const MyApp(),
        );
      },
    );
  }
}
