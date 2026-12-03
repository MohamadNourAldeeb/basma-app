import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../state/session.dart';
import '../account/account_screen.dart';
import '../audit/audit_screen.dart';
import '../history/history_screen.dart';
import '../home/dashboard_screen.dart';
import '../persons/persons_screen.dart';
import '../search/search_screen.dart';

/// Role-based shell: 3 tabs for a searcher, 5 for an admin (design rule).
/// The role comes from the server; the server still enforces every permission.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _built = <int>{0};

  @override
  Widget build(BuildContext context) {
    final admin = context.select<Session, bool>((s) => s.isAdmin);
    final searchIndex = admin ? 2 : 0;

    final items = admin
        ? const [
            BNavItem(BI.home, 'الرئيسية'),
            BNavItem(BI.users, 'الأشخاص'),
            BNavItem(BI.scan, 'بحث'),
            BNavItem(BI.list, 'السجل'),
            BNavItem(BI.more, 'المزيد'),
          ]
        : const [
            BNavItem(BI.scan, 'بحث'),
            BNavItem(BI.clock, 'سجلّي'),
            BNavItem(BI.user, 'حسابي'),
          ];

    Widget page(int i) {
      if (!_built.contains(i)) return const SizedBox.shrink();
      if (admin) {
        return switch (i) {
          0 => const DashboardScreen(),
          1 => const PersonsScreen(),
          2 => SearchScreen(active: _index == searchIndex),
          3 => const AuditScreen(),
          _ => const AccountScreen(adminMore: true),
        };
      }
      return switch (i) {
        0 => SearchScreen(active: _index == searchIndex),
        1 => HistoryScreen(key: ValueKey('h$_index')),
        _ => const AccountScreen(),
      };
    }

    return Scaffold(
      body: IndexedStack(index: _index, children: [for (var i = 0; i < items.length; i++) page(i)]),
      bottomNavigationBar: BBottomNav(items: items, index: _index, onTap: (i) => setState(() => _go(i))),
    );
  }

  void _go(int i) {
    _index = i;
    _built.add(i);
  }
}
