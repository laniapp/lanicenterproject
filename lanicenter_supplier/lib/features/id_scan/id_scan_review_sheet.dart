import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

Future<IdScanResult?> showIdScanReviewSheet(
  BuildContext context,
  IdScanResult initial,
) {
  return showModalBottomSheet<IdScanResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: LaniColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _IdScanReviewBody(initial: initial),
  );
}

class _IdScanReviewBody extends ConsumerStatefulWidget {
  const _IdScanReviewBody({required this.initial});

  final IdScanResult initial;

  @override
  ConsumerState<_IdScanReviewBody> createState() => _IdScanReviewBodyState();
}

class _IdScanReviewBodyState extends ConsumerState<_IdScanReviewBody> {
  late final TextEditingController _name;
  late final TextEditingController _idNumber;
  late final TextEditingController _dob;
  late final TextEditingController _expiry;
  late final TextEditingController _nationality;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _name = TextEditingController(text: i.preferredName);
    _idNumber = TextEditingController(text: i.idNumber);
    _dob = TextEditingController(text: i.dateOfBirth);
    _expiry = TextEditingController(text: i.expiryDate);
    _nationality = TextEditingController(text: i.nationality);
  }

  @override
  void dispose() {
    _name.dispose();
    _idNumber.dispose();
    _dob.dispose();
    _expiry.dispose();
    _nationality.dispose();
    super.dispose();
  }

  String _docKey(IdDocumentType t) {
    return switch (t) {
      IdDocumentType.nationalId => 'id_scan_type_national',
      IdDocumentType.passport => 'id_scan_type_passport',
      IdDocumentType.residenceCard => 'id_scan_type_residence',
      IdDocumentType.driverLicense => 'id_scan_type_driver',
      IdDocumentType.unknown => 'id_scan_type_unknown',
    };
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final img = widget.initial.imageBytes;
    final conf = widget.initial.confidence;
    final mrzOk = widget.initial.mrzValid;
    final tone = mrzOk || conf >= 70
        ? LaniTone.success
        : conf >= 40
            ? LaniTone.warning
            : LaniTone.danger;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: LaniColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Text(
              strings.tr('id_scan_review_title'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: LaniColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              strings.tr('id_scan_review_subtitle'),
              style: const TextStyle(
                fontSize: 13,
                color: LaniColors.textSecondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            LaniStatusBadge(
              label: mrzOk
                  ? strings.tr('id_scan_quality_mrz_ok')
                  : conf >= 40
                      ? strings.tr('id_scan_quality_visual')
                      : strings.tr('id_scan_quality_low'),
              tone: tone,
            ),
            const SizedBox(height: 12),
            if (img != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 85.6 / 54,
                  child: Image.memory(img, fit: BoxFit.cover),
                ),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: LaniFilterChip(
                label: strings.tr(_docKey(widget.initial.documentType)),
                selected: true,
                onSelected: (_) {},
              ),
            ),
            const SizedBox(height: 14),
            LaniTextField(
              controller: _name,
              label: strings.tr('name'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _idNumber,
              label: strings.tr('id_scan_id_number'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _dob,
              label: strings.tr('id_scan_dob'),
              keyboardType: TextInputType.datetime,
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _expiry,
              label: strings.tr('id_scan_expiry'),
              keyboardType: TextInputType.datetime,
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _nationality,
              label: strings.tr('id_scan_nationality'),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: LaniOutlineButton(
                    label: strings.tr('id_scan_retake'),
                    onPress: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LaniPrimaryButton(
                    label: strings.tr('id_scan_use'),
                    onPress: () {
                      Navigator.of(context).pop(
                        widget.initial.copyWith(
                          fullName: _name.text.trim(),
                          idNumber: _idNumber.text.trim(),
                          dateOfBirth: _dob.text.trim(),
                          expiryDate: _expiry.text.trim(),
                          nationality: _nationality.text.trim(),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
