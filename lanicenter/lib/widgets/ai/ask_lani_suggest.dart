import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';

String askLaniClip(String raw) {
  final text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.length <= 80) return text;
  return text.substring(0, 80);
}

/// Circular Ask Lani control plus a suggestion that matches this screen.
class AskLaniSuggest extends ConsumerWidget {
  const AskLaniSuggest({
    super.key,
    required this.suggestionKey,
    this.vars,
    this.padding = EdgeInsets.zero,
  });

  final String suggestionKey;
  final Map<String, String>? vars;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final scheme = Theme.of(context).colorScheme;
    final suggestion = s.tr(suggestionKey, vars);
    return Padding(
      padding: padding,
      child: LaniSpringTap(
        onTap: () {
          LaniMotion.lightHaptic();
          final prompt = suggestion.trim();
          if (prompt.isEmpty || prompt == suggestionKey) {
            context.push('/ai');
            return;
          }
          context.push(
            Uri(path: '/ai', queryParameters: {'ask': prompt}).toString(),
          );
        },
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  FLucideIcons.messageCircle,
                  size: 20,
                  color: scheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                suggestion,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
