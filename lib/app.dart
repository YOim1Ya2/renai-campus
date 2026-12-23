import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_state.dart';
import 'features/shell/home_shell.dart';
import 'theme/app_theme.dart';

class RenaiApp extends StatelessWidget {
  const RenaiApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: state,
    builder: (context, _) => MaterialApp(
      title: '仁爱校园',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(
        state.palette.name,
        MediaQuery.disableAnimationsOf(context),
      ),
      darkTheme: AppTheme.dark(
        state.palette.name,
        MediaQuery.disableAnimationsOf(context),
      ),
      themeMode: ThemeMode.system,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: HomeShell(state: state),
    ),
  );
}
