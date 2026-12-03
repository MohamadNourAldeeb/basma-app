import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/security/screen_guard.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/photos.dart';
import '../../data/format.dart';
import '../../data/models.dart';
import '../../state/session.dart';
import '../persons/person_profile_screen.dart';

/// Screens 4 and 5 — نتيجة البحث (تطابق / لا يوجد تطابق).
class SearchResultScreen extends StatelessWidget {
  const SearchResultScreen({super.key, required this.result, this.probe});
  final SearchResult result;
  final Uint8List? probe; // the search photo, kept in memory only

  @override
  Widget build(BuildContext context) => ScreenGuard(
        child: result.status == MatchStatus.noMatch ? _NoMatch(result: result) : _Match(result: result, probe: probe),
      );
}

class _Match extends StatefulWidget {
  const _Match({required this.result, this.probe});
  final SearchResult result;
  final Uint8List? probe;
  @override
  State<_Match> createState() => _MatchState();
}

class _MatchState extends State<_Match> {
  bool? _sending;

  Future<void> _feedback(bool correct) async {
    setState(() => _sending = correct);
    try {
      await context.read<Session>().api.searchFeedback(widget.result.searchId, correct);
      if (!mounted) return;
      showSnack(context, correct ? 'تم تأكيد التطابق. شكراً لك.' : 'تم تسجيل أن الشخص ليس هو.', tone: Tone.ok);
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, tone: Tone.er);
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final p = r.person;
    final strong = r.status == MatchStatus.match;
    final isAdmin = context.select<Session, bool>((s) => s.isAdmin);
    final top = MediaQuery.paddingOf(context).top;
    const photoBorder = Border.fromBorderSide(BorderSide(color: BasmaColors.ink, width: 2.5));

    return Scaffold(
      body: Column(children: [
        InkPanel(
          ridgeSize: 360,
          ridgeOffset: const Offset(-130, -60),
          padding: EdgeInsets.only(top: top, bottom: 20),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(children: [
                const BackBtn(glass: true),
                const SizedBox(width: 10),
                const Expanded(child: Text('نتيجة البحث', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
                Text('${formatSeconds(r.elapsedMs)} ث', style: const TextStyle(fontSize: 12, color: Color(0xBFFFFFFF), fontFeatures: kTabular)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                ScoreRing(value: r.similarity, color: strong ? BasmaColors.success : BasmaColors.warning),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    StatusPill(strong ? 'تطابق قوي' : 'تطابق محتمل، يحتاج تأكيداً',
                        tone: strong ? Tone.ok : Tone.wn, icon: strong ? BI.check : BI.alert),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 58,
                      child: Stack(children: [
                        PositionedDirectional(
                          start: 0,
                          child: AuthPhoto(url: null, memory: widget.probe, size: 58, radius: 14, seed: 1, border: photoBorder),
                        ),
                        PositionedDirectional(
                          start: 46,
                          child: AuthPhoto(url: r.matchedPhotoUrl ?? p?.primaryPhotoUrl, size: 58, radius: 14, border: photoBorder),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 5),
                    const Text('صورة البحث والصورة المسجّلة', style: TextStyle(fontSize: 11, color: Color(0xBFFFFFFF))),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 14), children: [
            if (p != null)
              CardList(children: [
                ListRow(
                  minHeight: 64,
                  onTap: isAdmin && p.id.isNotEmpty
                      ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonProfileScreen(personId: p.id)))
                      : null,
                  title: Text(p.fullName.isEmpty ? 'الاسم مخفي' : p.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  subtitle: p.group != null ? Text(p.group!.name) : null,
                  trailing: isAdmin ? const BIcon(BI.fwd, color: BasmaColors.mute) : null,
                ),
                if (p.code != null) KvRow(icon: BI.id, label: 'الرقم', value: p.code, ltrValue: true),
                if (p.birthDate != null) KvRow(icon: BI.cal, label: 'تاريخ الميلاد', value: formatBirth(p.birthDate)),
                if (p.phone != null) KvRow(icon: BI.tel, label: 'الهاتف', value: p.phone, ltrValue: true),
                if (p.notes != null && p.notes!.isNotEmpty) KvRow(icon: BI.note, label: 'ملاحظات', value: p.notes),
              ]),
            if (r.candidates.isNotEmpty) ...[
              const SizedBox(height: 12),
              const SectHeader('مرشحون آخرون', trailing: 'تشابه أقل'),
              const SizedBox(height: 12),
              CardList(children: [
                for (final c in r.candidates)
                  ListRow(
                    minHeight: 50,
                    leading: Avatar(name: c.fullName, size: 32),
                    title: Text(c.fullName.isEmpty ? 'الاسم مخفي' : c.fullName),
                    trailing: Text('${c.similarity.round()}%', style: const TextStyle(fontSize: 12, color: BasmaColors.mute, fontFeatures: kTabular)),
                  ),
              ]),
            ],
          ]),
        ),
        CtaBar(children: [
          BButton(label: 'ليس هو', kind: BtnKind.sec, loading: _sending == false, onPressed: _sending == null ? () => _feedback(false) : null),
          BButton(label: 'تأكيد التطابق', icon: BI.check, loading: _sending == true, onPressed: _sending == null ? () => _feedback(true) : null),
        ]),
      ]),
    );
  }
}

class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.result});
  final SearchResult result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          BAppBar(
            leading: const BackBtn(),
            title: 'نتيجة البحث',
            actions: [Text('${formatSeconds(r.elapsedMs)} ث', style: const TextStyle(fontSize: 12, color: BasmaColors.mute, fontFeatures: kTabular))],
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), children: [
              BCard(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
                child: Column(children: [
                  const Avatar(icon: BI.x, size: 64, bg: BasmaColors.errorContainer, fg: BasmaColors.error),
                  const SizedBox(height: 10),
                  const Text('لا يوجد تطابق', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  const Text('أقرب نتيجة أقل من عتبة القبول، لذلك لا نعرض بيانات أي شخص.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: BasmaColors.mute)),
                ]),
              ),
              const SizedBox(height: 12),
              BCard(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  SectHeader('أعلى تشابه',
                      trailingWidget: Text('${r.similarity.round()}%',
                          style: const TextStyle(fontSize: 12, color: BasmaColors.error, fontWeight: FontWeight.w600, fontFeatures: kTabular))),
                  const SizedBox(height: 28),
                  _ThresholdBar(value: r.similarity, threshold: r.threshold),
                  const SizedBox(height: 6),
                  const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('0', style: TextStyle(fontSize: 12, color: BasmaColors.mute)),
                    Text('100', style: TextStyle(fontSize: 12, color: BasmaColors.mute)),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              const CardList(children: [
                KvRow(icon: BI.check, label: 'وجه مواجه للكاميرا وغير مائل'),
                KvRow(icon: BI.check, label: 'إضاءة من الأمام وليست من الخلف'),
              ]),
            ]),
          ),
          CtaBar(children: [BButton(label: 'التقاط صورة أخرى', icon: BI.cam, onPressed: () => Navigator.of(context).pop())]),
        ]),
      ),
    );
  }
}

class _ThresholdBar extends StatelessWidget {
  const _ThresholdBar({required this.value, required this.threshold});
  final double value;
  final double threshold;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final t = (threshold / 100).clamp(0.0, 1.0);
        return SizedBox(
          height: 10,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              decoration: BoxDecoration(
                color: BasmaColors.bg,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: BasmaColors.outline),
              ),
            ),
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: w * (value / 100).clamp(0.0, 1.0),
              child: Container(decoration: BoxDecoration(color: BasmaColors.error, borderRadius: BorderRadius.circular(99))),
            ),
            PositionedDirectional(start: w * t, top: -7, bottom: -7, width: 2, child: Container(color: BasmaColors.on)),
            PositionedDirectional(
              start: w * t - 30,
              top: -26,
              width: 60,
              child: Text('العتبة ${ltr('${threshold.round()}%')}',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: BasmaColors.mute, fontFeatures: kTabular)),
            ),
          ]),
        );
      });
}
