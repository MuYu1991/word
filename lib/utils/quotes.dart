import '../utils/normalize.dart';

const fallbackQuotes = [
  '每天进步一点点',
  '坚持比天赋更重要',
  '今日事今日毕',
  '积少成多，水滴石穿',
  '学而时习之',
  '不积跬步，无以至千里',
  '温故而知新',
  '业精于勤',
];

/// 离线兜底：按日期 + seed 稳定选一条（不同页面 seed 不同）
String dailyQuote({DateTime? dt, int seed = 0}) {
  final key = dayKey(dt);
  final idx = (key.hashCode.abs() + seed.abs()) % fallbackQuotes.length;
  return fallbackQuotes[idx];
}

String todayLabel([DateTime? dt]) {
  final d = dt ?? DateTime.now();
  const week = ['一', '二', '三', '四', '五', '六', '日'];
  return '${d.month}月${d.day}日 周${week[d.weekday - 1]}';
}
