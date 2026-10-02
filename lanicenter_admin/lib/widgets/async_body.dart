import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';

class AsyncBody<T> extends ConsumerWidget {
  const AsyncBody({
    super.key,
    required this.async,
    required this.builder,
    this.onRetry,
  });

  final AsyncValue<T> async;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return async.when(
      data: builder,
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: FCircularProgress(),
        ),
      ),
      error: (e, _) {
        if (ApiErrors.isForbidden(e)) {
          return LaniEmptyBody(
            message: strings.tr('no_access'),
            icon: FLucideIcons.lock,
          );
        }
        return LaniErrorBody(
          message: ApiErrors.message(e, strings.valueOrNull),
          retryLabel: strings.tr('retry'),
          onRetry: onRetry,
        );
      },
    );
  }
}
