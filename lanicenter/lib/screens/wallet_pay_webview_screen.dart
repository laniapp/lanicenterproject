// File: lib/screens/wallet_pay_webview_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Full-screen / sheet in-app WebView for hosted wallet pay pages.
class WalletPayWebViewScreen extends ConsumerStatefulWidget {
  const WalletPayWebViewScreen({
    super.key,
    required this.payUrl,
    required this.title,
    this.embedded = false,
  });

  final String payUrl;
  final String title;

  /// When true, chrome comes from [LaniSheetFrame] (grey pill + close).
  final bool embedded;

  /// Returns `true` when payment return / success was detected.
  static Future<bool?> open(
    BuildContext context, {
    required String payUrl,
    required String title,
  }) {
    return laniNavigatorPush<bool>(
      context,
      rootNavigator: true,
      fullscreenDialog: true,
      page: WalletPayWebViewScreen(payUrl: payUrl, title: title),
    );
  }

  /// Card-style sheet — Back / X always returns to Lani (preferred for FIB).
  static Future<bool?> openSheet(
    BuildContext context, {
    required String payUrl,
    required String title,
  }) {
    return showLaniSheet<bool>(
      context: context,
      framed: true,
      title: title,
      expandBody: true,
      mainAxisMaxRatio: 0.92,
      useSafeArea: true,
      barrierDismissible: true,
      dragDismissible: true,
      builder: (ctx) {
        final h = MediaQuery.sizeOf(ctx).height;
        return SizedBox(
          height: (h * 0.82).clamp(320.0, h * 0.9),
          child: Padding(
            padding: EdgeInsets.only(bottom: laniSheetBottomInset(ctx, breath: 8)),
            child: WalletPayWebViewScreen(
              payUrl: payUrl,
              title: title,
              embedded: true,
            ),
          ),
        );
      },
    );
  }

  @override
  ConsumerState<WalletPayWebViewScreen> createState() =>
      _WalletPayWebViewScreenState();
}

class _WalletPayWebViewScreenState extends ConsumerState<WalletPayWebViewScreen> {
  late final WebViewController _controller;
  var _loading = true;
  var _closing = false;
  var _done = false;

  /// Qi hosted forms return JSON error 23 unless the client prefers HTML.
  static const _htmlAcceptHeaders = {
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  };

  static bool _isMerchantReturn(String url) {
    final u = url.toLowerCase();
    return u.contains('/api/payments/zain/callback') ||
        u.contains('/api/payments/fastpay') ||
        u.contains('/api/payments/demo/') ||
        u.contains('/api/payments/qi/') ||
        u.contains('/api/payments/asiapay/') ||
        u.contains('/pay/done') ||
        u.contains('/pay/return') ||
        (u.contains('lanicenter.com') &&
            (u.contains('/not-found') ||
                u.contains('token=') ||
                u.contains('/api/payments/')));
  }

  static bool _isWalletSuccessPage(String url) {
    final u = url.toLowerCase();
    final zainOk = (u.contains('zaincash.iq') ||
            u.contains('pg-uat.zaincash') ||
            u.contains('pg-api')) &&
        (u.contains('/transaction/su') ||
            u.contains('/success') ||
            u.contains('status=success') ||
            u.contains('payment-success'));
    if (zainOk) return true;
    // FIB personal/business stage & prod handoff pages.
    if (u.contains('fib.iq') &&
        (u.contains('status=paid') ||
            u.contains('status=success') ||
            u.contains('/success') ||
            u.contains('payment-success') ||
            u.contains('paid=true'))) {
      return true;
    }
    return false;
  }

  /// Custom schemes / intents that must leave the WebView (FIB app handoff).
  static bool _isExternalAppUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final s = uri.scheme.toLowerCase();
    if (s.isEmpty || s == 'http' || s == 'https' || s == 'about') return false;
    // Block script / data — never hand those to the OS.
    if (s == 'javascript' || s == 'data' || s == 'file' || s == 'blob') {
      return false;
    }
    return true;
  }

  /// Expand `intent://…` into scheme + browser_fallback candidates.
  static List<Uri> _externalLaunchCandidates(String url) {
    final out = <Uri>[];
    final primary = Uri.tryParse(url);
    if (primary != null) out.add(primary);
    if (!url.toLowerCase().startsWith('intent:')) return out;

    final scheme = RegExp(r'[;?]scheme=([^;]+)').firstMatch(url)?.group(1);
    if (scheme != null && scheme.isNotEmpty) {
      // intent://PATH#Intent;scheme=fib;… → fib://PATH
      final rest = url.substring(url.indexOf(':') + 1).split('#').first;
      final rebuilt = Uri.tryParse('$scheme:$rest');
      if (rebuilt != null) out.add(rebuilt);
    }
    final fb = RegExp(r'S\.browser_fallback_url=([^;]+)')
        .firstMatch(url)
        ?.group(1);
    if (fb != null && fb.isNotEmpty) {
      final decoded = Uri.decodeComponent(fb);
      final fbUri = Uri.tryParse(decoded);
      if (fbUri != null) out.add(fbUri);
    }
    return out;
  }

  Future<void> _openExternalApp(String url) async {
    // Sheet mode: never dump the buyer into FIB Personal (no reliable return).
    // Close sheet so they stay on Lani QR / pay-later actions.
    if (widget.embedded) {
      if (mounted) await _finish(false);
      return;
    }
    for (final uri in _externalLaunchCandidates(url)) {
      try {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (e) {
        debugPrint('[wallet-webview] external launch failed: $e');
      }
    }
    // Failed handoff (e.g. FIB not installed) — leave the dead “unavailable”
    // gateway page so the buyer returns to the Lani payment sheet / QR.
    if (mounted) await _finish(false);
  }

  static bool _stayInApp(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final s = uri.scheme.toLowerCase();
    // Never keep `data:` / `javascript:` navigations — phishing risk.
    if (s == 'about') return true;
    return s == 'http' || s == 'https';
  }

  /// Hosts the wallet WebView may navigate to (pay gateways + our callbacks).
  static bool _hostAllowed(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'about') return true;
    if (scheme != 'http' && scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;

    // Always allow our API / storefront hosts (payment return URLs).
    try {
      final apiHost = Uri.parse(ApiConstants.baseUrl).host.toLowerCase();
      if (host == apiHost || host.endsWith('.$apiHost')) return true;
    } catch (e) {
      debugPrint('[wallet-webview] api host parse failed: $e');
    }
    try {
      final webHost = Uri.parse(ApiConstants.appWebHost).host.toLowerCase();
      if (host == webHost || host.endsWith('.$webHost')) return true;
    } catch (e) {
      debugPrint('[wallet-webview] web host parse failed: $e');
    }
    const allowedExact = {
      'lanicenter.com',
      'api.lanicenter.com',
      'app.lanicenter.com',
    };
    if (allowedExact.contains(host)) return true;
    if (host.endsWith('.lanicenter.com')) return true;

    // Known wallet / PSP hosts used by checkout.
    const allowedSuffixes = [
      'zaincash.iq',
      'qi.iq',
      'qi.co',
      'fast-pay.iq',
      'fastpay.iq',
      'asiapay.com',
      'asiapay.iq',
      'fib.iq',
      'firstiraqibank.iq',
    ];
    for (final suffix in allowedSuffixes) {
      if (host == suffix || host.endsWith('.$suffix')) return true;
    }
    // FIB stage/prod personal + business payment hosts (p-stage / b-stage).
    if (host.startsWith('p-') && host.endsWith('.fib.iq')) return true;
    if (host.startsWith('b-') && host.endsWith('.fib.iq')) return true;
    if (host.contains('fib-stage') || host.contains('fib.stage')) return true;
    // ZainCash UAT / API aliases seen in the wild.
    if (host.contains('zaincash') || host.contains('pg-uat.zaincash')) {
      return true;
    }
    if (host.contains('qi.iq') || host.endsWith('.qi.iq')) return true;
    return false;
  }

  static bool _navigationAllowed(String url) =>
      _stayInApp(url) && _hostAllowed(url);

  Future<void> _finish([bool returned = false]) async {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop(returned);
  }

  Future<void> _completeAndClose({required bool paidHint}) async {
    if (_done || _closing) return;
    if (paidHint) {
      setState(() => _done = true);
      // Brief Lani confirmation, then leave — never trap on gateway HTML.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await _finish(true);
      return;
    }
    // Failed / pending return — leave quietly; sheet polls truth from API.
    await _finish(false);
  }

  Future<void> _maybeCloseForUrl(String url) async {
    if (_isWalletSuccessPage(url)) {
      await _completeAndClose(paidHint: true);
      return;
    }
    if (_isMerchantReturn(url)) {
      // Give onPageFinished title probe a beat to set paidHint from
      // lani-pay-ok vs lani-pay-return before we leave quietly.
      Future<void>.delayed(const Duration(milliseconds: 850), () async {
        if (!mounted || _closing || _done) return;
        await _completeAndClose(paidHint: false);
      });
    }
  }

  Future<void> _injectAcceptHeaders() async {
    const js = '''
(function() {
  if (window.__laniAcceptPatched) return;
  window.__laniAcceptPatched = true;
  var accept = 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8';
  var origFetch = window.fetch;
  if (origFetch) {
    window.fetch = function(input, init) {
      init = init || {};
      var headers = init.headers || {};
      if (headers instanceof Headers) {
        headers.set('Accept', accept);
      } else {
        headers['Accept'] = accept;
      }
      init.headers = headers;
      return origFetch.call(this, input, init);
    };
  }
  var origOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function(method, url, async, user, password) {
    this.addEventListener('loadstart', function() {
      try { this.setRequestHeader('Accept', accept); } catch (e) {}
    });
    return origOpen.apply(this, arguments);
  };
})();
''';
    try {
      await _controller.runJavaScript(js);
    } catch (e) {
      debugPrint('[wallet-webview] injectAcceptHeaders failed: $e');
    }  }

  @override
  void initState() {
    super.initState();
    // Refuse to open the sheet on a host outside the wallet allowlist.
    if (!_navigationAllowed(widget.payUrl)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _finish(false);
      });
      _controller = WebViewController();
      return;
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(LaniOcean.surface)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (mounted && !_done) setState(() => _loading = true);
            _maybeCloseForUrl(url);
          },
          onPageFinished: (url) async {
            if (mounted && !_done) setState(() => _loading = false);
            if (url.toLowerCase().contains('qi.iq')) {
              await _injectAcceptHeaders();
            }
            await _maybeCloseForUrl(url);
            try {
              final title = (await _controller.getTitle() ?? '').toLowerCase();
              if (title.contains('lani-pay-ok') ||
                  title == 'payment received' ||
                  title.contains('payment received')) {
                await _completeAndClose(paidHint: true);
              } else if (title.contains('unavailable') ||
                  title.contains('lani-pay-return') ||
                  title.contains('returning to app') ||
                  title.contains('not found')) {
                await _completeAndClose(paidHint: false);
              } else {
                // Android “The app you are looking for is unavailable” often
                // has a generic title — probe body text and bail out.
                final body = (await _controller.runJavaScriptReturningResult(
                      r'(document.body && document.body.innerText) || ""',
                    ))
                    .toString()
                    .toLowerCase();
                if (body.contains('app you are looking for is unavailable') ||
                    body.contains('please try again later')) {
                  await _completeAndClose(paidHint: false);
                }
              }
            } catch (e) {
              // Title probe is best-effort; URL handlers still run.
              debugPrint('[wallet-webview] title probe failed: $e');
            }
          },
          onNavigationRequest: (request) {
            final url = request.url;
            // FIB (and similar) hand off via custom scheme / intent:// —
            // WebView must not swallow those or payment never reaches the app.
            if (_isExternalAppUrl(url)) {
              _openExternalApp(url);
              return NavigationDecision.prevent;
            }
            if (!_navigationAllowed(url)) return NavigationDecision.prevent;
            if (_isMerchantReturn(url) || _isWalletSuccessPage(url)) {
              _maybeCloseForUrl(url);
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url != null) _maybeCloseForUrl(url);
          },
        ),
      )
      ..loadRequest(
        Uri.parse(widget.payUrl),
        headers: _htmlAcceptHeaders,
      );

    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final webStack = Expanded(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!_done) WebViewWidget(controller: _controller),
          if (_done)
            ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        FLucideIcons.circleCheck,
                        size: 72,
                        color: LaniColors.success,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        s.tr('payment_return_title'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final body = Column(
      children: [
        if (_loading && !_done)
          LaniSoftProgress(
            height: 2,
            color: Theme.of(context).colorScheme.primary,
          ),
        webStack,
      ],
    );

    return PopScope(
      canPop: !_closing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish(false);
      },
      child: widget.embedded
          ? Material(color: Theme.of(context).colorScheme.surface, child: body)
          : Scaffold(
              backgroundColor: Theme.of(context).colorScheme.surface,
              body: Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      boxShadow: LaniSurfaces.elevationSoft,
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: SizedBox(
                        height: 56,
                        child: Row(
                          children: [
                            const SizedBox(width: 4),
                            LaniBarIcon(
                              tooltip: s.tr('done'),
                              icon: FLucideIcons.x,
                              color: Theme.of(context).colorScheme.onPrimary,
                              padding: const EdgeInsets.all(12),
                              onTap: () => _finish(_done),
                            ),
                            Expanded(
                              child: Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 52),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_loading && !_done)
                    LaniSoftProgress(
                      height: 2,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  webStack,
                ],
              ),
            ),
    );
  }
}
