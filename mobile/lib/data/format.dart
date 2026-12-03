import 'package:intl/intl.dart';

/// Formatting helpers. Numbers stay Latin with tabular figures (design rule);
/// month/day names are Arabic (Levantine month names, as in the design).

/// Wraps a number/percent in a left-to-right isolate so "55%" is not shown
/// as "%55" inside Arabic text.
String ltr(String s) => '\u2066$s\u2069';

String formatSeconds(int ms) => (ms / 1000).toStringAsFixed(2);

String formatBirth(String? iso) {
  if (iso == null) return '';
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)} / ${two(d.month)} / ${d.year}';
}

const _levantMonths = [
  'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران',
  'تموز', 'آب', 'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول',
];
const _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _shortDays = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];

/// "الأربعاء 2 كانون الأول"
String formatLongDate(DateTime d) => '${_days[d.weekday - 1]} ${d.day} ${_levantMonths[d.month - 1]}';

String shortDay(DateTime d) => _shortDays[d.weekday - 1];

/// "2:58 م"
String formatTime(DateTime? d) {
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'ص' : 'م'}';
}

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// "اليوم" / "أمس" / "2 كانون الأول"
String dayLabel(DateTime d) {
  final now = DateTime.now();
  if (sameDay(d, now)) return 'اليوم';
  if (sameDay(d, now.subtract(const Duration(days: 1)))) return 'أمس';
  return '${d.day} ${_levantMonths[d.month - 1]}${d.year != now.year ? ' ${d.year}' : ''}';
}

/// Arabic count phrase: 1 عملية، 2 عمليتان، 3-10 عمليات، 11+ عملية
String countPhrase(int n, {String one = 'عملية', String two = 'عمليتان', String few = 'عمليات'}) {
  if (n == 1) return '1 $one';
  if (n == 2) return two;
  if (n >= 3 && n <= 10) return '$n $few';
  return '$n $one';
}

String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

final _grp = NumberFormat('#,##0', 'en');
String groupNum(num n) => _grp.format(n);
