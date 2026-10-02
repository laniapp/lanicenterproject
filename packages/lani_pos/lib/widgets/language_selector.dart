import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../helpers/app_localizations.dart';

class LanguageSelector extends StatelessWidget {
  const LanguageSelector({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LanguageProvider>(
      builder: (context, languageProvider, child) {
        final loc = AppLocalizations.of(context);
        return PopupMenuButton<String>(
          icon: const Icon(Icons.language),
          tooltip: loc?.translate('language_settings') ?? 'Select Language',
          onSelected: (String languageCode) {
            languageProvider.setLanguage(languageCode);
          },
          itemBuilder: (BuildContext context) {
            return languageProvider.supportedLanguageCodes.map((String languageCode) {
              final isSelected = languageProvider.locale.languageCode == languageCode;
              return PopupMenuItem<String>(
                value: languageCode,
                child: Row(
                  children: [
                    if (isSelected) const Icon(Icons.check, size: 16),
                    if (isSelected) const SizedBox(width: 8),
                    Text(
                      languageProvider.getLanguageName(languageCode),
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              );
            }).toList();
          },
        );
      },
    );
  }
}
