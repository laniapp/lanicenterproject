import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageProvider with ChangeNotifier {
  Locale _locale = const Locale('ckb'); // Default to Central Kurdish

  Locale get locale => _locale;

  static const Map<String, Locale> supportedLocales = {
    'ckb': Locale('ckb'), // Central Kurdish
    'ar': Locale('ar'),   // Arabic
    'en': Locale('en'),   // English
  };

  static const Map<String, String> languageNames = {
    'ckb': 'کوردی',
    'ar': 'العربية',
    'en': 'English',
  };

  LanguageProvider() {
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final languageCode = prefs.getString('language_code') ?? 'ckb';
    _locale = supportedLocales[languageCode] ?? const Locale('ckb');
    notifyListeners();
  }

  Future<void> setLanguage(String languageCode) async {
    if (supportedLocales.containsKey(languageCode)) {
      _locale = supportedLocales[languageCode]!;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('language_code', languageCode);
      notifyListeners();
    }
  }

  String getLanguageName(String languageCode) {
    return languageNames[languageCode] ?? languageCode;
  }

  List<String> get supportedLanguageCodes => supportedLocales.keys.toList();
}
