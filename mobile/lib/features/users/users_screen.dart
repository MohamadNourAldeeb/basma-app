import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../data/models.dart';
import '../../state/session.dart';

String? validatePassword(String? v) {
  if (v == null || v.length < 10) return 'كلمة المرور 10 أحرف على الأقل';
  if (v.length > 128) return 'كلمة المرور طويلة جداً';
  if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'[0-9]').hasMatch(v)) return 'استخدم أحرفاً وأرقاماً';
  return null;
}

/// Screen 11 — المستخدمون والصلاحيات (admin).
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<User>? _users;
  AppSettings? _settings;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      final r = await Future.wait([api.users(), api.settings()]);
      if (mounted) {
        setState(() {
        _users = r[0] as List<User>;
        _settings = r[1] as AppSettings;
        _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _toggleActive(User u, bool v) async {
    if (!v) {
      final go = await confirmDialog(context,
          title: 'إيقاف حساب ${u.fullName}؟', body: 'لن يتمكن من تسجيل الدخول حتى تعيد تفعيله.', confirm: 'إيقاف', danger: true);
      if (!go || !mounted) return;
    }
    try {
      await context.read<Session>().api.updateUser(u.id, isActive: v);
      _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, tone: Tone.er);
    }
  }

  Future<void> _setField(VisibleFields f) async {
    final s = _settings!;
    final next = AppSettings(visibleFields: f, threshold: s.threshold, strongThreshold: s.strongThreshold);
    setState(() => _settings = next);
    try {
      final saved = await context.read<Session>().api.saveSettings(next);
      if (mounted) setState(() => _settings = saved);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _settings = s);
        showSnack(context, e.message, tone: Tone.er);
      }
    }
  }

  Future<void> _openUser([User? u]) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(BasmaRadius.lg))),
      builder: (_) => _UserSheet(user: u),
    );
    if (changed == true) _load();
  }

  String _sub(User u, String? meId) {
    final role = u.isAdmin ? 'مشرف' : 'باحث';
    if (!u.isActive) return '$role، الحساب موقوف';
    if (u.id == meId) return '$role، نشط الآن';
    final n = u.searchesToday ?? 0;
    return '$role، ${n == 0 ? 'لا عمليات اليوم' : '$n بحثاً اليوم'}';
  }

  @override
  Widget build(BuildContext context) {
    final meId = context.select<Session, String?>((s) => s.user?.id);
    final f = _settings?.visibleFields;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          BAppBar(
            leading: const BackBtn(),
            title: 'المستخدمون',
            actions: [IconBtn(BI.uplus, filled: true, tooltip: 'إضافة مستخدم', onTap: () => _openUser())],
          ),
          Expanded(
            child: _users == null
                ? (_error != null ? StateView.message(_error, onRetry: _load) : const StateView.loading())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
                      CardList(children: [
                        for (final u in _users!)
                          ListRow(
                            dimmed: !u.isActive,
                            onTap: () => _openUser(u),
                            leading: Avatar(name: u.fullName, neutral: !u.isActive),
                            title: Text(u.fullName),
                            subtitle: Text(_sub(u, meId), style: const TextStyle(fontFeatures: kTabular)),
                            trailing: BSwitch(
                              value: u.isActive,
                              semanticLabel: 'الحساب مفعّل',
                              onChanged: u.id == meId ? null : (v) => _toggleActive(u, v),
                            ),
                          ),
                      ]),
                      if (f != null) ...[
                        const SizedBox(height: 12),
                        const SectHeader('ما يراه الباحث في النتيجة'),
                        const SizedBox(height: 12),
                        CardList(children: [
                          KvRow(label: 'الاسم والمجموعة', trailing: BSwitch(value: f.nameGroup, onChanged: (v) => _setField(f.copyWith(nameGroup: v)))),
                          KvRow(label: 'الرقم وتاريخ الميلاد', trailing: BSwitch(value: f.codeBirth, onChanged: (v) => _setField(f.copyWith(codeBirth: v)))),
                          KvRow(label: 'الهاتف', trailing: BSwitch(value: f.phone, onChanged: (v) => _setField(f.copyWith(phone: v)))),
                          KvRow(label: 'الملاحظات', trailing: BSwitch(value: f.notes, onChanged: (v) => _setField(f.copyWith(notes: v)))),
                        ]),
                      ],
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }
}

class _UserSheet extends StatefulWidget {
  const _UserSheet({this.user});
  final User? user;
  @override
  State<_UserSheet> createState() => _UserSheetState();
}

class _UserSheetState extends State<_UserSheet> {
  final _form = GlobalKey<FormState>();
  late final _username = TextEditingController(text: widget.user?.username);
  late final _name = TextEditingController(text: widget.user?.fullName);
  final _pass = TextEditingController();
  late Role _role = widget.user?.role ?? Role.searcher;
  bool _busy = false;
  String? _error;

  bool get _isNew => widget.user == null;

  @override
  void dispose() {
    _username.dispose();
    _name.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = context.read<Session>().api;
    try {
      if (_isNew) {
        await api.createUser(username: _username.text.trim(), fullName: _name.text.trim(), role: _role, password: _pass.text);
      } else {
        final u = widget.user!;
        await api.updateUser(u.id,
            fullName: _name.text.trim() != u.fullName ? _name.text.trim() : null, role: _role != u.role ? _role : null);
        if (_pass.text.isNotEmpty) await api.resetPassword(u.id, _pass.text);
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMe = widget.user?.id == context.read<Session>().user?.id;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 18, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_isNew ? 'مستخدم جديد' : 'تعديل ${widget.user!.fullName}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            if (_isNew) ...[
              BField(
                label: 'اسم المستخدم',
                controller: _username,
                ltr: true,
                maxLength: 64,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9._\-]'))],
                validator: (v) => (v == null || v.trim().length < 3) ? '3 أحرف على الأقل (حروف لاتينية وأرقام)' : null,
              ),
              const SizedBox(height: 11),
            ],
            BField(
              label: 'الاسم الكامل',
              controller: _name,
              maxLength: 120,
              validator: (v) => (v == null || v.trim().length < 2) ? 'اكتب الاسم' : null,
            ),
            const SizedBox(height: 11),
            const Text('الدور', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: BasmaColors.mute)),
            const SizedBox(height: 6),
            Row(children: [
              BChip('باحث', selected: _role == Role.searcher, onTap: isMe ? null : () => setState(() => _role = Role.searcher)),
              const SizedBox(width: 8),
              BChip('مشرف', selected: _role == Role.admin, onTap: isMe ? null : () => setState(() => _role = Role.admin)),
            ]),
            const SizedBox(height: 11),
            BField(
              label: _isNew ? 'كلمة المرور' : 'كلمة مرور جديدة (اختياري)',
              controller: _pass,
              obscure: true,
              maxLength: 128,
              helper: '10 أحرف على الأقل، أحرف وأرقام',
              validator: (v) => (!_isNew && (v == null || v.isEmpty)) ? null : validatePassword(v),
            ),
            if (_error != null) ...[const SizedBox(height: 11), MsgBanner(tone: Tone.er, body: _error)],
            const SizedBox(height: 16),
            BButton(label: _isNew ? 'إنشاء الحساب' : 'حفظ', loading: _busy, onPressed: _submit),
          ]),
        ),
      ),
    );
  }
}
