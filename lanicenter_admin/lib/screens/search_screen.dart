import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/models/organization.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/screens/sellers_screen.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _q = TextEditingController();
  List<Organization>? _results;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final q = GoRouterState.of(context).uri.queryParameters['q'];
      if (q == null || q.trim().isEmpty) return;
      _q.text = q.trim();
      _run();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final q = _q.text.trim();
    if (q.length < 2) {
      setState(() => _results = []);
      showLaniErrorToast(context, s?.tr('search_min') ?? '');
      return;
    }
    setState(() => _busy = true);
    try {
      final list = await ref.read(platformApiProvider).search(q);
      setState(() => _results = list);
    } catch (e) {
      if (mounted) showLaniErrorToast(context, ApiErrors.message(e, s));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _goOrders() {
    final q = _q.text.trim();
    if (q.isEmpty) {
      context.go('/orders');
    } else {
      context.go('/orders?q=${Uri.encodeQueryComponent(q)}');
    }
  }

  void _goBuyers() {
    final q = _q.text.trim();
    if (q.isEmpty) {
      context.go('/buyers');
    } else {
      context.go('/buyers?q=${Uri.encodeQueryComponent(q)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final s = strings.valueOrNull;
    final q = _q.text.trim();

    return AdminPage(
      title: strings.tr('search'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniFadeRise(
            child: Row(
              children: [
                Expanded(
                  child: LaniSearchField(
                    controller: _q,
                    hint: strings.tr('search_hint'),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) {
                      if (!_busy) _run();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                AdminActionSlot(
                  child: LaniPrimaryButton(
                    label: strings.tr('search'),
                    expand: false,
                    onPress: _busy ? null : _run,
                  ),
                ),
              ],
            ),
          ),
          if (q.isNotEmpty) ...[
            const SizedBox(height: 12),
            LaniFadeRise(
              delay: const Duration(milliseconds: 40),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  LaniOutlineButton(
                    expand: false,
                    label: strings.tr('search_orders_quick'),
                    onPress: _goOrders,
                  ),
                  LaniOutlineButton(
                    expand: false,
                    label: strings.tr('search_buyers_quick'),
                    onPress: _goBuyers,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Expanded(
            child: _busy
                ? const Center(child: FCircularProgress())
                : _results == null
                    ? Center(
                        child: Text(
                          strings.tr('search_min'),
                          style: TextStyle(color: LaniColors.textMuted),
                        ),
                      )
                    : _results!.isEmpty
                        ? Center(
                            child: Text(
                              strings.tr('empty'),
                              style: TextStyle(color: LaniColors.textMuted),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 16),
                            itemCount: 1,
                            itemBuilder: (_, _) => LaniTgSection(
                              margin: EdgeInsets.zero,
                              children: [
                                for (var i = 0; i < _results!.length; i++)
                                  LaniFadeRise(
                                    delay: Duration(
                                      milliseconds: 28 * i.clamp(0, 14),
                                    ),
                                    child: LaniTgCell(
                                      title: _results![i].name,
                                      subtitle:
                                          '${bizLabel(s, _results![i].businessType)} · ${_results![i].phone}',
                                      leading: LaniStatusBadge(
                                        label: strings.tr(
                                          'search_result_supplier',
                                        ),
                                        tone: LaniTone.primary,
                                      ),
                                      trailing: LaniStatusBadge(
                                        label: _results![i].isActive
                                            ? strings.tr('status_active')
                                            : strings.tr('status_suspended'),
                                        tone: _results![i].isActive
                                            ? LaniTone.success
                                            : LaniTone.danger,
                                      ),
                                      showDivider: i < _results!.length - 1,
                                      onTap: () {
                                        LaniMotion.lightHaptic();
                                        context.go(
                                          '/suppliers/${_results![i].id}',
                                        );
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
