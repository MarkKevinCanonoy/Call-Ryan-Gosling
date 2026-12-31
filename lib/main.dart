import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'dev/phone_preview_shell.dart';
import 'screens/main_shell.dart';
import 'state/app_controller.dart';
import 'theme/suno_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  final isDesktop =
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  if (!isDesktop) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: SunoTokens.surfaceBlack,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
  }

  final controller = AppController();
  await controller.init();

  if (isDesktop) {
    runApp(
      PhonePreviewShell(
        controller: controller,
        child: AniUiApp(controller: controller, showLaunchSplash: true),
      ),
    );
  } else {
    runApp(AniUiApp(controller: controller, showLaunchSplash: true));
  }
}

class AniUiApp extends StatelessWidget {
  final AppController controller;
  final bool showLaunchSplash;

  const AniUiApp({
    super.key,
    required this.controller,
    this.showLaunchSplash = false,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Call Ryan Gosling',
      debugShowCheckedModeBanner: false,
      theme: SunoTokens.buildTheme(),
      home: showLaunchSplash
          ? _LaunchSplashGate(controller: controller)
          : MainShell(controller: controller),
    );
  }
}

/// Shows inside-app-icon.jpg for ~1.6s on launch, then cross-fades cleanly into the app.
class _LaunchSplashGate extends StatefulWidget {
  final AppController controller;

  const _LaunchSplashGate({required this.controller});

  @override
  State<_LaunchSplashGate> createState() => _LaunchSplashGateState();
}

class _LaunchSplashGateState extends State<_LaunchSplashGate> {
  bool _showSplash = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _showSplash = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        MainShell(controller: widget.controller),
        IgnorePointer(
          ignoring: !_showSplash,
          child: AnimatedOpacity(
            opacity: _showSplash ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            child: ColoredBox(
              color: SunoTokens.surfaceBlack,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(SunoTokens.rXxl),
                      child: Image.asset(
                        'assets/icon/inside-app-icon.jpg',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
