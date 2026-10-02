import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import './auth_screen.dart';
import '../widgets/elegant_logo_animation.dart';
import '../helpers/responsive.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigateToNextScreen();
  }

  void _navigateToNextScreen() async {
    await Future.delayed(const Duration(milliseconds: 2500));
    if (mounted) {
      Navigator.pushReplacementNamed(context, AuthScreen.routeName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark
        ? LaniOcean.darkCanvas
        : Color.lerp(LaniPos.primarySoft, LaniOcean.surface2, 0.35)!;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Center(
          child: LaniFadeRise(
            duration: LaniMotion.dramatic,
            offset: 0.04,
            child: ElegantLogoAnimation(
              size: AppResponsive.splashLogoSize(context),
            ),
          ),
        ),
      ),
    );
  }
}
