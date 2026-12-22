import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';

String askLaniClip(String raw) {
  final text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  return text.characters.take(80).toString();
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
        child: Semantics(
          button: true,
          label: s.tr('ai_assistant_title'),
          child: LaniPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(LaniSpace.sm),
                    child: Icon(
                      FLucideIcons.messageCircle,
                      size: 20,
                      color: scheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: LaniSpace.md),
                Expanded(
                  child: Text(
                    suggestion,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: LaniSpace.sm),
                LaniDirectionalIcons.chevronForward(color: scheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
