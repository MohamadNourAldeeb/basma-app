import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/security/url_policy.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../data/models.dart';
import '../../state/session.dart';

Future<void> openServerSettings(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ServerSettingsScreen()));

/// Screen 2 — إعدادات السيرفر
class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key, this.firstRun = false});
  final bool firstRun;
  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  final _url = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _testing = false;
  bool _saving = false;
  HealthInfo? _health;
  String? _testedUrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _url.text = context.read<Session>().serverUrl ?? '';
    _url.addListener(() {
      if (_testedUrl != null && checkServerUrl(_url.text).url != _testedUrl) {
        setState(() {
          _health = null;
          _error = null;
          _testedUrl = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<bool> _test() async {
    final chk = checkServerUrl(_url.text);
    if (!chk.ok) {
      setState(() => _error = chk.error);
      return false;
    }
    setState(() {
      _testing = true;
      _error = null;
      _health = null;
    });
    try {
      final h = await checkHealth(chk.url!);
      setState(() {
        _health = h;
        _testedUrl = chk.url;
      });
      return true;
    } on ApiException catch (e) {
      setState(() => _error = e.message);
      return false;
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final s = context.read<Session>();
    final chk = checkServerUrl(_url.text);
    if (!chk.ok) {
      setState(() => _error = chk.error);
      return;
    }
    if (_testedUrl != chk.url && !await _test()) return;
    if (!mounted) return;
    if (chk.insecurePublic) {
      final go = await confirmDialog(context,
          title: 'اتصال غير مشفّر',
          body: 'هذا السيرفر عام ويستخدم http بدون تشفير، فقد تُكشف كلمات المرور والصور على الشبكة. استخدم https إن أمكن.',
          confirm: 'متابعة رغم ذلك',
          danger: true);
      if (!go || !mounted) return;
    }
    final changing = s.serverUrl != null && s.serverUrl != chk.url && s.status == SessionStatus.loggedIn;
    if (changing) {
      final go = await confirmDialog(context,
          title: 'تغيير السيرفر', body: 'سيتم تسجيل خروجك من الحساب الحالي.', confirm: 'تغيير وتسجيل الخروج');
      if (!go || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      if (!s.servers.any((e) => e.url == chk.url)) {
        await s.saveServer(SavedServer(name: Uri.parse(chk.url!).host, url: chk.url!));
      }
      await s.useServer(chk.url!);
      if (mounted && !widget.firstRun) Navigator.of(context).popUntil((r) => r.isFirst);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editServer(SavedServer srv) async {
    final name = TextEditingController(text: srv.name);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل السيرفر'),
        content: BField(label: 'الاسم', controller: name, maxLength: 40),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          Row(children: [
            Expanded(child: BButton(label: 'حذف', kind: BtnKind.neg, icon: BI.trash, onPressed: () => Navigator.pop(ctx, '\u0000'))),
            const SizedBox(width: 10),
            Expanded(child: BButton(label: 'حفظ', onPressed: () => Navigator.pop(ctx, name.text.trim()))),
          ]),
        ],
      ),
    );
    if (!mounted || res == null) return;
    final s = context.read<Session>();
    if (res == '\u0000') {
      await s.removeServer(srv.url);
    } else if (res.isNotEmpty) {
      await s.saveServer(SavedServer(name: res, url: srv.url), replaceUrl: srv.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final selected = checkServerUrl(_url.text).url;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          BAppBar(leading: widget.firstRun ? null : const BackBtn(), title: 'إعدادات السيرفر'),
          Expanded(
            child: Form(
              key: _form,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), children: [
                if (widget.firstRun) ...[
                  const MsgBanner(tone: Tone.nt, icon: BI.server, title: 'مرحباً بك في بصمة', body: 'أدخل رابط سيرفر بصمة الخاص بجهتك للبدء.'),
                  const SizedBox(height: 12),
                ],
                BField(
                  label: 'رابط السيرفر',
                  controller: _url,
                  ltr: true,
                  hint: 'https://basma.example.com',
                  keyboardType: TextInputType.url,
                  maxLength: 2048,
                  onSubmitted: (_) => _test(),
                ),
                const SizedBox(height: 12),
                BButton(label: 'اختبار الاتصال', kind: BtnKind.tone, icon: BI.flip, loading: _testing, onPressed: _test),
                if (_health != null) ...[
                  const SizedBox(height: 12),
                  MsgBanner(
                    tone: Tone.ok,
                    title: 'السيرفر يعمل',
                    bodyWidget: Text.rich(TextSpan(children: [
                      TextSpan(text: '${_health!.name} إصدار '),
                      TextSpan(text: _health!.version, style: const TextStyle(fontFeatures: kTabular)),
                      const TextSpan(text: '، زمن الاستجابة '),
                      TextSpan(text: '${_health!.latencyMs} ms', style: const TextStyle(fontFeatures: kTabular)),
                    ])),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  MsgBanner(tone: Tone.er, title: 'تعذّر الاتصال', body: _error),
                ],
                if (checkServerUrl(_url.text).insecurePublic) ...[
                  const SizedBox(height: 12),
                  const MsgBanner(tone: Tone.wn, body: 'الرابط يستخدم http لسيرفر عام. البيانات تُرسل بدون تشفير، استخدم https.'),
                ],
                if (s.servers.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const SectHeader('سيرفرات محفوظة', trailing: 'اضغط للتبديل'),
                  const SizedBox(height: 12),
                  CardList(children: [
                    for (final srv in s.servers)
                      ListRow(
                        onTap: () {
                          _url.text = srv.url;
                          _test();
                        },
                        leading: _Radio(on: srv.url == selected),
                        title: Text(srv.name, overflow: TextOverflow.ellipsis),
                        subtitle: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Num(srv.url, style: const TextStyle(fontSize: 12, color: BasmaColors.mute)),
                        ),
                        trailing: InkResponse(
                          onTap: () => _editServer(srv),
                          child: const Padding(padding: EdgeInsets.all(6), child: BIcon(BI.edit, size: 16, color: BasmaColors.mute)),
                        ),
                      ),
                  ]),
                ],
                const SizedBox(height: 12),
                const MsgBanner(tone: Tone.wn, body: 'تغيير السيرفر يسجّل خروجك، لأن الحسابات تخص كل سيرفر.'),
              ]),
            ),
          ),
          CtaBar(children: [BButton(label: 'حفظ واستخدام هذا السيرفر', loading: _saving, onPressed: _save)]),
        ]),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: on ? BasmaColors.primary : BasmaColors.dashed, width: 2),
        ),
        child: on
            ? Container(width: 10, height: 10, decoration: const BoxDecoration(color: BasmaColors.primary, shape: BoxShape.circle))
            : null,
      );
}
