import 'package:flutter/material.dart';
import 'package:math_expressions/math_expressions.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:uuid/uuid.dart';
import '../constants/app_constants.dart';
import '../helpers/kurdish_printing_helper.dart';
import '../helpers/pos_text_scaler.dart';
import '../helpers/platform_capabilities.dart';

// ENUMS AND EXTENSIONS (must be at top-level, outside any class)
enum AppFont { amiri, scheherazadeNew, lateef, notoNaskhArabic, notoSansArabic, speda, rudaw, notoKufiArabic, notoSansArabicUi, notoNaskhArabicUi, scheherazade }

extension AppFontExtension on AppFont {
  static const bundled = <AppFont>[
    AppFont.notoSansArabicUi,
    AppFont.rudaw,
    AppFont.notoSansArabic,
    AppFont.notoKufiArabic,
    AppFont.amiri,
    AppFont.scheherazade,
  ];

  String get displayName {
    switch (this) {
      case AppFont.amiri: return 'Amiri';
      case AppFont.scheherazadeNew: return 'Scheherazade';
      case AppFont.scheherazade: return 'Scheherazade';
      case AppFont.lateef: return 'لەتیف (Lateef)';
      case AppFont.notoNaskhArabic: return 'نۆتۆ نەسخ عەرەبی';
      case AppFont.notoNaskhArabicUi: return 'نۆتۆ نەسخ عەرەبی UI';
      case AppFont.notoSansArabic: return 'نۆتۆ سانس عەرەبی';
      case AppFont.notoSansArabicUi: return 'نۆتۆ سانس عەرەبی UI';
      case AppFont.speda: return 'سپێدا (Speda)';
      case AppFont.rudaw: return 'ڕووداو (Rudaw)';
      case AppFont.notoKufiArabic: return 'نۆتۆ کوفی عەرەبی (NotoKufi)';
    }
  }
  String get fontFamily {
    switch (this) {
      case AppFont.amiri: return 'Amiri';
      case AppFont.scheherazadeNew: return 'ScheherazadeNew';
      case AppFont.scheherazade: return 'Scheherazade';
      case AppFont.lateef: return 'Lateef';
      case AppFont.notoNaskhArabic: return 'NotoNaskhArabic';
      case AppFont.notoNaskhArabicUi: return 'NotoNaskhArabicUI';
      case AppFont.notoSansArabic: return 'NotoSansArabic';
      case AppFont.notoSansArabicUi: return 'NotoSansArabicUI';
      case AppFont.speda: return 'Speda';
      case AppFont.rudaw: return 'Rudaw';
      case AppFont.notoKufiArabic: return 'NotoKufiArabic';
    }
  }
}

enum Currency { iqd, usd }
enum AutoBackupInterval { none, onExit, onActivity, hourly, daily }
enum PdfAutoDeleteInterval { none, oneDay, sevenDays, oneMonth, threeMonths, oneYear }

/// Live NRX market city for USD→IQD (Kurdistan).
enum ExchangeRateCity { sulaymaniyah, erbil }

extension ExchangeRateCityX on ExchangeRateCity {
  String get apiParam => switch (this) {
        ExchangeRateCity.sulaymaniyah => 'sulaymaniyah',
        ExchangeRateCity.erbil => 'erbil',
      };

  String get displayName => switch (this) {
        ExchangeRateCity.sulaymaniyah => 'Sulaymaniyah',
        ExchangeRateCity.erbil => 'Erbil',
      };

  String get displayNameKu => switch (this) {
        ExchangeRateCity.sulaymaniyah => 'سلێمانی',
        ExchangeRateCity.erbil => 'ھەولێر',
      };
}

// MAIN PROVIDER CLASS (only one definition)
class SettingsProvider with ChangeNotifier {
  String? _phoneNumber;
  String? _email;
  // Delivery company code for reports
  String _deliveryCompanyCode = '';
  String get deliveryCompanyCode => _deliveryCompanyCode;
  set deliveryCompanyCode(String value) {
    if (_deliveryCompanyCode != value) {
      _deliveryCompanyCode = value;
      _saveSetting('deliveryCompanyCode', value);
      notifyListeners();
    }
  }
  // Business bio (address, phone, etc.) for receipts and reports
  String _businessBio = '';
  String get businessBio => _businessBio;
  set businessBio(String value) {
    if (_businessBio != value) {
      _businessBio = value;
      _saveSetting('businessBio', value);
      notifyListeners();
    }
  }

  // Delivery company code for reports
  // Business name for receipts and reports
  String _businessName = 'Lani POS';
  // App Appearance
  String _logoPath = AppConstants.defaultLogoPath;
  Currency _currency = Currency.iqd; // Default to IQD for cashier display
  // Exchange rates: Store USD exchange rate to IQD

  String? _usdToIqdRaw; // Raw input (e.g., "1500-1000") — manual override
  double? _usdToIqd; // Evaluated value
  /// When this app last successfully fetched from NRX (controls 10‑min freshness).
  DateTime? _usdToIqdUpdatedAt;
  /// NRX market publish time from API `updatedAt` (may be older than our fetch).
  DateTime? _rateMarketUpdatedAt;
  bool _isFetchingRate = false; // guard against concurrent fetches
  Timer? _rateAutoRefreshTimer; // periodic timer
  /// App polls NRX exactly every 10 minutes while auto-refresh is on.
  static const Duration rateRefreshInterval = Duration(minutes: 10);
  static const String _nrxBaseUrl = 'https://nrx.vercel.app/api/exchange-rates';
  int _consecutiveRateFailures = 0; // consecutive failure counter
  double? _lastGoodUsdToIqd; // cache last good rate to avoid flicker

  ExchangeRateCity _exchangeRateCity = ExchangeRateCity.sulaymaniyah;
  /// All FX rates vs 1 USD from last successful NRX fetch (selected city).
  Map<String, double> _liveRates = {};
  String? _liveRatesCityLabel;
  /// Cached IQD-per-USD for both cities (comparison strip).
  final Map<ExchangeRateCity, double> _cityIqdRates = {};
  final Map<ExchangeRateCity, DateTime> _cityUpdatedAt = {};
  final Map<ExchangeRateCity, Map<String, double>> _cityAllRates = {};

  ExchangeRateCity get exchangeRateCity => _exchangeRateCity;
  Map<String, double> get liveRates => Map.unmodifiable(_liveRates);
  String? get liveRatesCityLabel => _liveRatesCityLabel;
  bool get isFetchingExchangeRate => _isFetchingRate;
  Map<ExchangeRateCity, double> get cityIqdRates => Map.unmodifiable(_cityIqdRates);
  /// Alias kept for older UI: last successful app fetch time.
  DateTime? get rateLastFetchedAt => _usdToIqdUpdatedAt;
  /// When NRX says the market rates were published.
  DateTime? get rateMarketUpdatedAt => _rateMarketUpdatedAt;
  Duration get exchangeRefreshInterval => rateRefreshInterval;

  /// Minutes until the next scheduled auto-refresh (null if auto-refresh off).
  int? get minutesUntilNextRateRefresh {
    if (!_autoRateEnabled || _usdToIqdUpdatedAt == null) return null;
    final elapsed = DateTime.now().difference(_usdToIqdUpdatedAt!).inMinutes;
    final left = rateRefreshInterval.inMinutes - elapsed;
    return left < 0 ? 0 : left;
  }

  Map<String, double> cityAllRatesFor(ExchangeRateCity city) {
    final m = _cityAllRates[city];
    if (m == null) return const {};
    return Map.unmodifiable(m);
  }

  Future<void> setExchangeRateCity(ExchangeRateCity city) async {
    if (_exchangeRateCity == city) return;
    _exchangeRateCity = city;
    _saveSetting('exchangeRateCity', city.index);
    // Apply cached city rates immediately if available, then refresh.
    final cached = _cityAllRates[city];
    final cachedIqd = _cityIqdRates[city];
    if (cached != null && cachedIqd != null) {
      _liveRates = Map<String, double>.from(cached);
      _liveRatesCityLabel = city.apiParam;
      await _applyUsdToIqdParsed(
        cachedIqd,
        updatedAtIso: _cityUpdatedAt[city]?.toIso8601String(),
      );
    }
    notifyListeners();
    await fetchLatestUsdToIqdRate();
  }

  String? get usdToIqdRaw => _usdToIqdRaw;
  set usdToIqdRaw(String? value) {
    if (_usdToIqdRaw != value) {
      _usdToIqdRaw = value;
      _usdToIqd = _evaluateExchangeRate(value);
      if (_usdToIqd != null) {
        _saveSetting('usdToIqdRaw', value);
        _saveSetting('usdToIqd', _usdToIqd);
        _usdToIqdUpdatedAt = DateTime.now();
        _lastGoodUsdToIqd = _usdToIqd;
      } else {
        _usdToIqdUpdatedAt = null;
      }
      notifyListeners();
    }
  }

  double? get usdToIqd => _usdToIqd;
  set usdToIqd(double? value) {
    if (_usdToIqd != value) {
      _usdToIqd = value;
      if (value != null) {
        _saveSetting('usdToIqd', value);
        _usdToIqdUpdatedAt = DateTime.now();
        _lastGoodUsdToIqd = value; // Cache the good rate
      } else {
        _usdToIqdUpdatedAt = null;
      }
      notifyListeners();
    }
  }
  DateTime? get usdToIqdUpdatedAt => _usdToIqdUpdatedAt;

  // Evaluate arithmetic expression for exchange rate
  double? _evaluateExchangeRate(String? input) {
    if (input == null || input.trim().isEmpty) return null;
    try {
      final parser = Parser();
      final exp = parser.parse(input.replaceAll(',', ''));
      final context = ContextModel();
      final result = exp.evaluate(EvaluationType.REAL, context);
      if (result.isNaN || result.isInfinite) return null;
      return result;
    } catch (_) {
      return null;
    }
  }

  // Professional dual-currency conversion methods
  
  /// Convert USD amount to IQD using current exchange rate
  double convertUsdToIqd(double usdAmount) {
    final rate = _usdToIqd ?? _lastGoodUsdToIqd ?? 1500.0; // Fallback rate
    return usdAmount * rate;
  }
  
  /// Convert IQD amount to USD using current exchange rate
  double convertIqdToUsd(double iqdAmount) {
    final rate = _usdToIqd ?? _lastGoodUsdToIqd ?? 1500.0; // Fallback rate
    return iqdAmount / rate;
  }
  
  /// Get current exchange rate (IQD per 1 USD)
  double getCurrentExchangeRate() {
    return _usdToIqd ?? _lastGoodUsdToIqd ?? 1500.0;
  }

  /// Get the raw input for display (e.g., "1500-1000")
  String getCurrentExchangeRateRaw() {
    return _usdToIqdRaw ?? (_usdToIqd?.toString() ?? '');
  }
  
  /// Fresh if we successfully polled NRX within the last ~12 minutes
  /// (poll interval is 10 minutes). Uses app fetch time — not NRX market time.
  bool isExchangeRateCurrent() {
    if (_usdToIqdUpdatedAt == null) return false;
    return DateTime.now().difference(_usdToIqdUpdatedAt!).inMinutes < 12;
  }

  // Legacy conversion methods - updated for dual currency system
  double convertFromUsd(double amount) {
    switch (_currency) {
      case Currency.iqd:
        return convertUsdToIqd(amount);
      case Currency.usd:
        return amount;
    }
  }

  double convertToUsd(double amount) {
    switch (_currency) {
      case Currency.iqd:
        return convertIqdToUsd(amount);
      case Currency.usd:
        return amount;
    }
  }

  // Business information
  double _textScaleFactor = 1.0;
  AppFont _appFont = AppFont.notoSansArabicUi;
  String _reportFont = KurdishPrintingHelper.defaultReportFont;
  ThemeMode _themeMode = ThemeMode.light;
  
  // NEW: Add a setting for the fallback font
  // AppFont _fallbackFont = AppFont.notoNaskhArabic; // Removed - simplifying font system

  // Report display settings
  double _headerFontSize = 22.0;
  double _bodyFontSize = 10.0;
  bool _showLogoInReport = true;
  // New: separate watermark toggle (controls whether watermark is drawn)
  bool _watermarkEnabled = true;
  String _reportFooterText = 'Thank you for your purchase!';

  // Auto Backup Settings
  bool _autoBackupEnabled = false;
  String? _autoBackupPath;
  AutoBackupInterval _autoBackupInterval = AutoBackupInterval.none;

  // Cloud Sync / Tunnel API
  bool _cloudSyncEnabled = false;
  static const String defaultCloudApiUrl = 'https://api.lanicenter.com/api/pos';
  static const String defaultCloudUsername = 'admin';
  static const String defaultCloudPassword = 'admin';

  /// Normalize cloud API base URL. Preserves `/api/pos` on api.lanicenter.com;
  /// Canonical URL only — migrates any saved pos-api.lanicenter.com value.
  static String normalizeCloudApiUrl(String? raw) {
    var v = (raw ?? '').trim();
    if (v.isEmpty) return defaultCloudApiUrl;
    if (!v.contains('://')) v = 'https://$v';
    final uri = Uri.tryParse(v);
    if (uri == null || uri.host.isEmpty) return defaultCloudApiUrl;

    final host = uri.host.toLowerCase();
    if (host == 'pos-api.lanicenter.com') {
      return defaultCloudApiUrl;
    }

    final scheme = (uri.scheme == 'http' || uri.scheme == 'https') ? uri.scheme : 'https';
    final port = uri.hasPort ? ':${uri.port}' : '';

    if (host == 'api.lanicenter.com') {
      var path = uri.path;
      if (path.startsWith('/api/pos')) {
        path = path.replaceAll(RegExp(r'/+$'), '');
        if (path.isEmpty) path = '/api/pos';
        return '$scheme://${uri.host}$port$path';
      }
      return defaultCloudApiUrl;
    }

    // Direct local Nest (:3000) — scheme + host (+ port) only.
    return '$scheme://${uri.host}$port';
  }

  String _cloudApiUrl = defaultCloudApiUrl;
  String? _cloudAccessToken;
  String? _cloudRefreshToken;
  String? _deviceId;
  int _syncCursor = 0;
  String? _cloudUsername = defaultCloudUsername;
  String _cloudPassword = defaultCloudPassword;

  /// Bound marketplace seller shop (null = unbound / legacy local).
  String? _boundSellerId;
  String? _posEntitlementExpiresAt;
  bool _posLocalLocked = false;
  static const int posEntitlementGraceDays = 7;

  // Printer settings
  String? _selectedPrinterName;
  /// Cashier checkout paper: `a4` or `thermal80`.
  String _cashierReceiptPaper = cashierReceiptPaperA4;
  static const String cashierReceiptPaperA4 = 'a4';
  static const String cashierReceiptPaperThermal80 = 'thermal80';
  double _labelWidthMm = 40.0; // default label width in mm
  double _labelHeightMm = 25.0; // default label height in mm
  // Show product name on printed labels (default false = price-only labels)
  bool _showProductNameOnLabel = false;
  // Force using raster (image) printing instead of raw TSPL/raw spooler
  bool _forceRasterPrinting = false;

  // PDF Auto Delete Settings
  PdfAutoDeleteInterval _pdfAutoDeleteInterval = PdfAutoDeleteInterval.none;
  DateTime? _lastPdfCleanup;

  // Auto Backup Service callback
  VoidCallback? _onAutoBackupSettingsChanged;

  // Persist last generated barcode sequence end (so next generation can start after it)
  int? _lastGeneratedBarcodeSequenceEnd;

  int? get lastGeneratedBarcodeSequenceEnd => _lastGeneratedBarcodeSequenceEnd;
  set lastGeneratedBarcodeSequenceEnd(int? value) {
    if (_lastGeneratedBarcodeSequenceEnd != value) {
      _lastGeneratedBarcodeSequenceEnd = value;
      _saveSetting('lastGeneratedBarcodeSequenceEnd', value);
      notifyListeners();
    }
  }

  // --- Getters ---
  String get businessName => _businessName;
  set businessName(String value) {
    if (_businessName != value) {
      _businessName = value;
      _saveSetting('businessName', value);
      notifyListeners();
    }
  }
  String get logoPath => _logoPath;
  Currency get currency => _currency;
  double get textScaleFactor => _textScaleFactor;
  AppFont get appFont => _appFont;
  String get reportFont => _reportFont;
  ThemeMode get themeMode => _themeMode;
  double get headerFontSize => _headerFontSize;
  double get bodyFontSize => _bodyFontSize;
  bool get showLogoInReport => _showLogoInReport;
  bool get watermarkEnabled => _watermarkEnabled;
  String get reportFooterText => _reportFooterText;
  bool get autoBackupEnabled => _autoBackupEnabled;
  String? get autoBackupPath => _autoBackupPath;
  AutoBackupInterval get autoBackupInterval => _autoBackupInterval;

  bool get cloudSyncEnabled => _cloudSyncEnabled;
  String get cloudApiUrl => _cloudApiUrl;
  String? get cloudAccessToken => _cloudAccessToken;
  String? get cloudRefreshToken => _cloudRefreshToken;
  String? get deviceId => _deviceId;
  int get syncCursor => _syncCursor;
  String? get cloudUsername => _cloudUsername;
  String get cloudPassword => _cloudPassword;
  // Printer getters
  String? get selectedPrinterName => _selectedPrinterName;
  String get cashierReceiptPaper => _cashierReceiptPaper;
  bool get cashierReceiptThermal =>
      _cashierReceiptPaper == cashierReceiptPaperThermal80;
  double get labelWidthMm => _labelWidthMm;
  double get labelHeightMm => _labelHeightMm;
  bool get showProductNameOnLabel => _showProductNameOnLabel;
  bool get forceRasterPrinting => _forceRasterPrinting;

  // Optional catalog / phone features (default OFF so desktop POS stays unchanged)
  bool _enableProductImages = false;
  bool _phoneFriendlyMode = false;
  /// Hides Cashier for catalog / counts / reports. Available on phone and PC.
  bool _phoneDataEntryMode = false;

  bool get enableProductImages => _enableProductImages;
  bool get phoneFriendlyMode => _phoneFriendlyMode;
  /// When true, Cashier is hidden (data-entry / reports focus). Works on phone and Windows.
  bool get phoneDataEntryMode => _phoneDataEntryMode;

  void setEnableProductImages(bool value) {
    if (_enableProductImages != value) {
      _enableProductImages = value;
      _saveSetting('enableProductImages', value);
      notifyListeners();
    }
  }

  void setPhoneFriendlyMode(bool value) {
    if (_phoneFriendlyMode != value) {
      _phoneFriendlyMode = value;
      _saveSetting('phoneFriendlyMode', value);
      notifyListeners();
    }
  }

  void setPhoneDataEntryMode(bool value) {
    if (_phoneDataEntryMode != value) {
      _phoneDataEntryMode = value;
      _saveSetting('phoneDataEntryMode', value);
      notifyListeners();
    }
  }

  void setForceRasterPrinting(bool value) {
    if (_forceRasterPrinting != value) {
      _forceRasterPrinting = value;
      _saveSetting('forceRasterPrinting', value);
      notifyListeners();
    }
  }
  
  // PDF Auto Delete getters
  PdfAutoDeleteInterval get pdfAutoDeleteInterval => _pdfAutoDeleteInterval;
  DateTime? get lastPdfCleanup => _lastPdfCleanup;
  
  // Auto Backup Service callback setter
  void setAutoBackupSettingsChangedCallback(VoidCallback? callback) {
    _onAutoBackupSettingsChanged = callback;
  }
  
  String get currencySymbol {
    switch (_currency) {
      case Currency.iqd: return 'دینار';
      case Currency.usd: return '\$';
    }
  }

  String _getFontPath(AppFont font) {
    switch (font) {
      case AppFont.amiri: return 'assets/fonts/Amiri/Amiri-Regular.ttf';
      case AppFont.scheherazadeNew: return 'assets/fonts/Scheherazade_New/ScheherazadeNew-Regular.ttf';
      case AppFont.lateef: return 'assets/fonts/Lateef-Regular.ttf';
      case AppFont.speda: return 'assets/fonts/Speda-Bold.ttf';
      case AppFont.rudaw: return 'assets/fonts/rudaw.ttf';
      case AppFont.notoSansArabic: return 'assets/fonts/NotoSansArabic/NotoSansArabic-Regular.ttf';
      case AppFont.notoSansArabicUi: return 'assets/fonts/NotoSansArabicUI/NotoSansArabicUI-Regular.ttf';
      case AppFont.notoNaskhArabic: return 'assets/fonts/NotoNaskhArabic/NotoNaskhArabic-Regular.ttf';
      case AppFont.notoNaskhArabicUi: return 'assets/fonts/NotoNaskhArabicUI/NotoNaskhArabicUI-Regular.ttf';
      case AppFont.scheherazade: return 'assets/fonts/Scheherazade/Scheherazade-Regular.ttf';
      case AppFont.notoKufiArabic: return 'assets/fonts/NotoKufiArabic/NotoKufiArabic-Regular.ttf';
    }
  }

  String get fontPath => _getFontPath(_appFont);

  String get fontName {
    switch (_appFont) {
      case AppFont.amiri: return 'Amiri';
      case AppFont.scheherazadeNew: return 'ScheherazadeNew';
      case AppFont.lateef: return 'Lateef';
      case AppFont.speda: return 'Speda';
      case AppFont.rudaw: return 'Rudaw';
      case AppFont.notoSansArabic: return 'NotoSansArabic';
      case AppFont.notoSansArabicUi: return 'NotoSansArabicUI';
      case AppFont.notoNaskhArabic: return 'NotoNaskhArabic';
      case AppFont.notoNaskhArabicUi: return 'NotoNaskhArabicUI';
      case AppFont.scheherazade: return 'Scheherazade';
      case AppFont.notoKufiArabic: return 'NotoKufiArabic';
    }
  }

  SettingsProvider() {
    loadSettings();
  }

  @override
  void dispose() {
    _rateAutoRefreshTimer?.cancel();
    super.dispose();
  }
  
  Future<void> _saveSetting(String key, dynamic value, {bool notify = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is String) {
      await prefs.setString(key, value);
    }
    if (value is bool) {
      await prefs.setBool(key, value);
    }
    if (value is int) {
      await prefs.setInt(key, value);
    }
    if (value is double) {
      await prefs.setDouble(key, value);
    }
    if (value == null) {
      await prefs.remove(key);
    }
    if (notify) notifyListeners();
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _businessName = prefs.getString('businessName') ?? _businessName;
    if (_businessName.trim().isEmpty) {
      _businessName = 'Lani POS';
      await prefs.setString('businessName', _businessName);
    }
    _businessBio = prefs.getString('businessBio') ?? '';
    _phoneNumber = prefs.getString('phoneNumber');
    _email = prefs.getString('email');
    _logoPath = prefs.getString('logoPath') ?? AppConstants.defaultLogoPath;
  _currency = Currency.values[prefs.getInt('currency') ?? Currency.iqd.index];
  _usdToIqd = prefs.containsKey('usdToIqd') ? prefs.getDouble('usdToIqd') : null; // null until first successful fetch
  final updatedMillis = prefs.getInt('usdToIqdUpdatedAt');
  if (updatedMillis != null) {
    _usdToIqdUpdatedAt = DateTime.fromMillisecondsSinceEpoch(updatedMillis);
  }
  final marketMillis = prefs.getInt('rateMarketUpdatedAt');
  if (marketMillis != null) {
    _rateMarketUpdatedAt = DateTime.fromMillisecondsSinceEpoch(marketMillis);
  }
  // Load last good rate for fallback
  _lastGoodUsdToIqd = prefs.getDouble('lastGoodUsdToIqd') ?? _usdToIqd;

  final cityIdx = prefs.getInt('exchangeRateCity') ?? ExchangeRateCity.sulaymaniyah.index;
  _exchangeRateCity = ExchangeRateCity.values[
      cityIdx.clamp(0, ExchangeRateCity.values.length - 1)];
  final cachedRatesJson = prefs.getString('liveExchangeRatesJson');
  if (cachedRatesJson != null && cachedRatesJson.isNotEmpty) {
    try {
      final decoded = jsonDecode(cachedRatesJson);
      if (decoded is Map) {
        _liveRates = decoded.map(
          (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
        );
        _cityAllRates[_exchangeRateCity] = Map<String, double>.from(_liveRates);
        final iqd = _liveRates['IQD'];
        if (iqd != null) {
          _cityIqdRates[_exchangeRateCity] = iqd;
        }
      }
    } catch (_) {}
  }
  _liveRatesCityLabel = prefs.getString('liveRatesCityLabel');

  // Load delivery company code
  _deliveryCompanyCode = prefs.getString('deliveryCompanyCode') ?? '';

    _textScaleFactor = PosTextScaler.clampFactor(
      prefs.getDouble('textScaleFactor') ?? 1.0,
    );
    final appFontIndex = prefs.getInt('appFont') ?? AppFont.notoSansArabicUi.index;
    _appFont = (appFontIndex >= 0 && appFontIndex < AppFont.values.length)
        ? AppFont.values[appFontIndex]
        : AppFont.notoSansArabicUi;
    if (!AppFontExtension.bundled.contains(_appFont)) {
      _appFont = AppFont.notoSansArabicUi;
    }
    final savedReportFont = prefs.getString('reportFont') ?? KurdishPrintingHelper.defaultReportFont;
    _reportFont = KurdishPrintingHelper.reportFonts.containsKey(savedReportFont)
        ? savedReportFont
        : KurdishPrintingHelper.defaultReportFont;
    _themeMode = ThemeMode.values[prefs.getInt('themeMode') ?? ThemeMode.light.index];
    _headerFontSize = prefs.getDouble('headerFontSize') ?? 22.0;
    _bodyFontSize = prefs.getDouble('bodyFontSize') ?? 10.0;
    _showLogoInReport = prefs.getBool('showLogoInReport') ?? true;
  // removed printBlackAndWhite setting
  _watermarkEnabled = prefs.getBool('watermarkEnabled') ?? true;
    _reportFooterText = prefs.getString('reportFooterText') ?? 'Thank you for your purchase!';
    _autoBackupEnabled = prefs.getBool('autoBackupEnabled') ?? false;
    _autoBackupPath = prefs.getString('autoBackupPath');
    _autoBackupInterval = AutoBackupInterval.values[prefs.getInt('autoBackupInterval') ?? AutoBackupInterval.none.index];

    _cloudSyncEnabled = prefs.getBool('cloudSyncEnabled') ?? false;
    final loadedUrl = normalizeCloudApiUrl(prefs.getString('cloudApiUrl'));
    _cloudApiUrl = loadedUrl;
    // Persist normalized URL if an older bad value was stored (missing https://, /health, etc.)
    if (prefs.getString('cloudApiUrl') != loadedUrl) {
      _saveSetting('cloudApiUrl', loadedUrl);
    }
    _cloudAccessToken = prefs.getString('cloudAccessToken');
    _cloudRefreshToken = prefs.getString('cloudRefreshToken');
    _deviceId = prefs.getString('deviceId');
    _syncCursor = prefs.getInt('syncCursor') ?? 0;
    _cloudUsername = prefs.getString('cloudUsername') ?? defaultCloudUsername;
    _cloudPassword = prefs.getString('cloudPassword') ?? defaultCloudPassword;
    _boundSellerId = prefs.getString('boundSellerId');
    _posEntitlementExpiresAt = prefs.getString('posEntitlementExpiresAt');
    _posLocalLocked = prefs.getBool('posLocalLocked') ?? false;
  // Load printer settings
  _selectedPrinterName = prefs.getString('selectedPrinterName');
  final savedReceiptPaper = prefs.getString('cashierReceiptPaper');
  _cashierReceiptPaper = savedReceiptPaper == cashierReceiptPaperThermal80
      ? cashierReceiptPaperThermal80
      : cashierReceiptPaperA4;
  _labelWidthMm = prefs.getDouble('labelWidthMm') ?? _labelWidthMm;
  _labelHeightMm = prefs.getDouble('labelHeightMm') ?? _labelHeightMm;
    
    // Load PDF auto-delete settings
    _pdfAutoDeleteInterval = PdfAutoDeleteInterval.values[prefs.getInt('pdfAutoDeleteInterval') ?? PdfAutoDeleteInterval.none.index];
    final lastCleanupMillis = prefs.getInt('lastPdfCleanup');
    if (lastCleanupMillis != null) {
      _lastPdfCleanup = DateTime.fromMillisecondsSinceEpoch(lastCleanupMillis);
    }
    
  _autoRateEnabled = prefs.getBool('autoRateEnabled') ?? true; // Enable by default for professional system
  // Defaults: phone starts in data-entry; Windows/desktop starts as till (Cashier on).
  // User can switch either device in Settings — both platforms support both modes.
  _phoneDataEntryMode =
      prefs.getBool('phoneDataEntryMode') ?? PosPlatform.isMobile;
  _phoneFriendlyMode = prefs.getBool('phoneFriendlyMode') ?? PosPlatform.isMobile;
  // Product photos (gallery) work on phone and Windows; camera capture stays phone-only.
  _enableProductImages = prefs.getBool('enableProductImages') ?? true;

    notifyListeners();
    
    // Initialize exchange rate system: one immediate fetch + timer every 10 min.
    if (_autoRateEnabled) {
      _startAutoRateRefresh();
    } else if (_usdToIqd == null) {
      // Still try once on boot so POS has a rate even if auto-refresh is off.
      unawaited(fetchLatestUsdToIqdRate());
    }
    // Load last generated barcode sequence end
    _lastGeneratedBarcodeSequenceEnd = prefs.containsKey('lastGeneratedBarcodeSequenceEnd') ? prefs.getInt('lastGeneratedBarcodeSequenceEnd') : null;
  }

  // Setters for new settings
  // printBlackAndWhite removed

  void setWatermarkEnabled(bool value) {
    if (_watermarkEnabled != value) {
      _watermarkEnabled = value;
      _saveSetting('watermarkEnabled', value);
      notifyListeners();
    }
  }

  bool _autoRateEnabled = false;
  bool get autoRateEnabled => _autoRateEnabled;
  void setAutoRateEnabled(bool value) {
    if (_autoRateEnabled != value) {
      _autoRateEnabled = value;
      _saveSetting('autoRateEnabled', value);
      if (value) {
        _startAutoRateRefresh();
      } else {
        _rateAutoRefreshTimer?.cancel();
        _rateAutoRefreshTimer = null;
      }
      notifyListeners();
    }
  }
  
  void updateFont(AppFont newFont) {
    _appFont = newFont;
    _saveSetting('appFont', newFont.index);
    notifyListeners();
  }

  void updateReportFont(String newFont) {
    if (!KurdishPrintingHelper.reportFonts.containsKey(newFont)) return;
    _reportFont = newFont;
    _saveSetting('reportFont', newFont);
    KurdishPrintingHelper.reset();
    notifyListeners();
  }

  void updateLogo(String newPath) {
    _logoPath = newPath;
    _saveSetting('logoPath', newPath);
  }

  void updateCurrency(Currency newCurrency) {
    _currency = newCurrency;
    _saveSetting('currency', newCurrency.index);
  }

  void updateTextScale(double newScale) {
    _textScaleFactor = PosTextScaler.clampFactor(newScale);
    _saveSetting('textScaleFactor', _textScaleFactor);
  }

  void updateThemeMode(ThemeMode newMode) {
    _themeMode = newMode;
    _saveSetting('themeMode', newMode.index);
  }

  void setHeaderFontSize(double size) {
    _headerFontSize = size;
    _saveSetting('headerFontSize', size);
  }

  void setBodyFontSize(double size) {
    _bodyFontSize = size;
    _saveSetting('bodyFontSize', size);
  }

  void setShowLogoInReport(bool value) {
    _showLogoInReport = value;
    _saveSetting('showLogoInReport', value);
  }
  
  void setReportFooterText(String text) {
    _reportFooterText = text;
    _saveSetting('reportFooterText', text);
  }

  void setAutoBackupEnabled(bool isEnabled) {
    _autoBackupEnabled = isEnabled;
    _saveSetting('autoBackupEnabled', isEnabled);
    notifyListeners();
    _onAutoBackupSettingsChanged?.call();
  }

  void setAutoBackupPath(String? path) {
    _autoBackupPath = path;
    _saveSetting('autoBackupPath', path);
    notifyListeners();
    _onAutoBackupSettingsChanged?.call();
  }

  void setAutoBackupInterval(AutoBackupInterval interval) {
    _autoBackupInterval = interval;
    _saveSetting('autoBackupInterval', interval.index);
    notifyListeners();
    _onAutoBackupSettingsChanged?.call();
  }

  void setCloudSyncEnabled(bool value) {
    if (_cloudSyncEnabled == value) return;
    _cloudSyncEnabled = value;
    if (value) {
      final fixed = normalizeCloudApiUrl(_cloudApiUrl);
      if (_cloudApiUrl != fixed) {
        _cloudApiUrl = fixed;
        _saveSetting('cloudApiUrl', fixed);
      }
    }
    _saveSetting('cloudSyncEnabled', value);
    notifyListeners();
  }

  void setCloudApiUrl(String value) {
    final v = normalizeCloudApiUrl(value);
    if (_cloudApiUrl == v) return;
    _cloudApiUrl = v;
    _saveSetting('cloudApiUrl', v);
    notifyListeners();
  }

  Future<void> setCloudTokens({String? accessToken, String? refreshToken}) async {
    _cloudAccessToken = accessToken;
    _cloudRefreshToken = refreshToken;
    await _saveSetting('cloudAccessToken', accessToken);
    await _saveSetting('cloudRefreshToken', refreshToken);
    notifyListeners();
  }

  void setCloudUsername(String? value) {
    _cloudUsername = (value == null || value.trim().isEmpty)
        ? defaultCloudUsername
        : value.trim();
    _saveSetting('cloudUsername', _cloudUsername);
    notifyListeners();
  }

  void setCloudPassword(String value) {
    _cloudPassword = value.isEmpty ? defaultCloudPassword : value;
    _saveSetting('cloudPassword', _cloudPassword);
    notifyListeners();
  }

  /// Credentials used for automatic cloud login (no Settings form).
  String get effectiveCloudUsername =>
      (_cloudUsername == null || _cloudUsername!.trim().isEmpty)
          ? defaultCloudUsername
          : _cloudUsername!.trim();

  String get effectiveCloudPassword =>
      _cloudPassword.isEmpty ? defaultCloudPassword : _cloudPassword;

  bool get hasCloudTokens =>
      (_cloudAccessToken != null && _cloudAccessToken!.isNotEmpty) ||
      (_cloudRefreshToken != null && _cloudRefreshToken!.isNotEmpty);

  Future<void> setSyncCursor(int value) async {
    _syncCursor = value;
    await _saveSetting('syncCursor', value);
  }

  String ensureDeviceId() {
    if (_deviceId != null && _deviceId!.isNotEmpty) return _deviceId!;
    final id = const Uuid().v4();
    _deviceId = id;
    _saveSetting('deviceId', id);
    return id;
  }

  void setDeviceId(String id) {
    _deviceId = id;
    _saveSetting('deviceId', id);
    notifyListeners();
  }

  Future<void> clearCloudSession() async {
    _cloudAccessToken = null;
    _cloudRefreshToken = null;
    await _saveSetting('cloudAccessToken', null);
    await _saveSetting('cloudRefreshToken', null);
    notifyListeners();
  }

  String? get boundSellerId => _boundSellerId;
  String? get posEntitlementExpiresAt => _posEntitlementExpiresAt;
  bool get posLocalLocked => _posLocalLocked;

  /// True when offline grace window has expired (or ops lock set).
  bool get isPosEntitlementExpired {
    if (_posLocalLocked) return true;
    final raw = _posEntitlementExpiresAt;
    if (raw == null || raw.isEmpty) {
      // Unbound local shops (no seller) keep working.
      return _boundSellerId != null && _boundSellerId!.isNotEmpty;
    }
    final at = DateTime.tryParse(raw);
    if (at == null) return false;
    return DateTime.now().isAfter(at);
  }

  Future<void> applyPosSupplierSession({
    required String sellerId,
    required String accessToken,
    required String refreshToken,
    required String entitlementExpiresAt,
  }) async {
    _boundSellerId = sellerId;
    _cloudAccessToken = accessToken;
    _cloudRefreshToken = refreshToken;
    _posEntitlementExpiresAt = entitlementExpiresAt;
    _posLocalLocked = false;
    _cloudSyncEnabled = true;
    await _saveSetting('boundSellerId', sellerId);
    await _saveSetting('cloudAccessToken', accessToken);
    await _saveSetting('cloudRefreshToken', refreshToken);
    await _saveSetting('posEntitlementExpiresAt', entitlementExpiresAt);
    await _saveSetting('posLocalLocked', false);
    await _saveSetting('cloudSyncEnabled', true);
    notifyListeners();
  }

  Future<void> refreshPosEntitlement(String entitlementExpiresAt) async {
    _posEntitlementExpiresAt = entitlementExpiresAt;
    _posLocalLocked = false;
    await _saveSetting('posEntitlementExpiresAt', entitlementExpiresAt);
    await _saveSetting('posLocalLocked', false);
    notifyListeners();
  }

  Future<void> lockPosLocal({required bool locked}) async {
    _posLocalLocked = locked;
    await _saveSetting('posLocalLocked', locked);
    if (locked) {
      await clearCloudSession();
    }
    notifyListeners();
  }

  // Printer settings setters
  void setSelectedPrinterName(String? name) {
    _selectedPrinterName = name;
    _saveSetting('selectedPrinterName', name);
    notifyListeners();
  }

  void setCashierReceiptPaper(String paper) {
    final next = paper == cashierReceiptPaperThermal80
        ? cashierReceiptPaperThermal80
        : cashierReceiptPaperA4;
    if (_cashierReceiptPaper == next) return;
    _cashierReceiptPaper = next;
    _saveSetting('cashierReceiptPaper', next);
    notifyListeners();
  }

  void setLabelSizeMm(double widthMm, double heightMm) {
    _labelWidthMm = widthMm;
    _labelHeightMm = heightMm;
    _saveSetting('labelWidthMm', widthMm);
    _saveSetting('labelHeightMm', heightMm);
    notifyListeners();
  }

  void setShowProductNameOnLabel(bool value) {
    _showProductNameOnLabel = value;
    _saveSetting('showProductNameOnLabel', value);
    notifyListeners();
  }

  void setPdfAutoDeleteInterval(PdfAutoDeleteInterval interval) {
    _pdfAutoDeleteInterval = interval;
    _saveSetting('pdfAutoDeleteInterval', interval.index);
    notifyListeners();
  }

  void _updateLastPdfCleanup() {
    _lastPdfCleanup = DateTime.now();
    _saveSetting('lastPdfCleanup', _lastPdfCleanup!.millisecondsSinceEpoch);
  }

  // Clean up old PDF files based on auto-delete interval
  Future<void> cleanupOldPdfs() async {
    if (_pdfAutoDeleteInterval == PdfAutoDeleteInterval.none) {
      return; // No auto-delete
    }

    try {
      final appDocumentsDirectory = await getApplicationDocumentsDirectory();
      final baseDir = Directory(path.join(appDocumentsDirectory.path, 'cashier system reports'));
      
      if (!await baseDir.exists()) {
        return; // No PDF directory exists
      }

      final now = DateTime.now();
      Duration deleteThreshold;

      switch (_pdfAutoDeleteInterval) {
        case PdfAutoDeleteInterval.oneDay:
          deleteThreshold = const Duration(days: 1);
          break;
        case PdfAutoDeleteInterval.sevenDays:
          deleteThreshold = const Duration(days: 7);
          break;
        case PdfAutoDeleteInterval.oneMonth:
          deleteThreshold = const Duration(days: 30);
          break;
        case PdfAutoDeleteInterval.threeMonths:
          deleteThreshold = const Duration(days: 90);
          break;
        case PdfAutoDeleteInterval.oneYear:
          deleteThreshold = const Duration(days: 365);
          break;
        default:
          return; // None or unknown
      }

      // Get all PDF files in all subdirectories
      final List<FileSystemEntity> allFiles = [];
      await for (final entity in baseDir.list(recursive: true)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.pdf')) {
          allFiles.add(entity);
        }
      }

      // Delete files older than threshold
      for (final file in allFiles) {
        final fileStat = await file.stat();
        final fileAge = now.difference(fileStat.modified);
        
        if (fileAge > deleteThreshold) {
          try {
            await file.delete();
          } catch (e) {
            // Ignore individual file deletion errors
          }
        }
      }

      _updateLastPdfCleanup();
    } catch (e) {
      // Ignore cleanup errors
    }
  }

  // --- Live NRX exchange rates (Sulaymaniyah / Erbil) ---
  // API: https://nrx.vercel.app/api/exchange-rates?city=sulaymaniyah|erbil
  Future<bool> fetchLatestUsdToIqdRate({String? primaryUrl}) async {
    if (_isFetchingRate) return false;
    _isFetchingRate = true;
    notifyListeners();
    bool success = false;
    try {
      success = await _fetchNrxCity(_exchangeRateCity);
      final peer = _exchangeRateCity == ExchangeRateCity.sulaymaniyah
          ? ExchangeRateCity.erbil
          : ExchangeRateCity.sulaymaniyah;
      unawaited(_fetchNrxCity(peer, applyAsPrimary: false));
    } catch (e) {
      debugPrint('Exchange rate fetch failed: $e');
    } finally {
      _isFetchingRate = false;
      notifyListeners();
    }

    if (success) {
      _consecutiveRateFailures = 0;
      _lastGoodUsdToIqd = _usdToIqd;
      if (_lastGoodUsdToIqd != null) {
        _saveSetting('lastGoodUsdToIqd', _lastGoodUsdToIqd);
      }
    } else {
      _consecutiveRateFailures++;
      debugPrint(
        'NRX rate fetch failed (#$_consecutiveRateFailures); keeping ${_lastGoodUsdToIqd ?? _usdToIqd}',
      );
    }
    return success;
  }

  /// Fetch both cities (used by rates board open / refresh all).
  Future<void> refreshAllCityRates() async {
    await Future.wait([
      _fetchNrxCity(ExchangeRateCity.sulaymaniyah,
          applyAsPrimary: _exchangeRateCity == ExchangeRateCity.sulaymaniyah),
      _fetchNrxCity(ExchangeRateCity.erbil,
          applyAsPrimary: _exchangeRateCity == ExchangeRateCity.erbil),
    ]);
    notifyListeners();
  }

  Future<bool> _fetchNrxCity(
    ExchangeRateCity city, {
    bool applyAsPrimary = true,
  }) async {
    final url = '$_nrxBaseUrl?city=${city.apiParam}';
    try {
      final resp = await http.get(
        Uri.parse(url),
        headers: {'Accept': 'application/json', 'User-Agent': 'LaniCenter-POS'},
      ).timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        debugPrint('NRX ${city.apiParam} status ${resp.statusCode}');
        return false;
      }
      final map = _tryDecode(resp.body);
      if (map == null) return false;
      final ratesRaw = map['rates'];
      if (ratesRaw is! Map) return false;

      final rates = <String, double>{};
      ratesRaw.forEach((k, v) {
        if (v is num) rates[k.toString()] = v.toDouble();
      });
      final iqd = rates['IQD'];
      if (iqd == null || iqd < 500 || iqd > 5000) {
        debugPrint('NRX IQD missing/out of range: $iqd');
        return false;
      }

      final updatedAtIso = map['updatedAt']?.toString();
      _cityAllRates[city] = rates;
      _cityIqdRates[city] = iqd;
      _cityUpdatedAt[city] =
          DateTime.tryParse(updatedAtIso ?? '') ?? DateTime.now();

      if (applyAsPrimary) {
        _liveRates = rates;
        _liveRatesCityLabel = map['city']?.toString() ?? city.apiParam;
        await _applyUsdToIqdParsed(iqd, updatedAtIso: updatedAtIso);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('liveExchangeRatesJson', jsonEncode(rates));
        await prefs.setString('liveRatesCityLabel', _liveRatesCityLabel!);
        debugPrint(
          'NRX ${city.apiParam}: 1 USD = ${iqd.toStringAsFixed(2)} IQD (${rates.length} currencies)',
        );
      }
      return true;
    } catch (e) {
      debugPrint('NRX ${city.apiParam} fetch failed: $e');
      return false;
    }
  }

  Future<void> _applyUsdToIqdParsed(double parsed, {String? updatedAtIso}) async {
    final now = DateTime.now();
    _usdToIqd = parsed;
    _usdToIqdRaw = parsed.toStringAsFixed(parsed == parsed.roundToDouble() ? 0 : 2);
    // App poll time (drives 10‑min freshness UI) — NOT the API market timestamp.
    _usdToIqdUpdatedAt = now;
    if (updatedAtIso != null) {
      _rateMarketUpdatedAt = DateTime.tryParse(updatedAtIso) ?? _rateMarketUpdatedAt;
    }
    _lastGoodUsdToIqd = parsed;
    await _saveSetting('usdToIqd', _usdToIqd, notify: false);
    await _saveSetting('usdToIqdRaw', _usdToIqdRaw, notify: false);
    await _saveSetting('lastGoodUsdToIqd', parsed, notify: false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('usdToIqdUpdatedAt', now.millisecondsSinceEpoch);
    if (_rateMarketUpdatedAt != null) {
      await prefs.setInt(
        'rateMarketUpdatedAt',
        _rateMarketUpdatedAt!.millisecondsSinceEpoch,
      );
    }
    notifyListeners();
  }

  Map<String, dynamic>? _tryDecode(String source) {
    try {
      if (source.isEmpty || !source.trimLeft().startsWith('{')) return null;
      return Map<String, dynamic>.from(jsonDecode(source));
    } catch (_) {
      return null;
    }
  }

  /// Starts immediate NRX fetch, then polls exactly every [rateRefreshInterval] (10 min).
  /// Idempotent: calling again while a timer is already running does nothing.
  void _startAutoRateRefresh() {
    if (_rateAutoRefreshTimer != null && _rateAutoRefreshTimer!.isActive) {
      debugPrint('NRX auto-refresh already running. Skip re-arm');
      return;
    }
    _rateAutoRefreshTimer?.cancel();
    _rateAutoRefreshTimer = null;
    unawaited(fetchLatestUsdToIqdRate());
    _rateAutoRefreshTimer = Timer.periodic(rateRefreshInterval, (_) async {
      debugPrint(
        'NRX auto-refresh tick (every ${rateRefreshInterval.inMinutes} min)',
      );
      final ok = await fetchLatestUsdToIqdRate();
      if (!ok && _consecutiveRateFailures >= 5) {
        debugPrint('NRX: pausing auto-refresh briefly after repeated failures.');
        _rateAutoRefreshTimer?.cancel();
        _rateAutoRefreshTimer = null;
        Future.delayed(rateRefreshInterval, () {
          if (_autoRateEnabled &&
              (_rateAutoRefreshTimer == null || !_rateAutoRefreshTimer!.isActive)) {
            _startAutoRateRefresh();
          }
        });
      }
    });
    debugPrint(
      'NRX auto-refresh armed: every ${rateRefreshInterval.inMinutes} minutes',
    );
  }

  String? get phoneNumber => _phoneNumber;
  set phoneNumber(String? value) {
    if (_phoneNumber != value) {
      _phoneNumber = value;
      _saveSetting('phoneNumber', value);
      notifyListeners();
    }
  }

  String? get email => _email;
  set email(String? value) {
    if (_email != value) {
      _email = value;
      _saveSetting('email', value);
      notifyListeners();
    }
  }

}