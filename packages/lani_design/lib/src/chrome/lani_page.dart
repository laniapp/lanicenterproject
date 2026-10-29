import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/kit/lani_directional_icons.dart';
import 'package:lani_design/src/spacing.dart';
import 'package:lani_design/src/tokens.dart';

/// Thin page chrome: [FScaffold] + [FHeader]. Domain screens compose this —
/// do not invent AppBars.
class LaniPage extends StatelessWidget {
  const LaniPage({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.prefixes = const [],
    this.footer,
    this.nested = false,
    this.childPad = true,
    this.onBack,
  });

  final Widget title;
  final Widget child;
  final List<Widget> actions;
  final List<Widget> prefixes;
  final Widget? footer;
  final bool nested;
  final bool childPad;
  final VoidCallback? onBack;

  Widget _rtlBack(BuildContext context, VoidCallback onPress) {
    return FHeaderAction(
      icon: LaniDirectionalIcons.arrowBack(),
      onPress: onPress,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget header;
    if (nested) {
      final prefixes = <Widget>[
        ...this.prefixes,
        if (onBack != null)
          _rtlBack(context, onBack!)
        else if (this.prefixes.isEmpty && Navigator.of(context).canPop())
          _rtlBack(context, () => Navigator.of(context).maybePop()),
      ];
      header = FHeader.nested(
        title: title,
        prefixes: prefixes,
        suffixes: actions,
      );
    } else {
      header = FHeader(
        title: title,
        suffixes: actions,
      );
    }

    final dark = Theme.of(context).brightness == Brightness.dark;
    // ColoredBox guarantees canvas even if Forui theme flickers.
    return ColoredBox(
      color: dark ? LaniOcean.darkCanvas : LaniOcean.canvas,
      child: FScaffold(
        header: header,
        footer: footer,
        childPad: childPad,
        child: child,
      ),
    );
  }
}

/// Padded content body using [LaniSpace.pageInsets].
class LaniPageBody extends StatelessWidget {
  const LaniPageBody({
    super.key,
    required this.child,
    this.scrollable = true,
  });

  final Widget child;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final pad = LaniSpace.pageInsets(context);
    if (!scrollable) {
      return Padding(padding: pad, child: child);
    }
    return SingleChildScrollView(
      padding: pad,
      child: child,
    );
  }
}
