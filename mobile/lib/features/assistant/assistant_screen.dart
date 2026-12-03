import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../state/session.dart';
import '../persons/person_profile_screen.dart';
import 'assistant_engine.dart';
import 'assistant_settings.dart';

/// Screen 13 — المساعد.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _turns = <ChatTurn>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final q = (preset ?? _input.text).trim();
    if (q.isEmpty || _busy) return;
    final cfg = context.read<AssistantConfig>();
    final s = context.read<Session>();
    final key = await cfg.readKey();
    if (!mounted) return;
    if (key == null || !cfg.enabled) {
      _openSettings();
      return;
    }
    final history = List<ChatTurn>.of(_turns);
    setState(() {
      _turns.add(ChatTurn.user(q.length > 1000 ? q.substring(0, 1000) : q));
      _busy = true;
      _input.clear();
    });
    _toEnd();
    try {
      final engine = AssistantEngine(
        api: s.api,
        isAdmin: s.isAdmin,
        sharePersonalData: cfg.sharePersonalData,
        model: cfg.model,
        key: key,
        userName: s.user?.fullName ?? '',
      );
      final r = await engine.ask(history, q);
      if (mounted) setState(() => _turns.add(ChatTurn.ai(r.text, r.persons)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _turns.add(ChatTurn.ai('⚠︎ ${e.message}', const [])));
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  void _openSettings() =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AssistantSettingsScreen()));

  @override
  Widget build(BuildContext context) {
    final cfg = context.watch<AssistantConfig>();
    final admin = context.select<Session, bool>((s) => s.isAdmin);
    final chips = admin
        ? const ['لخّص لي عمليات البحث اليوم', 'من لديه صورة واحدة فقط؟', 'كيف أضيف شخصاً؟']
        : const ['كم بحثاً أجريت اليوم؟', 'كيف أحصل على نتيجة أدق؟'];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          BAppBar(
            leading: const BackBtn(),
            title: 'المساعد',
            subtitle: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('Groq, ${cfg.model.replaceAll('-versatile', '').replaceAll('-instant', '')}',
                  textDirection: TextDirection.ltr, style: const TextStyle(fontFeatures: kTabular)),
            ),
            actions: [IconBtn(BI.key, tooltip: 'إعدادات المساعد', onTap: _openSettings)],
          ),
          Expanded(
            child: !cfg.ready
                ? _Setup(onOpen: _openSettings)
                : ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), children: [
                    if (_turns.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text('اسأل عن الأشخاص أو السجل أو طريقة استخدام التطبيق. المساعد للقراءة فقط ولا يرى صور الوجوه.',
                            textAlign: TextAlign.center, style: TextStyle(color: BasmaColors.mute, fontSize: 13)),
                      ),
                    for (final t in _turns) ...[_Bubble(turn: t, admin: admin), const SizedBox(height: 10)],
                    if (_busy)
                      const Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
                      ),
                  ]),
          ),
          if (cfg.ready && !_busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: ChipRow(children: [for (final c in chips) BChip(c, onTap: () => _send(c))]),
            ),
          Container(
            decoration: const BoxDecoration(color: BasmaColors.surface, border: Border(top: BorderSide(color: BasmaColors.outline))),
            padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.paddingOf(context).bottom),
            child: Row(children: [
              Expanded(
                child: SearchBox(
                  hint: 'اسأل عن الأشخاص أو عن التطبيق',
                  controller: _input,
                  pill: true,
                  maxLength: 1000,
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 10),
              IconBtn(BI.send, filled: true, size: 46, tooltip: 'إرسال', onTap: _busy ? null : () => _send()),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Setup extends StatelessWidget {
  const _Setup({required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const BIcon(BI.key, size: 30, color: BasmaColors.mute),
            const SizedBox(height: 12),
            const Text('المساعد غير مفعّل على هذا الجهاز', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            const Text('أدخل مفتاح Groq API لتفعيله. التطبيق يعمل كاملاً بدونه.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: BasmaColors.mute)),
            const SizedBox(height: 16),
            SizedBox(width: 220, child: BButton(label: 'إعدادات المساعد', icon: BI.key, onPressed: onOpen)),
          ]),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn, required this.admin});
  final ChatTurn turn;
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final me = turn.fromUser;
    return Align(
      // RTL: the user's bubble sits at the start (right), the assistant's at the end (left), as in the design.
      alignment: me ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .82),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: me ? BasmaColors.primary : BasmaColors.surface,
            border: me ? null : Border.all(color: BasmaColors.outline),
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(16),
              topEnd: const Radius.circular(16),
              bottomStart: Radius.circular(me ? 4 : 16),
              bottomEnd: Radius.circular(me ? 16 : 4),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            SelectableText(turn.text,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: me ? BasmaColors.onPrimary : BasmaColors.on,
                  fontWeight: me ? FontWeight.w500 : FontWeight.w400,
                )),
            if (turn.persons.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: BasmaColors.surface,
                  border: Border.all(color: BasmaColors.outline),
                  borderRadius: BorderRadius.circular(BasmaRadius.md),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  for (var i = 0; i < turn.persons.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: BasmaColors.outline),
                    ListRow(
                      minHeight: 46,
                      onTap: admin
                          ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonProfileScreen(personId: turn.persons[i].id)))
                          : null,
                      title: Text(turn.persons[i].name),
                      subtitle: turn.persons[i].code == null
                          ? null
                          : Align(alignment: AlignmentDirectional.centerEnd, child: Num(turn.persons[i].code!, style: const TextStyle(fontSize: 12, color: BasmaColors.mute))),
                      trailing: admin ? const BIcon(BI.fwd, size: 16, color: BasmaColors.mute) : null,
                    ),
                  ],
                ]),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
