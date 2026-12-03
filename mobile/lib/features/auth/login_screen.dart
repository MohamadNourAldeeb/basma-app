import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../state/session.dart';
import '../server/server_settings_screen.dart';

/// Screen 1 — تسجيل الدخول
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;
  bool? _online;

  @override
  void initState() {
    super.initState();
    _ping();
  }

  Future<void> _ping() async {
    final url = context.read<Session>().serverUrl;
    if (url == null) return;
    try {
      await checkHealth(url);
      if (mounted) setState(() => _online = true);
    } catch (_) {
      if (mounted) setState(() => _online = false);
    }
  }

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<Session>().login(_user.text, _pass.text);
      TextInput.finishAutofillContext();
    } on ApiException catch (e) {
      _pass.clear();
      setState(() => _error = e.code == 'INVALID_CREDENTIALS' ? 'اسم المستخدم أو كلمة المرور غير صحيحة' : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final host = Uri.tryParse(s.serverUrl ?? '')?.authority ?? '';
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: BasmaColors.surface,
      resizeToAvoidBottomInset: true,
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 262 + top - 24,
            child: InkPanel(
              ridgeSize: 420,
              ridgeOffset: const Offset(-150, -70),
              child: Padding(
                padding: EdgeInsets.only(top: top),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
                    child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      IconBtn(BI.server, glass: true, tooltip: 'إعدادات السيرفر', onTap: () => openServerSettings(context)),
                    ]),
                  ),
                  const Spacer(),
                  const Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(22, 0, 22, 26),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      BasmaLogo(size: 46),
                      SizedBox(height: 8),
                      Text('بصمة', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.2)),
                      Text('تعرّف على الشخص من صورة واحدة', style: TextStyle(fontSize: 13, color: Color(0xCCFFFFFF))),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  BField(
                    label: 'اسم المستخدم',
                    controller: _user,
                    ltr: true,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                    maxLength: 64,
                    inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'اكتب اسم المستخدم' : null,
                  ),
                  const SizedBox(height: 14),
                  BField(
                    label: 'كلمة المرور',
                    controller: _pass,
                    obscure: true,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    maxLength: 128,
                    onSubmitted: (_) => _submit(),
                    validator: (v) => (v == null || v.isEmpty) ? 'اكتب كلمة المرور' : null,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    MsgBanner(tone: Tone.er, body: _error),
                  ],
                  const SizedBox(height: 18),
                  BButton(label: 'تسجيل الدخول', loading: _busy, onPressed: _submit),
                  const Spacer(),
                  Padding(
                    padding: EdgeInsets.only(top: 20, bottom: 12 + MediaQuery.paddingOf(context).bottom),
                    child: InkWell(
                      onTap: () => openServerSettings(context),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: switch (_online) { true => BasmaColors.success, false => BasmaColors.error, null => BasmaColors.mute },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(switch (_online) { true => 'متصل بالسيرفر ', false => 'تعذّر الاتصال بالسيرفر ', null => 'جارٍ الاتصال بـ ' },
                            style: const TextStyle(fontSize: 12, color: BasmaColors.mute)),
                        Flexible(child: Num(host, style: const TextStyle(fontSize: 12, color: BasmaColors.mute))),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
