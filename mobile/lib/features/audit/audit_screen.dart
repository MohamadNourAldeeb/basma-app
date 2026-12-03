import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/paged.dart';
import '../../data/format.dart';
import '../../data/models.dart';
import '../../state/session.dart';

const _types = <String, String>{
  'search': 'البحث',
  'person_create': 'إضافة شخص',
  'person_update': 'تعديل شخص',
  'person_delete': 'حذف شخص',
  'photo_add': 'إضافة صورة',
  'photo_delete': 'حذف صورة',
  'user_create': 'إنشاء مستخدم',
  'user_update': 'تعديل مستخدم',
  'settings_update': 'الإعدادات',
  'login': 'تسجيل دخول',
  'login_failed': 'دخول فاشل',
  'assistant_query': 'المساعد',
  'group_change': 'المجموعات',
  'logout': 'تسجيل خروج',
  'password_change': 'تغيير كلمة المرور',
};

BI _iconFor(String t) => switch (t) {
      'search' => BI.scan,
      'person_create' || 'photo_add' || 'user_create' => BI.uplus,
      'person_delete' || 'photo_delete' => BI.trash,
      'person_update' => BI.edit,
      'user_update' || 'settings_update' || 'login_failed' => BI.shield,
      'login' || 'logout' || 'password_change' => BI.key,
      'group_change' => BI.users,
      'assistant_query' => BI.sparkle,
      _ => BI.list,
    };

/// Screen 12 — سجل التدقيق (admin, read-only; no delete in the app).
class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});
  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  late final PagedController<AuditItem> _pc;
  DateTime? _date = DateTime.now();
  User? _user;
  String? _type;
  List<User> _users = [];

  @override
  void initState() {
    super.initState();
    final api = context.read<Session>().api;
    _pc = PagedController((page) => api.audit(
          date: _date == null ? null : isoDate(_date!),
          userId: _user?.id,
          type: _type,
          page: page,
        ))
      ..addListener(() => setState(() {}));
    _pc.refresh();
    api.users().then((u) {
      if (mounted) setState(() => _users = u);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _date ?? now, firstDate: DateTime(now.year - 5), lastDate: now);
    if (d == null) return;
    _date = d;
    _pc.refresh();
  }

  Future<T?> _sheet<T>(List<(String, T?)> options) => showModalBottomSheet<T>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 8), children: [
            for (final o in options) ListTile(title: Text(o.$1), onTap: () => Navigator.pop(ctx, o.$2)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isToday = _date != null && sameDay(_date!, DateTime.now());
    return SafeArea(
      bottom: false,
      child: Column(children: [
        const BAppBar(title: 'سجل التدقيق', subtitle: Text('كل عمليات البحث والتعديل')),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: ChipRow(children: [
            BChip(_date == null ? 'كل الأيام' : (isToday ? 'اليوم' : dayLabel(_date!)), selected: _date != null, onTap: () async {
              final choice = await _sheet<String>([('اليوم', 'today'), ('اختيار يوم', 'pick'), ('كل الأيام', 'all')]);
              if (choice == 'today') {
                _date = DateTime.now();
                _pc.refresh();
              } else if (choice == 'pick') {
                await _pickDate();
              } else if (choice == 'all') {
                _date = null;
                _pc.refresh();
              }
            }),
            BChip(_user?.fullName ?? 'كل المستخدمين', selected: _user != null, onTap: () async {
              final u = await _sheet<Object>([('كل المستخدمين', 'all'), for (final u in _users) (u.fullName, u)]);
              if (u == null) return;
              _user = u is User ? u : null;
              _pc.refresh();
            }),
            BChip(_type == null ? 'كل الأنواع' : _types[_type] ?? _type!, selected: _type != null, onTap: () async {
              final t = await _sheet<String>([('كل الأنواع', 'all'), for (final e in _types.entries) (e.value, e.key)]);
              if (t == null) return;
              _type = t == 'all' ? null : t;
              _pc.refresh();
            }),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _pc.refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: _pc.onScroll,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                children: [
                  if (_pc.items.isNotEmpty) CardList(children: [for (final a in _pc.items) _row(a)]),
                  if (_pc.loading) const StateView.loading(),
                  if (_pc.error != null) StateView.message(_pc.error, onRetry: _pc.more),
                  if (!_pc.loading && _pc.error == null && _pc.items.isEmpty) const StateView.message('لا توجد عمليات', icon: BI.list),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _row(AuditItem a) {
    final neutral = a.type != 'search';
    final when = a.createdAt == null
        ? ''
        : (_date != null ? formatTime(a.createdAt) : '${dayLabel(a.createdAt!)} ${formatTime(a.createdAt)}');
    return ListRow(
      leading: Avatar(icon: _iconFor(a.type), square: true, neutral: neutral),
      title: Text(a.actorName.isEmpty ? (_types[a.type] ?? a.type) : '${a.actorName} · ${_types[a.type] ?? a.type}', overflow: TextOverflow.ellipsis),
      subtitle: Text(a.summary.isEmpty ? when : '$when، ${a.summary}', maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: a.similarity != null && a.status != null
          ? SimilarityPill(
              similarity: a.similarity,
              status: switch (a.status!) { MatchStatus.match => 'match', MatchStatus.possible => 'possible', _ => 'no_match' })
          : null,
    );
  }
}

