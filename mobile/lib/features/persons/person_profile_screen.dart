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
import 'person_form_screen.dart';

/// Screen 10 — ملف الشخص (admin).
class PersonProfileScreen extends StatefulWidget {
  const PersonProfileScreen({super.key, required this.personId});
  final String personId;
  @override
  State<PersonProfileScreen> createState() => _PersonProfileScreenState();
}

class _PersonProfileScreenState extends State<PersonProfileScreen> {
  Person? _p;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await context.read<Session>().api.person(widget.personId);
      if (mounted) {
        setState(() {
        _p = p;
        _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _edit() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PersonFormScreen(person: _p)));
    if (ok == true) _load();
  }

  Future<void> _delete() async {
    final go = await confirmDialog(context,
        title: 'حذف ${_p!.fullName}؟',
        body: 'سيُحذف الشخص وكل صوره وبصماته نهائياً، ولا يمكن التراجع عن ذلك.',
        confirm: 'حذف نهائي',
        danger: true);
    if (!go || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<Session>().api.deletePerson(_p!.id);
      if (!mounted) return;
      showSnack(context, 'تم حذف الشخص وصوره', tone: Tone.ok);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, tone: Tone.er);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addPhoto() async {
    final raw = await pickFromCamera();
    if (raw == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final jpeg = await prepareUpload(raw);
      if (!mounted) return;
      final r = await context.read<Session>().api.addPhoto(_p!.id, jpeg);
      if (!mounted) return;
      if (r.duplicate != null) {
        showSnack(context, 'تنبيه: الصورة تشبه ${r.duplicate!.fullName} بنسبة ${ltr('${r.duplicate!.similarity.round()}%')}', tone: Tone.wn);
      } else {
        showSnack(context, 'أُضيفت الصورة', tone: Tone.ok);
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, tone: Tone.er);
    } catch (_) {
      if (mounted) showSnack(context, 'الصورة غير صالحة', tone: Tone.er);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deletePhoto(PersonPhoto ph) async {
    final go = await confirmDialog(context, title: 'حذف الصورة', body: 'ستُحذف الصورة وبصمتها نهائياً.', confirm: 'حذف', danger: true);
    if (!go || !mounted) return;
    try {
      final s = context.read<Session>();
      await s.api.deletePhoto(_p!.id, ph.id);
      s.photos.evict('${s.serverUrl}|${ph.url}');
      _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, tone: Tone.er);
    }
  }

  String _lastMatch(DateTime? d) => d == null ? 'لا يوجد' : '${dayLabel(d)} ${formatTime(d)}';

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final top = MediaQuery.paddingOf(context).top;
    if (p == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(children: [
            const BAppBar(leading: BackBtn(), title: 'ملف الشخص'),
            Expanded(child: _error != null ? StateView.message(_error, onRetry: _load) : const StateView.loading()),
          ]),
        ),
      );
    }
    return ScreenGuard(
      child: Scaffold(
        body: Column(children: [
          InkPanel(
            ridgeSize: 340,
            ridgeOffset: const Offset(-120, -90),
            padding: EdgeInsets.only(top: top, bottom: 18),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const BackBtn(glass: true),
                  IconBtn(BI.edit, glass: true, tooltip: 'تعديل', onTap: _edit),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(children: [
                  AuthPhoto(
                    url: p.primaryPhotoUrl ?? (p.photos.isNotEmpty ? p.photos.first.url : null),
                    size: 76,
                    radius: 20,
                    border: Border.all(color: const Color(0x80FFFFFF), width: 2.5),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.fullName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.35)),
                      if (p.group != null) Text(p.group!.name, style: const TextStyle(fontSize: 12.5, color: Color(0xCCFFFFFF))),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 14), children: [
                Row(children: [
                  Expanded(
                    child: BCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('مرات المطابقة', style: TextStyle(fontSize: 12, color: BasmaColors.mute)),
                        Text('${p.matchCount}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, fontFeatures: kTabular)),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: BCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('آخر مطابقة', style: TextStyle(fontSize: 12, color: BasmaColors.mute)),
                        const SizedBox(height: 4),
                        Text(_lastMatch(p.lastMatchedAt), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                      ]),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                CardList(children: [
                  KvRow(icon: BI.id, label: 'الرقم', value: p.code ?? '—', ltrValue: true),
                  KvRow(icon: BI.cal, label: 'تاريخ الميلاد', value: p.birthDate == null ? '—' : formatBirth(p.birthDate)),
                  KvRow(icon: BI.tel, label: 'الهاتف', value: p.phone ?? '—', ltrValue: true),
                  KvRow(icon: BI.note, label: 'ملاحظات', value: (p.notes?.isNotEmpty ?? false) ? p.notes : '—'),
                ]),
                const SizedBox(height: 12),
                SectHeader('صور الوجه', trailing: '${p.photos.length}'),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 5,
                  mainAxisSpacing: 7,
                  crossAxisSpacing: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < p.photos.length; i++)
                      GestureDetector(
                        onLongPress: () => _deletePhoto(p.photos[i]),
                        child: AuthPhoto(url: p.photos[i].url, seed: i),
                      ),
                    if (p.photos.length < kMaxPhotos)
                      Material(
                        color: BasmaColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(BasmaRadius.sm),
                          side: const BorderSide(color: BasmaColors.dashed, width: 1.5),
                        ),
                        child: InkWell(
                          onTap: _busy ? null : _addPhoto,
                          borderRadius: BorderRadius.circular(BasmaRadius.sm),
                          child: const Center(child: BIcon(BI.plus, size: 22, color: BasmaColors.mute)),
                        ),
                      ),
                  ],
                ),
                if (p.photos.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('اضغط مطوّلاً على صورة لحذفها', style: TextStyle(fontSize: 11.5, color: BasmaColors.mute)),
                  ),
                const SizedBox(height: 18),
                BButton(label: 'حذف الشخص وصوره', icon: BI.trash, kind: BtnKind.neg, loading: _busy, onPressed: _delete),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
