import 'package:flutter/widgets.dart';

/// Web / non-desktop: no custom window chrome.
class BuyerDesktopChrome extends StatelessWidget {
  const BuyerDesktopChrome({
    super.key,
    required this.title,
    required this.child,
    this.subtitle = 'Buyer',
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
