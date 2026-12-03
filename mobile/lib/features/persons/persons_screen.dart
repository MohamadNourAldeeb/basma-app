import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/paged.dart';
import '../../core/widgets/photos.dart';
import '../../data/format.dart';
import '../../data/models.dart';
import '../../state/session.dart';
import 'person_form_screen.dart';
import 'person_profile_screen.dart';

/// Screen 8 — قائمة الأشخاص (admin).
class PersonsScreen extends StatefulWidget {
  const PersonsScreen({super.key, this.singlePhotoOnly = false});
  final bool singlePhotoOnly;
  @override
  State<PersonsScreen> createState() => _PersonsScreenState();
}

class _PersonsScreenState extends State<PersonsScreen> {
  late final PagedController<Person> _pc;
  List<Group> _groups = [];
  String? _groupId;
  String _q = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    final api = context.read<Session>().api;
    _pc = PagedController((page) => api.persons(
          q: _q.isEmpty ? null : _q,
          groupId: _groupId,
          singlePhoto: widget.singlePhotoOnly ? true : null,
          page: page,
        ))
      ..addListener(() => setState(() {}));
    _pc.refresh();
    api.groups().then((g) {
      if (mounted) setState(() => _groups = g);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _pc.dispose();
    super.dispose();
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _q = v.trim();
      _pc.refresh();
    });
  }

  Future<void> _open(Person p) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonProfileScreen(personId: p.id)));
    _pc.refresh();
  }

  Future<void> _add() async {
    final created = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PersonFormScreen()));
    if (created == true) _pc.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final body = Stack(children: [
      Column(children: [
        BAppBar(
          leading: widget.singlePhotoOnly ? const BackBtn() : null,
          title: widget.singlePhotoOnly ? 'أشخاص بصورة واحدة' : 'الأشخاص',
          subtitle: Text('${groupNum(_pc.total)} شخصاً', style: const TextStyle(fontFeatures: kTabular)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [
            SearchBox(hint: 'ابحث بالاسم أو الرقم', onChanged: _onQuery, maxLength: 80),
            if (_groups.isNotEmpty) ...[
              const SizedBox(height: 12),
              ChipRow(children: [
                BChip('الكل', selected: _groupId == null, onTap: () {
                  _groupId = null;
                  _pc.refresh();
                }),
                for (final g in _groups)
                  BChip(g.name, selected: _groupId == g.id, onTap: () {
                    _groupId = g.id;
                    _pc.refresh();
                  }),
              ]),
            ],
            const SizedBox(height: 12),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _pc.refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: _pc.onScroll,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                children: [
                  if (_pc.items.isNotEmpty)
                    CardList(children: [
                      for (var i = 0; i < _pc.items.length; i++) _row(_pc.items[i], i),
                    ]),
                  if (_pc.loading) const StateView.loading(),
                  if (_pc.error != null) StateView.message(_pc.error, onRetry: _pc.more),
                  if (!_pc.loading && _pc.error == null && _pc.items.isEmpty)
                    const StateView.message('لا يوجد أشخاص مطابقون', icon: BI.users),
                ],
              ),
            ),
          ),
        ),
      ]),
      if (!widget.singlePhotoOnly)
        PositionedDirectional(
          end: 18,
          bottom: 18,
          child: Material(
            color: BasmaColors.primary,
            borderRadius: BorderRadius.circular(18),
            elevation: 6,
            shadowColor: const Color(0x5915163F),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _add,
              child: const Padding(
                padding: EdgeInsetsDirectional.fromSTEB(20, 0, 18, 0),
                child: SizedBox(
                  height: 52,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    BIcon(BI.uplus, color: BasmaColors.onPrimary),
                    SizedBox(width: 8),
                    Text('إضافة شخص', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: BasmaColors.onPrimary)),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);

    final content = SafeArea(bottom: false, child: body);
    return widget.singlePhotoOnly ? Scaffold(body: content) : content;
  }

  Widget _row(Person p, int i) => ListRow(
        onTap: () => _open(p),
        leading: AuthPhoto(url: p.primaryPhotoUrl, size: 40, circle: true, seed: i),
        title: Text(p.fullName, overflow: TextOverflow.ellipsis),
        subtitle: Text.rich(TextSpan(children: [
          if (p.group != null) TextSpan(text: '${p.group!.name}، '),
          if (p.code != null)
            WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: Num(p.code!, style: const TextStyle(fontSize: 12, color: BasmaColors.mute))),
        ])),
        trailing: p.photoCount <= 1
            ? StatusPill(p.photoCount == 0 ? 'بلا صور' : 'صورة واحدة', tone: p.photoCount == 0 ? Tone.er : Tone.wn, icon: BI.alert)
            : StatusPill(p.photoCount == 2 ? 'صورتان' : '${p.photoCount} صور', tone: Tone.pl),
      );
}
