import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

/// Flips on screen immediately, then [onSync]. Reverts if sync throws.
class AdminOptimisticSwitch extends StatefulWidget {
  const AdminOptimisticSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onSync,
    this.subtitle,
    this.onSynced,
    this.onError,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final Future<void> Function(bool next) onSync;
  final VoidCallback? onSynced;
  final void Function(Object error)? onError;

  @override
  State<AdminOptimisticSwitch> createState() => _AdminOptimisticSwitchState();
}

class _AdminOptimisticSwitchState extends State<AdminOptimisticSwitch> {
  late bool _value;
  bool _inflight = false;

  @override
  void initState() {
    super.initState();
    _value = widget.value;
  }

  @override
  void didUpdateWidget(covariant AdminOptimisticSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_inflight && oldWidget.value != widget.value) {
      _value = widget.value;
    }
  }

  void _onChange(bool next) {
    if (_inflight || next == _value) return;
    final previous = _value;
    setState(() {
      _value = next;
      _inflight = true;
    });
    widget.onSync(next).then((_) {
      if (!mounted) return;
      setState(() => _inflight = false);
      widget.onSynced?.call();
    }).catchError((Object e) {
      if (!mounted) return;
      setState(() {
        _value = previous;
        _inflight = false;
      });
      widget.onError?.call(e);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LaniSwitchTile(
      title: widget.title,
      subtitle: widget.subtitle,
      value: _value,
      onChange: _onChange,
    );
  }
}
