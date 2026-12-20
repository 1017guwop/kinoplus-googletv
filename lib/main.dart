import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_shader/liquid_glass_shader.dart';
import 'package:media_kit/media_kit.dart';

import 'screens/main_shell.dart';
import 'services/app_state.dart';
import 'services/audio_now_playing_service.dart';
import 'services/storage_service.dart';
import 'theme/netflix_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  await StorageService.applyPreferredOrientation(forceLandscape: true);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  await AudioNowPlayingService.instance.init();

  final appState = AppState();
  await appState.init();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: NetflixTheme.bgBlack,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(KinoPlusApp(appState: appState));
}

class _TvScrollBehavior extends MaterialScrollBehavior {
  const _TvScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}

class KinoPlusApp extends StatelessWidget {
  final AppState appState;

  const KinoPlusApp({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return AppStateScope(
      notifier: appState,
      child: Shortcuts(
        shortcuts: <ShortcutActivator, Intent>{
          const SingleActivator(LogicalKeyboardKey.select):
              const ActivateIntent(),
          const SingleActivator(LogicalKeyboardKey.numpadEnter):
              const ActivateIntent(),
          const SingleActivator(LogicalKeyboardKey.gameButtonA):
              const ActivateIntent(),
        },
        child: MaterialApp(
          title: 'KinoPlus TV',
          debugShowCheckedModeBanner: false,
          theme: NetflixTheme.darkTheme,
          scrollBehavior: const _TvScrollBehavior(),
          builder: (context, child) => GlassScope(
            style: GlassStyle.clear,
            theme: GlassThemeData.dark(),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const _KinoPlusRootWithSplash(),
        ),
      ),
    );
  }
}

class _KinoPlusRootWithSplash extends StatefulWidget {
  const _KinoPlusRootWithSplash();

  @override
  State<_KinoPlusRootWithSplash> createState() =>
      _KinoPlusRootWithSplashState();
}

class _KinoPlusRootWithSplashState extends State<_KinoPlusRootWithSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _splashRemoved = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _splashRemoved = true);
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const MainShell(),
        if (!_splashRemoved)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  final t = _ctrl.value;
                  final enterT = Curves.easeOutCubic.transform(
                    (t / 0.58).clamp(0.0, 1.0).toDouble(),
                  );
                  final exitT = Curves.easeOutCubic.transform(
                    ((t - 0.70) / 0.30).clamp(0.0, 1.0).toDouble(),
                  );

                  final blur = (1.0 - enterT) * 10.0;
                  final scale = 0.88 + (1.04 - 0.88) * enterT;
                  final layerOpacity = (1.0 - exitT).clamp(0.0, 1.0).toDouble();
                  final logoOpacity = enterT.clamp(0.0, 1.0).toDouble();

                  return Opacity(
                    opacity: layerOpacity,
                    child: ColoredBox(
                      color: NetflixTheme.bgBlack,
                      child: Center(
                        child: Opacity(
                          opacity: logoOpacity,
                          child: Transform.scale(
                            scale: scale,
                            child: ImageFiltered(
                              imageFilter: ImageFilter.blur(
                                sigmaX: blur,
                                sigmaY: blur,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    width: 176,
                                    height: 176,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFFE50914)
                                              .withValues(alpha: 0.28),
                                          blurRadius: 72,
                                          spreadRadius: 14,
                                        ),
                                        BoxShadow(
                                          color: const Color(0xFFFF7A00)
                                              .withValues(alpha: 0.16),
                                          blurRadius: 56,
                                          spreadRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ),
                                  ClipPath(
                                    clipper: ShapeBorderClipper(
                                      shape: ContinuousRectangleBorder(
                                        borderRadius: BorderRadius.circular(68),
                                      ),
                                    ),
                                    child: SizedBox(
                                      width: 136,
                                      height: 136,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          ShaderMask(
                                            shaderCallback: (rect) =>
                                                const RadialGradient(
                                              colors: [
                                                Colors.white,
                                                Colors.white,
                                                Color(0xB3FFFFFF),
                                                Colors.transparent,
                                              ],
                                              stops: [0.0, 0.56, 0.82, 1.0],
                                            ).createShader(rect),
                                            blendMode: BlendMode.dstIn,
                                            child: Image.asset(
                                              'assets/icon.png',
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: RadialGradient(
                                                colors: [
                                                  Colors.transparent,
                                                  Colors.black
                                                      .withValues(alpha: 0.52),
                                                ],
                                                stops: const [0.60, 1.0],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}