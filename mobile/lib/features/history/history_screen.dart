import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/paged.dart';
import '../../data/format.dart';
import '../../data/models.dart';
import '../../state/session.dart';

/// Screen 6 — سجلّي (the searcher's own searches only; enforced by the server).
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final PagedController<HistoryItem> _pc;
  bool _filtering = false;
  String _q = '';

  @override
  void initState() {
    super.initState();
    final api = context.read<Session>().api;
    _pc = PagedController((page) => api.history(page: page))..addListener(() => setState(() {}));
    _pc.refresh();
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _q.isEmpty
        ? _pc.items
        : _pc.items.where((e) => (e.personName ?? 'لا يوجد تطابق').contains(_q)).toList();

    // Group by local day, preserving server order (newest first).
    final groups = <String, List<HistoryItem>>{};
    for (final it in items) {
      final k = it.createdAt == null ? '' : dayLabel(it.createdAt!);
      (groups[k] ??= []).add(it);
    }

    return SafeArea(
      bottom: false,
      child: Column(children: [
        BAppBar(
          title: 'سجلّي',
          subtitle: const Text('عمليات البحث التي أجريتها'),
          actions: [IconBtn(_filtering ? BI.x : BI.search, tooltip: 'بحث', onTap: () => setState(() {
                _filtering = !_filtering;
                if (!_filtering) _q = '';
              }))],
        ),
        if (_filtering)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SearchBox(hint: 'ابحث بالاسم', maxLength: 60, onChanged: (v) => setState(() => _q = v.trim())),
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
                  for (final e in groups.entries) ...[
                    SectHeader(e.key, trailing: countPhrase(e.value.length)),
                    const SizedBox(height: 12),
                    CardList(children: [for (final it in e.value) _row(it)]),
                    const SizedBox(height: 12),
                  ],
                  if (_pc.loading) const StateView.loading(),
                  if (_pc.error != null) StateView.message(_pc.error, onRetry: _pc.more),
                  if (!_pc.loading && _pc.error == null && items.isEmpty)
                    const StateView.message('لا توجد عمليات بحث بعد', icon: BI.clock),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _row(HistoryItem it) {
    final none = it.status == MatchStatus.noMatch;
    final state = none
        ? ''
        : switch (it.feedback) { true => '، مؤكَّد', false => '، ليس هو', null => '، بانتظار تأكيدك' };
    return ListRow(
      leading: none ? const Avatar(icon: BI.x, neutral: true) : Avatar(name: it.personName),
      title: Text(none ? 'لا يوجد تطابق' : (it.personName ?? '—')),
      subtitle: Text('${formatTime(it.createdAt)}$state'),
      trailing: SimilarityPill(
        similarity: it.similarity,
        status: switch (it.status) { MatchStatus.match => 'match', MatchStatus.possible => 'possible', _ => 'no_match' },
      ),
    );
  }
}

