import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_state.dart';
import 'core/ui/actions.dart';
import 'core/ui/cold_start_reveal.dart';
import 'core/ui/dot_matrix_loader.dart';
import 'core/ui/paper_haptics.dart';
import 'core/ui/reduced_glass.dart';
import 'core/ui/theme_shockwave_overlay.dart';
import 'features/auth/tjrac_login_screen.dart';
import 'features/shell/home_shell.dart';
import 'theme/app_theme.dart';

class RenaiApp extends StatelessWidget {
  const RenaiApp({
    super.key,
    required this.state,
    this.firstSyncTimeout = const Duration(seconds: 5),
  });
  final AppState state;
  final Duration firstSyncTimeout;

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
            statusBarIconBrightness: effectiveDark
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: effectiveDark
                ? Brightness.dark
                : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: effectiveDark
                ? Brightness.light
                : Brightness.dark,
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
        home: ColdStartReveal(
          child: _StartupPage(
            state: state,
            firstSyncTimeout: firstSyncTimeout,
          ),
        ),
      );
    },
  );
}

enum _StartupStage { login, syncing, home }

class _StartupPage extends StatefulWidget {
  const _StartupPage({
    required this.state,
    required this.firstSyncTimeout,
  });
  final AppState state;
  final Duration firstSyncTimeout;

  @override
  State<_StartupPage> createState() => _StartupPageState();
}

class _StartupPageState extends State<_StartupPage> {
  // AppState.load has finished. Check once: in-app sign-in clears the old
  // session before pushing its own route and must not replace the shell.
  late final bool _isFirstLogin =
      !widget.state.hasSession && !widget.state.sessionExpired;
  late _StartupStage _stage =
      (!widget.state.hasSession || widget.state.sessionExpired)
      ? _StartupStage.login
      : _StartupStage.home;
  bool _pendingOnboardingOverview = false;
  Timer? _syncTimeoutTimer;

  @override
  void dispose() {
    _syncTimeoutTimer?.cancel();
    super.dispose();
  }

  void _enterHome() {
    if (_stage != _StartupStage.login) return;
    if (_isFirstLogin) {
      _pendingOnboardingOverview = !widget.state.onboardingOverviewSeen;
      setState(() => _stage = _StartupStage.syncing);
      _runFirstLoginSync();
      return;
    }
    setState(() => _stage = _StartupStage.home);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refreshAfterLogin(context, widget.state);
    });
  }

  void _runFirstLoginSync() {
    _syncTimeoutTimer?.cancel();
    _syncTimeoutTimer = Timer(widget.firstSyncTimeout, _finishFirstSync);
    final syncFuture = widget.state.refreshAll().catchError((_) {});
    unawaited(syncFuture.whenComplete(_finishFirstSync));
  }

  void _finishFirstSync() {
    if (!mounted || _stage != _StartupStage.syncing) return;
    _syncTimeoutTimer?.cancel();
    _syncTimeoutTimer = null;
    PaperHaptics.confirm();
    setState(() => _stage = _StartupStage.home);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final Widget child = switch (_stage) {
      _StartupStage.login => TjracLoginScreen(
        key: const ValueKey('startup-login'),
        state: widget.state,
        showWelcome: _isFirstLogin,
        onSignedIn: _enterHome,
      ),
      _StartupStage.syncing => const _FirstSyncScreen(
        key: ValueKey('first-sync-transition'),
      ),
      _StartupStage.home => HomeShell(
        key: const ValueKey('startup-home'),
        state: widget.state,
        showOnboardingOverview: _pendingOnboardingOverview,
      ),
    };

    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: child,
    );
  }
}

class _FirstSyncScreen extends StatelessWidget {
  const _FirstSyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final paper = dark
        ? (colors.surface.computeLuminance() < 0.08
              ? colors.surface
              : const Color(0xFF141413))
        : (colors.surface.computeLuminance() > 0.85
              ? colors.surface
              : const Color(0xFFF6F5F0));
    final ink = dark ? const Color(0xFFF5F4EF) : const Color(0xFF181816);
    final muted = dark ? const Color(0xFF9E9B94) : const Color(0xFF6E6C66);

    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DotMatrixLoader(size: 32, color: ink),
                const SizedBox(height: 20),
                Text(
                  '正在同步课表、成绩与考试…',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '马上为你准备好今日校园',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: muted,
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
