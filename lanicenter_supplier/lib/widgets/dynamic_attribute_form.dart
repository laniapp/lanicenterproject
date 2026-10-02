import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/models/category_models.dart';

/// Builds a form from leaf-category attribute definitions.
///
/// On submit, returns `Map<String, dynamic>` of `{attributeId: value}`.
class DynamicAttributeForm extends StatefulWidget {
  const DynamicAttributeForm({
    super.key,
    required this.attributes,
    this.initialValues = const {},
    this.submitLabel = 'Apply',
    this.onSubmit,
    this.showSubmit = true,
  });

  final List<CategoryAttribute> attributes;
  final Map<String, dynamic> initialValues;
  final String submitLabel;
  final ValueChanged<Map<String, dynamic>>? onSubmit;
  final bool showSubmit;

  @override
  State<DynamicAttributeForm> createState() => DynamicAttributeFormState();
}

class DynamicAttributeFormState extends State<DynamicAttributeForm> {
  final _formKey = GlobalKey<FormState>();
  late Map<String, dynamic> _values;
  final Map<String, TextEditingController> _textCtrls = {};

  @override
  void initState() {
    super.initState();
    _values = Map<String, dynamic>.from(widget.initialValues);
    for (final a in widget.attributes) {
      final t = a.attributeType;
      if (t == 'text' || t == 'number') {
        final v = _values[a.id];
        _textCtrls[a.id] = TextEditingController(
          text: v == null ? '' : '$v',
        );
      }
      if (t == 'multiselect') {
        final raw = _values[a.id];
        if (raw is! List) {
          _values[a.id] = <String>[];
        } else {
          _values[a.id] = raw.map((e) => '$e').toList();
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant DynamicAttributeForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attributes != widget.attributes) {
      // Recreate controllers for new attrs.
      for (final c in _textCtrls.values) {
        c.dispose();
      }
      _textCtrls.clear();
      _values = Map<String, dynamic>.from(widget.initialValues);
      for (final a in widget.attributes) {
        final t = a.attributeType;
        if (t == 'text' || t == 'number') {
          final v = _values[a.id];
          _textCtrls[a.id] = TextEditingController(
            text: v == null ? '' : '$v',
          );
        }
        if (t == 'multiselect') {
          final raw = _values[a.id];
          _values[a.id] = raw is List
              ? raw.map((e) => '$e').toList()
              : <String>[];
        }
      }
    }
  }

  @override
  void dispose() {
    for (final c in _textCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Validate and return attribute map, or null if invalid.
  Map<String, dynamic>? submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return null;
    final out = <String, dynamic>{};
    for (final a in widget.attributes) {
      switch (a.attributeType) {
        case 'select':
          out[a.id] = _values[a.id];
          break;
        case 'multiselect':
          out[a.id] = List<String>.from(
            (_values[a.id] as List?)?.map((e) => '$e') ?? const [],
          );
          break;
        case 'number':
          final raw = _textCtrls[a.id]?.text.trim() ?? '';
          if (raw.isEmpty) {
            out[a.id] = null;
          } else {
            out[a.id] = num.tryParse(raw) ?? raw;
          }
          break;
        default:
          out[a.id] = _textCtrls[a.id]?.text.trim() ?? '';
      }
    }
    widget.onSubmit?.call(out);
    return out;
  }

  String? _requiredValidator(CategoryAttribute a, dynamic value) {
    if (!a.isRequired) return null;
    if (value == null) return 'Required';
    if (value is String && value.trim().isEmpty) return 'Required';
    if (value is List && value.isEmpty) return 'Required';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.attributes.isEmpty) {
      return const SizedBox.shrink();
    }
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final a in widget.attributes) ...[
            _buildField(a),
            const SizedBox(height: 12),
          ],
          if (widget.showSubmit)
            LaniPrimaryButton(
              label: widget.submitLabel,
              onPress: () {
                final map = submit();
                if (map != null) widget.onSubmit?.call(map);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildField(CategoryAttribute a) {
    final label = a.isRequired ? '${a.attributeName} *' : a.attributeName;
    switch (a.attributeType) {
      case 'select':
        final current = _values[a.id]?.toString();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 8),
            LaniChoiceGroup(
              children: [
                for (final o in a.options)
                  LaniFilterChip(
                    label: o,
                    selected: current == o,
                    onSelected: (_) => setState(() => _values[a.id] = o),
                  ),
              ],
            ),
            if (_requiredValidator(a, current) != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _requiredValidator(a, current)!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        );
      case 'multiselect':
        final selected = List<String>.from(
          (_values[a.id] as List?)?.map((e) => '$e') ?? const [],
        );
        return FormField<List<String>>(
          initialValue: selected,
          validator: (v) => _requiredValidator(a, v),
          builder: (state) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: state.hasError
                        ? LaniColors.danger
                        : LaniColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final o in a.options)
                    LaniFilterChip(
                      label: o,
                      selected: selected.contains(o),
                      onSelected: (on) {
                        setState(() {
                          if (on) {
                            selected.add(o);
                          } else {
                            selected.remove(o);
                          }
                          _values[a.id] = List<String>.from(selected);
                          state.didChange(List<String>.from(selected));
                        });
                      },
                    ),
                ],
                ),
                if (state.hasError) ...[
                  const SizedBox(height: 6),
                  Text(
                    state.errorText!,
                    style: const TextStyle(
                      color: LaniColors.danger,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            );
          },
        );
      case 'number':
        return FTextFormField(
          control: .managed(controller: _textCtrls[a.id]),
          label: Text(label),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]')),
          ],
          validator: (v) => _requiredValidator(a, v),
        );
      default:
        return FTextFormField(
          control: .managed(controller: _textCtrls[a.id]),
          label: Text(label),
          validator: (v) => _requiredValidator(a, v),
        );
    }
  }
}
