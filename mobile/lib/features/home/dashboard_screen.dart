import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../data/format.dart';
import '../../data/models.dart';
import '../../state/session.dart';
import '../persons/persons_screen.dart';

/// Screen 7 — الرئيسية (admin).
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Dashboard? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.dashboard();
      if (mounted) {
        setState(() {
        _d = d;
        _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<Session, User?>((s) => s.user);
    final first = (user?.fullName ?? '').split(' ').first;
    final d = _d;
    return SafeArea(
      bottom: false,
      child: Column(children: [
        BAppBar(
          title: 'مرحباً $first',
          subtitle: Text(formatLongDate(DateTime.now())),
          subtitleAbove: true,
          actions: [Avatar(name: user?.fullName)],
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              children: d == null
                  ? [_error != null ? StateView.message(_error, onRetry: _load) : const StateView.loading()]
                  : [
                      InkPanel(
                        radius: BasmaRadius.lg,
                        ridgeSize: 240,
                        ridgeOffset: const Offset(-80, -70),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('عمليات البحث اليوم', style: TextStyle(fontSize: 12.5, color: Color(0xCCFFFFFF))),
                              Text(groupNum(d.searchesToday),
                                  style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700, height: 1.15, fontFeatures: kTabular)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            const Text('منها تطابق', style: TextStyle(fontSize: 12.5, color: Color(0xCCFFFFFF))),
                            Text('${d.matchRateToday.round()}%',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, fontFeatures: kTabular)),
                          ]),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: _Stat(label: 'الأشخاص المسجّلون', value: groupNum(d.personsTotal))),
                        const SizedBox(width: 10),
                        Expanded(child: _Stat(label: 'متوسط زمن البحث', value: formatSeconds(d.avgSearchMs.round()), unit: 'ث')),
                      ]),
                      const SizedBox(height: 12),
                      BCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(children: [
                          SectHeader('البحث خلال الأسبوع',
                              trailing: '${groupNum(d.week.fold<int>(0, (a, b) => a + b.count))} عملية'),
                          const SizedBox(height: 22),
                          _WeekChart(week: d.week),
                        ]),
                      ),
                      if (d.singlePhotoPersons > 0) ...[
                        const SizedBox(height: 12),
                        InkWell(
                          borderRadius: BorderRadius.circular(BasmaRadius.sm),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => const PersonsScreen(singlePhotoOnly: true))),
                          child: MsgBanner(
                            tone: Tone.wn,
                            title: d.singlePhotoPersons == 1
                                ? 'شخص واحد لديه صورة واحدة'
                                : '${d.singlePhotoPersons} ${d.singlePhotoPersons <= 10 ? 'أشخاص لديهم' : 'شخصاً لديهم'} صورة واحدة',
                            body: 'أضف لهم صوراً لرفع دقة المطابقة.',
                          ),
                        ),
                      ],
                    ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.unit});
  final String label;
  final String value;
  final String? unit;
  @override
  Widget build(BuildContext context) => BCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: BasmaColors.mute)),
          Text.rich(TextSpan(children: [
            TextSpan(text: value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, fontFeatures: kTabular)),
            if (unit != null) TextSpan(text: ' $unit', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          ])),
        ]),
      );
}

class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.week});
  final List<DayCount> week;

  @override
  Widget build(BuildContext context) {
    final days = week.length > 7 ? week.sublist(week.length - 7) : week;
    final maxV = days.fold<int>(0, (a, b) => math.max(a, b.count));
    final maxI = days.indexWhere((e) => e.count == maxV && maxV > 0);
    final today = DateTime.now();
    return Column(children: [
      SizedBox(
        height: 70,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0) const SizedBox(width: 9),
            Expanded(
              child: Semantics(
                label: '${days[i].count}',
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                  FractionallySizedBox(
                    heightFactor: maxV == 0 ? .04 : math.max(.04, days[i].count / maxV),
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      decoration: BoxDecoration(
                        color: i == maxI ? BasmaColors.primary : BasmaColors.primaryContainer,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2)),
                      ),
                    ),
                  ),
                  if (i == maxI)
                    Positioned(
                      top: -18,
                      child: Text('${days[i].count}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: BasmaColors.primary, fontFeatures: kTabular)),
                    ),
                ]),
              ),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 0; i < days.length; i++) ...[
          if (i > 0) const SizedBox(width: 9),
          Expanded(
            child: Text(
              days[i].date == null ? '' : (sameDay(days[i].date!, today) ? 'اليوم' : shortDay(days[i].date!)),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: i == maxI ? BasmaColors.primary : BasmaColors.mute,
                fontWeight: i == maxI ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ]),
    ]);
  }
}
