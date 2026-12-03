import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../state/session.dart';
import '../assistant/assistant_screen.dart';
import '../assistant/assistant_settings.dart';
import '../server/server_settings_screen.dart';
import '../users/users_screen.dart';

/// "حسابي" for searchers and "المزيد" for admins.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, this.adminMore = false});
  final bool adminMore;

  void _push(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user;
    final cfg = context.watch<AssistantConfig>();
    final host = Uri.tryParse(s.serverUrl ?? '')?.authority ?? '';
    return SafeArea(
      bottom: false,
      child: Column(children: [
        BAppBar(title: adminMore ? 'المزيد' : 'حسابي'),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            CardList(children: [
              ListRow(
                minHeight: 64,
                leading: Avatar(name: u?.fullName, size: 44),
                title: Text(u?.fullName ?? '', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                subtitle: Text.rich(TextSpan(children: [
                  TextSpan(text: u?.isAdmin == true ? 'مشرف، ' : 'باحث، '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: Num(u?.username ?? '', style: const TextStyle(fontSize: 12, color: BasmaColors.mute)),
                  ),
                ])),
              ),
            ]),
            const SizedBox(height: 12),
            if (s.isAdmin) ...[
              const SectHeader('الإدارة'),
              const SizedBox(height: 12),
              CardList(children: [
                ListRow(
                  leading: const Avatar(icon: BI.users, square: true),
                  title: const Text('المستخدمون والصلاحيات'),
                  subtitle: const Text('الحسابات وما يراه الباحث'),
                  trailing: const BIcon(BI.fwd, color: BasmaColors.mute),
                  onTap: () => _push(context, const UsersScreen()),
                ),
              ]),
              const SizedBox(height: 12),
            ],
            const SectHeader('المساعد الذكي'),
            const SizedBox(height: 12),
            CardList(children: [
              ListRow(
                leading: const Avatar(icon: BI.sparkle, square: true),
                title: const Text('المساعد'),
                subtitle: Text(cfg.ready ? 'مفعّل على هذا الجهاز' : 'غير مفعّل'),
                trailing: const BIcon(BI.fwd, color: BasmaColors.mute),
                onTap: () => _push(context, const AssistantScreen()),
              ),
              ListRow(
                leading: const Avatar(icon: BI.key, square: true, neutral: true),
                title: const Text('إعدادات المساعد'),
                subtitle: const Text('مفتاح Groq والنموذج والخصوصية'),
                trailing: const BIcon(BI.fwd, color: BasmaColors.mute),
                onTap: () => _push(context, const AssistantSettingsScreen()),
              ),
            ]),
            const SizedBox(height: 12),
            const SectHeader('الحساب والاتصال'),
            const SizedBox(height: 12),
            CardList(children: [
              ListRow(
                leading: const Avatar(icon: BI.server, square: true, neutral: true),
                title: const Text('إعدادات السيرفر'),
                subtitle: Align(alignment: AlignmentDirectional.centerStart, child: Num(host, style: const TextStyle(fontSize: 12, color: BasmaColors.mute))),
                trailing: const BIcon(BI.fwd, color: BasmaColors.mute),
                onTap: () => openServerSettings(context),
              ),
              ListRow(
                leading: const Avatar(icon: BI.shield, square: true, neutral: true),
                title: const Text('تغيير كلمة المرور'),
                trailing: const BIcon(BI.fwd, color: BasmaColors.mute),
                onTap: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(BasmaRadius.lg))),
                  builder: (_) => const _ChangePassword(),
                ),
              ),
            ]),
            const SizedBox(height: 18),
            BButton(
              label: 'تسجيل الخروج',
              icon: BI.logout,
              kind: BtnKind.neg,
              onPressed: () async {
                final go = await confirmDialog(context, title: 'تسجيل الخروج', body: 'هل تريد تسجيل الخروج من هذا الجهاز؟', confirm: 'خروج');
                if (go && context.mounted) await context.read<Session>().logout();
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

class _ChangePassword extends StatefulWidget {
  const _ChangePassword();
  @override
  State<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final _form = GlobalKey<FormState>();
  final _cur = TextEditingController();
  final _new = TextEditingController();
  final _rep = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _cur.dispose();
    _new.dispose();
    _rep.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final s = context.read<Session>();
      await s.api.changePassword(_cur.text, _new.text);
      if (!mounted) return;
      Navigator.pop(context);
      // The server revokes every session after a password change.
      await s.logout();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 18, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('تغيير كلمة المرور', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            BField(label: 'كلمة المرور الحالية', controller: _cur, obscure: true, maxLength: 128,
                validator: (v) => (v == null || v.isEmpty) ? 'مطلوبة' : null),
            const SizedBox(height: 11),
            BField(label: 'كلمة المرور الجديدة', controller: _new, obscure: true, maxLength: 128, validator: validatePassword,
                helper: '10 أحرف على الأقل، أحرف وأرقام'),
            const SizedBox(height: 11),
            BField(label: 'تأكيد كلمة المرور', controller: _rep, obscure: true, maxLength: 128,
                validator: (v) => v != _new.text ? 'غير متطابقة' : null),
            if (_error != null) ...[const SizedBox(height: 11), MsgBanner(tone: Tone.er, body: _error)],
            const SizedBox(height: 16),
            BButton(label: 'حفظ', loading: _busy, onPressed: _submit),
          ]),
        ),
      );
}
