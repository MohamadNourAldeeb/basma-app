import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'core/theme/theme.dart';
import 'core/theme/tokens.dart';
import 'features/assistant/assistant_settings.dart';
import 'features/auth/login_screen.dart';
import 'features/server/server_settings_screen.dart';
import 'features/shell/home_shell.dart';
import 'state/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: BasmaColors.surface,
  ));
  final session = Session();
  final assistant = AssistantConfig();
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: session),
      ChangeNotifierProvider.value(value: assistant),
    ],
    child: const BasmaApp(),
  ));
  await Future.wait([session.init(), assistant.load()]);
}

final rootNavigator = GlobalKey<NavigatorState>();

class BasmaApp extends StatelessWidget {
  const BasmaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: rootNavigator,
      title: 'بصمة',
      debugShowCheckedModeBanner: false,
      theme: buildBasmaTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Caps system font scaling so the layouts from the design stay intact
      // while still honouring accessibility text sizes.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 1, maxScaleFactor: 1.3)),
          child: child!,
        );
      },
      home: const _Gate(),
    );
  }
}

/// Picks the root screen from the session state. Changing server or a
/// failed token refresh resets the whole navigation stack.
class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  Object? _last;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final now = (s.status, s.serverUrl, s.user?.id);
    if (_last != null && _last != now && s.status != SessionStatus.loggedIn) {
      // Session ended (logout, expired token, server switch): drop every
      // screen that may still show personal data.
      WidgetsBinding.instance.addPostFrameCallback((_) => rootNavigator.currentState?.popUntil((r) => r.isFirst));
    }
    _last = now;
    final Widget child = switch (s.status) {
      SessionStatus.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
      SessionStatus.noServer => const ServerSettingsScreen(firstRun: true),
      SessionStatus.loggedOut => const LoginScreen(),
      SessionStatus.loggedIn => HomeShell(key: ValueKey('${s.serverUrl}|${s.user?.id}|${s.user?.role}')),
    };
    return AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: KeyedSubtree(key: ValueKey(s.status), child: child));
  }
}
