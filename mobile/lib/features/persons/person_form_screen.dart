import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

const kMinPhotos = 3;
const kMaxPhotos = 5;

const _ordinals = ['الأولى', 'الثانية', 'الثالثة', 'الرابعة', 'الخامسة', 'السادسة', 'السابعة'];

class _Shot {
  _Shot(this.bytes);
  final Uint8List bytes;
  bool uploading = true;
  String? photoId;
  String? error;
  bool get ok => photoId != null;
}

/// Screen 9 — إضافة شخص (also used to edit a person's data).
///
/// Photos are checked by the server as soon as they are added, so the person
/// record is created on the first photo. Closing without saving deletes that
/// draft so no orphan record is left behind.
class PersonFormScreen extends StatefulWidget {
  const PersonFormScreen({super.key, this.person});
  final Person? person;
  @override
  State<PersonFormScreen> createState() => _PersonFormScreenState();
}

class _PersonFormScreenState extends State<PersonFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.person?.fullName);
  late final _code = TextEditingController(text: widget.person?.code);
  late final _phone = TextEditingController(text: widget.person?.phone);
  late final _notes = TextEditingController(text: widget.person?.notes);
  late String? _birth = widget.person?.birthDate;
  late Group? _group = widget.person?.group;
  List<Group> _groups = [];
  final _shots = <_Shot>[];
  String? _draftId;
  DuplicateWarning? _dup;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.person != null;

  @override
  void initState() {
    super.initState();
    context.read<Session>().api.groups().then((g) {
      if (mounted) setState(() => _groups = g);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_name, _code, _phone, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _body() => {
        'full_name': _name.text.trim(),
        'code': _code.text.trim(),
        'group_id': _group?.id,
        'birth_date': _birth,
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      };

  Future<void> _addPhoto() async {
    if (_shots.where((s) => s.ok || s.uploading).length >= kMaxPhotos) {
      showSnack(context, 'الحد الأقصى $kMaxPhotos صور لكل شخص');
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) {
      showSnack(context, 'أكمل الاسم والرقم أولاً', tone: Tone.wn);
      return;
    }
    final src = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            BButton(label: 'التقاط بالكاميرا', icon: BI.cam, onPressed: () => Navigator.pop(ctx, 'cam')),
            const SizedBox(height: 10),
            BButton(label: 'اختيار من المعرض', icon: BI.img, kind: BtnKind.sec, onPressed: () => Navigator.pop(ctx, 'gal')),
          ]),
        ),
      ),
    );
    if (src == null || !mounted) return;
    final raw = src == 'cam' ? await pickFromCamera() : await pickFromGallery();
    if (raw == null || !mounted) return;
    Uint8List jpeg;
    try {
      jpeg = await prepareUpload(raw);
    } catch (_) {
      if (mounted) showSnack(context, 'الصورة غير صالحة', tone: Tone.er);
      return;
    }
    if (!mounted) return;
    final shot = _Shot(jpeg);
    setState(() => _shots.add(shot));
    final api = context.read<Session>().api;
    try {
      _draftId ??= (await api.createPerson(_body())).id;
      final r = await api.addPhoto(_draftId!, jpeg);
      shot.photoId = r.id;
      if (r.duplicate != null) _dup = r.duplicate;
    } on ApiException catch (e) {
      if (e.code == 'CODE_EXISTS') {
        _shots.remove(shot);
        _error = 'هذا الرقم مستخدم لشخص آخر';
      } else {
        shot.error = e.message;
      }
    } finally {
      shot.uploading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _removeShot(_Shot s) async {
    if (s.uploading) return;
    if (s.ok) {
      final go = await confirmDialog(context, title: 'حذف الصورة', body: 'ستُحذف هذه الصورة وبصمتها من السيرفر.', confirm: 'حذف', danger: true);
      if (!go || !mounted) return;
      try {
        await context.read<Session>().api.deletePhoto(_draftId!, s.photoId!);
      } on ApiException catch (e) {
        if (mounted) showSnack(context, e.message, tone: Tone.er);
        return;
      }
    }
    setState(() => _shots.remove(s));
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final accepted = _shots.where((s) => s.ok).length;
    if (!_editing && accepted < kMinPhotos) {
      final go = await confirmDialog(context,
          title: 'صور أقل من المطلوب',
          body: accepted == 0
              ? 'لم تُضف أي صورة مقبولة. لن يمكن التعرّف على هذا الشخص حتى تضيف صوراً.'
              : 'أضفت $accepted من $kMinPhotos صور مطلوبة. الدقة تكون أضعف مع صور أقل.',
          confirm: 'حفظ رغم ذلك');
      if (!go || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = context.read<Session>().api;
    try {
      if (_editing) {
        await api.updatePerson(widget.person!.id, _body());
      } else if (_draftId != null) {
        await api.updatePerson(_draftId!, _body());
      } else {
        _draftId = (await api.createPerson(_body())).id;
      }
      _draftId = null; // committed
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.code == 'CODE_EXISTS' ? 'هذا الرقم مستخدم لشخص آخر' : e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (_draftId == null) return true;
    final go = await confirmDialog(context,
        title: 'تجاهل الإضافة؟', body: 'سيُحذف الشخص والصور التي رفعتها.', confirm: 'تجاهل', danger: true);
    if (!go) return false;
    try {
      if (mounted) await context.read<Session>().api.deletePerson(_draftId!);
    } catch (_) {}
    _draftId = null;
    return true;
  }

  Future<void> _pickGroup() async {
    final g = await showModalBottomSheet<Object>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 8), children: [
          ListTile(title: const Text('بدون مجموعة'), onTap: () => Navigator.pop(ctx, 'none')),
          for (final g in _groups) ListTile(title: Text(g.name), selected: g.id == _group?.id, onTap: () => Navigator.pop(ctx, g)),
        ]),
      ),
    );
    if (g == null) return;
    setState(() => _group = g is Group ? g : null);
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final init = DateTime.tryParse(_birth ?? '') ?? DateTime(now.year - 30);
    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(1900), lastDate: now);
    if (d != null) setState(() => _birth = isoDate(d));
  }

  @override
  Widget build(BuildContext context) {
    final accepted = _shots.where((s) => s.ok).length;
    final rejectedIdx = _shots.indexWhere((s) => s.error != null);
    final canAdd = !_editing && _shots.where((s) => s.ok || s.uploading).length < kMaxPhotos;

    return PopScope(
      canPop: _draftId == null,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop(false);
      },
      child: ScreenGuard(
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              BAppBar(
                leading: IconBtn(BI.x, tooltip: 'إغلاق', onTap: () => Navigator.of(context).maybePop()),
                title: _editing ? 'تعديل الشخص' : 'إضافة شخص',
              ),
              Expanded(
                child: Form(
                  key: _form,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), children: [
                    BField(
                      label: 'الاسم الكامل',
                      controller: _name,
                      maxLength: 120,
                      textInputAction: TextInputAction.next,
                      validator: (v) => (v == null || v.trim().length < 2) ? 'اكتب الاسم الكامل' : null,
                    ),
                    const SizedBox(height: 11),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: BField(
                          label: 'الرقم',
                          controller: _code,
                          ltr: true,
                          maxLength: 32,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-_/.]'))],
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: _PickerField(label: 'المجموعة', value: _group?.name ?? 'بدون', onTap: _pickGroup)),
                    ]),
                    const SizedBox(height: 11),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: _PickerField(
                          label: 'تاريخ الميلاد',
                          value: _birth == null ? 'اختياري' : formatBirth(_birth),
                          icon: BI.cal,
                          onTap: _pickBirth,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BField(
                          label: 'الهاتف',
                          controller: _phone,
                          ltr: true,
                          maxLength: 20,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]'))],
                        ),
                      ),
                    ]),
                    const SizedBox(height: 11),
                    BField(label: 'ملاحظات', controller: _notes, maxLength: 500, maxLines: 2),
                    if (!_editing) ...[
                      const SizedBox(height: 11),
                      SectHeader('صور الوجه', trailing: '$accepted مقبولة من $kMinPhotos مطلوبة'),
                      const SizedBox(height: 11),
                      GridView.count(
                        crossAxisCount: 5,
                        mainAxisSpacing: 7,
                        crossAxisSpacing: 7,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          for (var i = 0; i < _shots.length; i++) _ShotTile(shot: _shots[i], seed: i, onTap: () => _removeShot(_shots[i])),
                          if (canAdd)
                            InkWell(
                              onTap: _addPhoto,
                              borderRadius: BorderRadius.circular(BasmaRadius.sm),
                              child: CustomPaint(
                                painter: _DashedBorder(),
                                child: const Center(child: BIcon(BI.plus, size: 22, color: BasmaColors.mute)),
                              ),
                            ),
                        ],
                      ),
                      if (rejectedIdx >= 0) ...[
                        const SizedBox(height: 11),
                        MsgBanner(
                          tone: Tone.er,
                          title: 'الصورة ${rejectedIdx < _ordinals.length ? _ordinals[rejectedIdx] : '${rejectedIdx + 1}'} غير مقبولة',
                          body: '${_shots[rejectedIdx].error} اضغط عليها لإزالتها ثم التقط صورة أخرى.',
                        ),
                      ],
                      if (_dup != null) ...[
                        const SizedBox(height: 11),
                        MsgBanner(
                          tone: Tone.wn,
                          title: 'يشبه شخصاً مسجّلاً',
                          bodyWidget: Text.rich(TextSpan(children: [
                            TextSpan(text: '${_dup!.fullName} بنسبة '),
                            TextSpan(text: ltr('${_dup!.similarity.round()}%'), style: const TextStyle(fontFeatures: kTabular)),
                            const TextSpan(text: '. تحقق قبل الحفظ.'),
                          ])),
                        ),
                      ],
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 11),
                      MsgBanner(tone: Tone.er, body: _error),
                    ],
                  ]),
                ),
              ),
              CtaBar(children: [
                BButton(
                  label: _editing ? 'حفظ التعديلات' : 'حفظ الشخص',
                  loading: _saving,
                  onPressed: _shots.any((s) => s.uploading) ? null : _save,
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _PickerField extends StatelessWidget {
  const _PickerField({required this.label, required this.value, required this.onTap, this.icon});
  final String label;
  final String value;
  final VoidCallback onTap;
  final BI? icon;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: BasmaColors.mute)),
        const SizedBox(height: 5),
        Material(
          color: BasmaColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BasmaRadius.sm),
            side: const BorderSide(color: BasmaColors.outline, width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(BasmaRadius.sm),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Row(children: [
                Expanded(child: Text(value, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, fontFeatures: kTabular))),
                // chevron pointing down (design rotates the forward chevron by -90deg)
                if (icon != null)
                  BIcon(icon!, size: 16, color: BasmaColors.mute)
                else
                  const RotatedBox(quarterTurns: 3, child: BIcon(BI.fwd, size: 16, color: BasmaColors.mute)),
              ]),
            ),
          ),
        ),
      ]);
}

class _ShotTile extends StatelessWidget {
  const _ShotTile({required this.shot, required this.seed, required this.onTap});
  final _Shot shot;
  final int seed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bad = shot.error != null;
    Widget img = Image.memory(shot.bytes, fit: BoxFit.cover);
    if (bad) img = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5), child: img);
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BasmaRadius.sm),
        child: Stack(fit: StackFit.expand, children: [
          img,
          if (bad)
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: BasmaColors.error, width: 2),
                borderRadius: BorderRadius.circular(BasmaRadius.sm),
              ),
            ),
          if (shot.uploading) Container(color: const Color(0x80000000), child: const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))),
          if (!shot.uploading)
            PositionedDirectional(
              top: 5,
              start: 5,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: bad ? BasmaColors.error : BasmaColors.success,
                  border: Border.all(color: BasmaColors.onPrimary, width: 2),
                ),
                alignment: Alignment.center,
                child: BIcon(bad ? BI.x : BI.check, size: 11, color: BasmaColors.onPrimary, strokeWidth: 2.6),
              ),
            ),
        ]),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(BasmaRadius.sm)).deflate(.75);
    canvas.drawRRect(r, Paint()..color = BasmaColors.surface);
    final path = Path()..addRRect(r);
    final paint = Paint()
      ..color = BasmaColors.dashed
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
