import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:window_manager/window_manager.dart';

import '../services/server_host_control.dart';
import '../helpers/platform_capabilities.dart';

/// Beautiful desktop Server Manager — run / restart / stop API + tunnel.
class ServerManagerScreen extends StatefulWidget {
  static const routeName = '/server-manager';
  static const argFlag = '--server-manager';

  final bool standaloneWindow;
  const ServerManagerScreen({super.key, this.standaloneWindow = false});

  @override
  State<ServerManagerScreen> createState() => _ServerManagerScreenState();
}

class _ServerManagerScreenState extends State<ServerManagerScreen>
    with SingleTickerProviderStateMixin {
  final _host = ServerHostControl.instance;
  Map<String, dynamic>? _snap;
  String? _log;
  bool _busy = false;
  Timer? _timer;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_busy) _refresh(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!silent) setState(() => _busy = true);
    try {
      final s = await _host.snapshot();
      if (!mounted) return;
      setState(() {
        _snap = s;
        if (!silent) _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _log = e.toString();
        _busy = false;
      });
    }
  }

  Future<void> _run(String label, Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _log = '$label…';
    });
    try {
      final msg = await action();
      await _refresh(silent: true);
      if (!mounted) return;
      setState(() {
        _log = msg;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _log = e.toString();
        _busy = false;
      });
    }
  }

  Color _stateColor(String? state) {
    switch (state) {
      case 'active':
        return LaniOcean.success;
      case 'activating':
      case 'reloading':
        return LaniOcean.warning;
      case 'failed':
        return LaniOcean.danger;
      default:
        return LaniOcean.mutedSoft;
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = _snap?['api']?.toString() ?? '…';
    final localOk = _snap?['localOk'] == true;
    final publicOk = _snap?['publicOk'] == true;
    final publicState = publicOk ? 'active' : 'inactive';

    return Scaffold(
      body: LaniFadeRise(
        child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              LaniOcean.darkCanvas,
              LaniPos.railActive,
              LaniOcean.darkSurface,
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Soft atmosphere orbs
              Positioned(
                top: -80,
                right: -40,
                child: FadeTransition(
                  opacity: Tween(begin: 0.25, end: 0.55).animate(_pulse),
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          LaniPos.accent.withValues(alpha: 0.35),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -60,
                left: -30,
                child: FadeTransition(
                  opacity: Tween(begin: 0.2, end: 0.45).animate(_pulse),
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          LaniPos.primary.withValues(alpha: 0.28),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      standalone: widget.standaloneWindow,
                      busy: _busy,
                      onRefresh: () => _refresh(),
                      onClose: () async {
                        if (widget.standaloneWindow &&
                            PosPlatform.supportsWindowChrome) {
                          await windowManager.close();
                        } else if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    const SizedBox(height: 22),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: _ServiceTile(
                                          title: 'POS API',
                                          subtitle: 'lanicenter-pos-api · :3000',
                                          state: api,
                                          color: _stateColor(api),
                                          icon: Icons.dns_rounded,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: _ServiceTile(
                                          title: 'Public proxy',
                                          subtitle: 'api.lanicenter.com/api/pos',
                                          state: publicState,
                                          color: _stateColor(publicState),
                                          icon: Icons.cloud_outlined,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Expanded(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: _HealthTile(
                                          title: 'Local health',
                                          ok: localOk,
                                          detail: localOk
                                              ? 'http://127.0.0.1:3000/health'
                                              : 'Unreachable',
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: _HealthTile(
                                          title: 'Public health',
                                          ok: publicOk,
                                          detail: publicOk
                                              ? 'https://api.lanicenter.com/api/pos'
                                              : 'Tunnel / DNS issue',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 4,
                            child: _GlassPanel(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Controls',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Start, restart, or shut down the hosting server from this window.',
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.65),
                                      fontSize: 13,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  _ActionButton(
                                    label: 'Start server',
                                    icon: Icons.play_arrow_rounded,
                                    gradient: const [LaniOcean.success, Color(0xFF047857)],
                                    enabled: !_busy,
                                    onTap: () => _run('Starting', _host.startAll),
                                  ),
                                  const SizedBox(height: 10),
                                  _ActionButton(
                                    label: 'Restart (rebuild + restart)',
                                    icon: Icons.restart_alt_rounded,
                                    gradient: const [LaniPos.accent, LaniPos.primary],
                                    enabled: !_busy,
                                    onTap: () => _run('Restarting', () => _host.restartAll()),
                                  ),
                                  const SizedBox(height: 10),
                                  _ActionButton(
                                    label: 'Stop / shutdown',
                                    icon: Icons.stop_circle_outlined,
                                    gradient: const [LaniOcean.danger, LaniStaff.primaryDeep],
                                    enabled: !_busy,
                                    onTap: () async {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          backgroundColor: LaniOcean.darkSurface,
                                          title: const Text('Stop server?',
                                              style: TextStyle(color: Colors.white)),
                                          content: Text(
                                            'Phones and PCs will lose live sync until you start it again.',
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.75),
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(ctx, false),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              onPressed: () => Navigator.pop(ctx, true),
                                              child: const Text('Stop'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok == true) {
                                        await _run('Stopping', _host.stopAll);
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 10),
                                  _ActionButton(
                                    label: 'Refresh status',
                                    icon: Icons.refresh_rounded,
                                    gradient: const [LaniOcean.muted, LaniOcean.ink2],
                                    enabled: !_busy,
                                    onTap: () => _refresh(),
                                  ),
                                  const Spacer(),
                                  if (_busy)
                                    const LinearProgressIndicator(
                                      minHeight: 3,
                                      color: LaniPos.accent,
                                      backgroundColor: Colors.white12,
                                    ),
                                  if (_log != null) ...[
                                    const SizedBox(height: 12),
                                    Container(
                                      constraints: const BoxConstraints(maxHeight: 120),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.white12),
                                      ),
                                      child: SingleChildScrollView(
                                        child: Text(
                                          _log!,
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.85),
                                            fontFamily: 'monospace',
                                            fontSize: 12,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.standalone,
    required this.busy,
    required this.onRefresh,
    required this.onClose,
  });

  final bool standalone;
  final bool busy;
  final VoidCallback onRefresh;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              colors: [LaniPos.accent, LaniPos.primary],
            ),
            boxShadow: [
              BoxShadow(
                color: LaniPos.accent.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(Icons.terminal_rounded, color: Colors.white),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Server Manager',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              Text(
                'Lani POS hosting · API & tunnel',
                style: TextStyle(color: LaniOcean.mutedSoft, fontSize: 13),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: busy ? null : onRefresh,
          icon: const Icon(Icons.refresh, color: Colors.white70),
        ),
        IconButton(
          tooltip: standalone ? 'Close window' : 'Back',
          onPressed: onClose,
          icon: Icon(
            standalone ? Icons.close_rounded : Icons.arrow_back_rounded,
            color: Colors.white70,
          ),
        ),
      ],
    );
  }
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: Colors.white.withValues(alpha: 0.06),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.title,
    required this.subtitle,
    required this.state,
    required this.color,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final String state;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return _GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 28),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                ),
                child: Text(
                  state.toUpperCase(),
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _HealthTile extends StatelessWidget {
  const _HealthTile({
    required this.title,
    required this.ok,
    required this.detail,
  });

  final String title;
  final bool ok;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final color = ok ? LaniOcean.success : LaniOcean.danger;
    return _GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ok ? Icons.favorite : Icons.heart_broken, color: color),
              const SizedBox(width: 8),
              Text(
                ok ? 'Healthy' : 'Down',
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const Spacer(),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.gradient,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final List<Color> gradient;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(colors: gradient),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: gradient.last.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Opacity(
            opacity: enabled ? 1 : 0.45,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimal app shell used when launched with `--server-manager`.
class ServerManagerApp extends StatelessWidget {
  const ServerManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Lani POS Server Manager',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'NotoKufiArabic',
        colorScheme: const ColorScheme.dark(
          primary: LaniPos.primary,
          secondary: LaniPos.accent,
          surface: LaniOcean.darkCanvas,
        ),
      ),
      home: const ServerManagerScreen(standaloneWindow: true),
    );
  }
}
