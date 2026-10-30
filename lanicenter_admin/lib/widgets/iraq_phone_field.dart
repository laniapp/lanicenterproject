import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

/// Iraq mobiles only: locked +964, grouped `770 123 4567`, no trunk `0`.
class IraqPhoneField extends StatelessWidget {
  const IraqPhoneField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.label,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LaniTextField(
        label: label,
        hint: '770 123 4567',
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.telephoneNumber],
        enableSuggestions: false,
        autocorrect: false,
        inputFormatters: const [
          _IraqNationalFormatter(),
        ],
        prefix: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🇮🇶', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 6),
              Text(
                '+964',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String iraqFullDigits(String display) {
  var d = display.replaceAll(RegExp(r'\D'), '');
  d = d.replaceFirst(RegExp(r'^0+'), '');
  if (d.startsWith('964')) d = d.substring(3);
  d = d.replaceFirst(RegExp(r'^0+'), '');
  if (d.length > 10) d = d.substring(0, 10);
  return '964$d';
}

bool iraqNationalOk(String display) {
  final full = iraqFullDigits(display);
  if (!full.startsWith('964') || full.length != 13) return false;
  return full.substring(3).startsWith('7');
}

class _IraqNationalFormatter extends TextInputFormatter {
  const _IraqNationalFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var d = newValue.text.replaceAll(RegExp(r'\D'), '');
    d = d.replaceFirst(RegExp(r'^0+'), '');
    if (d.startsWith('964') && d.length > 3) d = d.substring(3);
    d = d.replaceFirst(RegExp(r'^0+'), '');
    if (d.length > 10) d = d.substring(0, 10);
    final buf = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 3 || i == 6) buf.write(' ');
      buf.write(d[i]);
    }
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
