import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../theme.dart';
import 'study_logs_screen.dart';

/// Matches YPT Android's Calendar tab (`Screenshot_20261231-210242.YPT.png`).
/// Fetches real monthly daily study records from `POST /logs/range/days`.
class CalendarView extends StatefulWidget {
  const CalendarView({super.key});

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  late DateTime _month;
  bool _loading = false;
  bool _showZeroDays = false;
  Map<String, int> _dayStudyMs = {};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMonth());
  }

  Future<void> _loadMonth() async {
    final st = context.read<AppState>();
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final report = await st.fetchMyMonthLogs(_month);
      if (!mounted) return;
      final map = <String, int>{};
      if (report != null) {
        for (final d in report.days) {
          map[d.date] = d.studyMs;
        }
      }
      setState(() {
        _dayStudyMs = map;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shiftMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta, 1));
    _loadMonth();
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final now = DateTime.now();
    final todayIso = fmtYptIsoDate(now);
    final todayLiveMs =
        st.todayStudyMs + (st.studying ? st.elapsed.inMilliseconds : 0);

    final merged = Map<String, int>.from(_dayStudyMs);
    if (_month.year == now.year && _month.month == now.month) {
      final existing = merged[todayIso] ?? 0;
      if (todayLiveMs > existing) merged[todayIso] = todayLiveMs;
    }

    final nextMonth = DateTime(_month.year, _month.month + 1, 1);
    final monthTitle = _month.year == now.year
        ? fmtYptMonthShort(_month.month)
        : '${fmtYptMonthShort(_month.month)} ${_month.year}';

    return SafeArea(
      bottom: false,
      child: YptConstrainedBody(
        maxWidth: 720,
        child: RefreshIndicator(
          onRefresh: _loadMonth,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 112),
            children: [
              // Month title + prev/next + zero-day toggle
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
                child: Row(
                  children: [
                    Text(
                      monthTitle,
                      style: const TextStyle(
                        color: YptColors.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_loading) ...[
                      const SizedBox(width: 12),
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: YptColors.orange,
                        ),
                      ),
                    ],
                    const Spacer(),
                    IconButton(
                      tooltip: text('show_all_days'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.filter_alt_outlined,
                        size: 19,
                        color: _showZeroDays
                            ? YptColors.orange
                            : YptColors.textSecondary,
                      ),
                      onPressed: () =>
                          setState(() => _showZeroDays = !_showZeroDays),
                    ),
                    IconButton(
                      tooltip: text('previous_month'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_left,
                          color: YptColors.textSecondary),
                      onPressed: () => _shiftMonth(-1),
                    ),
                    IconButton(
                      tooltip: text('next_month'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_right,
                          color: YptColors.textSecondary),
                      onPressed: () => _shiftMonth(1),
                    ),
                  ],
                ),
              ),
              // Weekday headers
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: const [
                    'Mon',
                    'Tue',
                    'Wed',
                    'Thu',
                    'Fri',
                    'Sat',
                    'Sun',
                  ]
                      .map((w) => Expanded(
                            child: Text(
                              w,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: YptColors.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ))
                      .toList(),
                ),
              ),
              const Divider(height: 1, color: YptColors.divider),
              _MonthGrid(
                monthStart: _month,
                studyByIso: merged,
                todayIso: todayIso,
                showZeroDays: _showZeroDays,
                onTapDay: (date) => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => StudyLogsScreen(initialDate: date),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              // Subtle preview header for next month matching YPT screenshot 210242
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _shiftMonth(1),
                    child: Text(
                      '${fmtYptMonthShort(nextMonth.month)} ${nextMonth.year}',
                      style: const TextStyle(
                        color: YptColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  final DateTime monthStart;
  final Map<String, int> studyByIso;
  final String todayIso;
  final bool showZeroDays;
  final void Function(DateTime date) onTapDay;

  const _MonthGrid({
    required this.monthStart,
    required this.studyByIso,
    required this.todayIso,
    required this.showZeroDays,
    required this.onTapDay,
  });

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(monthStart.year, monthStart.month + 1, 0).day;
    final leadingEmpty = monthStart.weekday - 1; // Mon = 0 .. Sun = 6
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;
    final weekCount = totalCells ~/ 7;

    return Column(
      children: [
        for (var week = 0; week < weekCount; week++) ...[
          SizedBox(
            height: 82,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var col = 0; col < 7; col++)
                  _buildCell(week * 7 + col, leadingEmpty, daysInMonth),
              ],
            ),
          ),
          const Divider(height: 1, color: YptColors.divider),
        ],
      ],
    );
  }

  Widget _buildCell(int cellIndex, int leadingEmpty, int daysInMonth) {
    final dayNum = cellIndex - leadingEmpty + 1;
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const Expanded(child: SizedBox.shrink());
    }
    final date = DateTime(monthStart.year, monthStart.month, dayNum);
    final iso = fmtYptIsoDate(date);
    final isToday = iso == todayIso;
    final hasRecord = studyByIso.containsKey(iso);
    final studyMs = studyByIso[iso] ?? 0;
    final showPill = (hasRecord && studyMs > 0) || (hasRecord && showZeroDays) || (isToday && studyMs > 0) || (showZeroDays && isToday);
    final isWeekend = date.weekday == 6 || date.weekday == 7;

    return Expanded(
      child: InkWell(
        onTap: () => onTapDay(date),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(1, 8, 1, 4),
          child: Column(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: isToday
                    ? const BoxDecoration(
                        color: YptColors.todayBadgeBg,
                        shape: BoxShape.circle,
                      )
                    : null,
                child: Text(
                  '$dayNum',
                  style: TextStyle(
                    color: isToday
                        ? const Color(0xFF111111)
                        : isWeekend
                            ? YptColors.textSecondary
                            : YptColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (showPill)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  decoration: BoxDecoration(
                    color: YptColors.calPillBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined,
                          size: 10, color: YptColors.orange),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          fmtYptHm(studyMs),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: const TextStyle(
                            color: YptColors.orange,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
