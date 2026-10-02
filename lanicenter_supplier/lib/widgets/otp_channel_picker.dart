import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// OTPIQ channel chips: Telegram preferred, WhatsApp fallback. No SMS.
const kOtpChannelsAll = ['telegram', 'whatsapp'];
const kOtpChannelsLoginBuyerSupplier = ['telegram', 'whatsapp'];
const _prefsKey = 'otpChannel';
const _defaultChannel = 'telegram';

class OtpChannelNotifier extends StateNotifier<String> {
  OtpChannelNotifier() : super(_defaultChannel) {
    _restore();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = (prefs.getString(_prefsKey) ?? _defaultChannel).toLowerCase();
    state = kOtpChannelsAll.contains(raw) ? raw : _defaultChannel;
  }

  Future<void> setChannel(String channel) async {
    final next = kOtpChannelsAll.contains(channel) ? channel : _defaultChannel;
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, next);
  }
}

final otpChannelProvider =
    StateNotifierProvider<OtpChannelNotifier, String>((ref) {
  return OtpChannelNotifier();
});

/// Horizontal chips for Telegram / WhatsApp (OTPIQ).
class OtpChannelPicker extends ConsumerWidget {
  const OtpChannelPicker({
    super.key,
    this.enabled = true,
    this.channels = kOtpChannelsAll,
  });

  final bool enabled;
  final List<String> channels;

  static String _labelKey(String id) {
    switch (id) {
      case 'telegram':
        return 'otp_telegram';
      case 'whatsapp':
      default:
        return 'otp_whatsapp';
    }
  }

  static String _asset(String id) {
    switch (id) {
      case 'telegram':
        return 'assets/icons/otp-telegram.png';
      case 'whatsapp':
      default:
        return 'assets/icons/otp-whatsapp.png';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final selectedRaw = ref.watch(otpChannelProvider);
    final allowed = channels.isEmpty ? kOtpChannelsAll : channels;
    final selected =
        allowed.contains(selectedRaw) ? selectedRaw : allowed.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.tr('otp_channel'),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: LaniColors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final id in allowed)
              LaniSelectChip(
                enabled: enabled,
                selected: selected == id,
                label: strings.tr(_labelKey(id)),
                onTap: () =>
                    ref.read(otpChannelProvider.notifier).setChannel(id),
                leading: Image.asset(
                  _asset(id),
                  width: 20,
                  height: 20,
                  cacheWidth: 60,
                  cacheHeight: 60,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Icon(
                    FLucideIcons.messageCircle,
                    size: 16,
                    color: selected == id
                        ? LaniColors.primary
                        : LaniColors.textMuted,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
