import 'package:flutter/widgets.dart';

bool get isDesktopOs => false;

class DesktopWindow {
  DesktopWindow._();

  static Future<void> init({required String title}) async {}

  static Future<void> applyMode(String mode, {bool persist = true}) async {}

  static Future<void> toggleMode() async {}

  static Future<void> persistBounds() async {}
}

class DesktopWindowScope extends StatelessWidget {
  const DesktopWindowScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
