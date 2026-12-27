import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_state.dart';
import 'core/ui/actions.dart';
import 'core/ui/cold_start_reveal.dart';
import 'core/ui/reduced_glass.dart';
import 'core/ui/theme_shockwave_overlay.dart';
import 'features/auth/tjrac_login_screen.dart';
import 'features/shell/home_shell.dart';
import 'theme/app_theme.dart';

class RenaiApp extends StatelessWidget {
  const RenaiApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: state,
    builder: (context, _) {
      // RenaiApp sits above MaterialApp, so tolerate the outer MediaQuery
      // being absent and fall back to the platform accessibility setting.
      final disableAnimations =
          MediaQuery.maybeOf(context)?.disableAnimations ??
          WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
              .disableAnimations;
      final themeMode = switch (state.themeMode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      };
      return MaterialApp(
        title: '仁爱校园',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(state.palette.name, disableAnimations),
        darkTheme: AppTheme.dark(state.palette.name, disableAnimations),
        themeMode: themeMode,
        // Instant underlying theme swap so the optical shockwave wavefront
        // reveals crisp target-mode pixels without gray crossfade trails.
        themeAnimationDuration: Duration.zero,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) {
          final effectiveDark = switch (state.themeMode) {
            AppThemeMode.system =>
              MediaQuery.platformBrightnessOf(context) == Brightness.dark,
            AppThemeMode.light => false,
            AppThemeMode.dark => true,
          };
          final overlay = SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                effectiveDark ? Brightness.light : Brightness.dark,
            statusBarBrightness:
                effectiveDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness:
                effectiveDark ? Brightness.light : Brightness.dark,
          );
          return ReducedGlassScope(
            reduced: state.reduceGlass,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              child: ThemeShockwaveHost(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
        },
        home: ColdStartReveal(child: _StartupPage(state: state)),
      );
    },
  );
}

class _StartupPage extends StatefulWidget {
  const _StartupPage({required this.state});
  final AppState state;

  @override
  State<_StartupPage> createState() => _StartupPageState();
}

class _StartupPageState extends State<_StartupPage> {
  // AppState.load has finished. Check once: in-app sign-in clears the old
  // session before pushing its own route and must not replace the shell.
  late bool _needsLogin =
      !widget.state.hasSession || widget.state.sessionExpired;

  void _enterHome() {
    if (!_needsLogin) return;
    setState(() => _needsLogin = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refreshAfterLogin(context, widget.state);
    });
  }

  @override
  Widget build(BuildContext context) => _needsLogin
      ? TjracLoginScreen(state: widget.state, onSignedIn: _enterHome)
      : HomeShell(state: widget.state);
}
