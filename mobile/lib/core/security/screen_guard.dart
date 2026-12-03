import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Blocks screenshots / screen recording and hides content in the recent-apps
/// switcher on Android (FLAG_SECURE) while a sensitive screen is visible.
/// Implemented in android/.../MainActivity.kt. A counter keeps the flag on
/// while any guarded screen is still mounted.
class ScreenGuard extends StatefulWidget {
  const ScreenGuard({super.key, required this.child});
  final Widget child;

  static const _ch = MethodChannel('basma/screen_guard');
  static int _depth = 0;

  static Future<void> _set(bool on) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod(on ? 'enable' : 'disable');
    } catch (_) {/* not fatal */}
  }

  @override
  State<ScreenGuard> createState() => _ScreenGuardState();
}

class _ScreenGuardState extends State<ScreenGuard> {
  @override
  void initState() {
    super.initState();
    if (ScreenGuard._depth++ == 0) ScreenGuard._set(true);
  }

  @override
  void dispose() {
    if (--ScreenGuard._depth == 0) ScreenGuard._set(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
