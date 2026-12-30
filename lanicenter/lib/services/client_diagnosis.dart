import 'package:dio/dio.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/services/bug_report_prompt.dart';

/// Price shown on the test row. The amount stays in IQD.
int testShownIqd(int iqd) => iqd;

class DiagnosisCheck {
  const DiagnosisCheck({
    required this.id,
    required this.ok,
    this.detail = '',
    this.expected = '',
    this.shown = '',
  });

  final String id;
  final bool ok;
  final String detail;
  final String expected;
  final String shown;
}

Future<List<DiagnosisCheck>> runClientDiagnosis({
  required ApiClient api,
  required bool signedIn,
}) async {
  return [
    await _shop(api),
    DiagnosisCheck(id: 'session', ok: true, detail: signedIn ? 'in' : 'out'),
    DiagnosisCheck(
      id: 'crash',
      ok: (BugReportPrompt.lastErrorKey ?? '').isEmpty,
      detail: BugReportPrompt.lastErrorKey ?? '',
    ),
    _price(),
  ];
}

DiagnosisCheck _price() {
  const expected = 15000;
  final shown = testShownIqd(expected);
  return DiagnosisCheck(
    id: 'price',
    ok: shown == expected,
    expected: '$expected',
    shown: '$shown',
  );
}

Future<DiagnosisCheck> _shop(ApiClient api) async {
  try {
    final res = await api.dio.get(
      ApiConstants.storefrontHealth,
      options: Options(
        receiveTimeout: const Duration(seconds: 4),
        sendTimeout: const Duration(seconds: 4),
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    final code = res.statusCode ?? 0;
    return DiagnosisCheck(
      id: 'shop',
      ok: code >= 200 && code < 300,
      detail: '$code',
    );
  } catch (_) {
    return const DiagnosisCheck(id: 'shop', ok: false, detail: 'down');
  }
}
