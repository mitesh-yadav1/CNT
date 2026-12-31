import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';

class StudyLogsScreen extends StatefulWidget {
  final DateTime? initialDate;
  const StudyLogsScreen({super.key, this.initialDate});

  @override
  State<StudyLogsScreen> createState() => _StudyLogsScreenState();
}

class _StudyLogsScreenState extends State<StudyLogsScreen> {
  late DateTime _selectedDate;
  bool _loading = true;
  String? _error;
  List<DaySessionLog> _sessions = const [];

  @override
  void initState() {
    super.initState();
    final base = widget.initialDate ?? DateTime.now();
    _selectedDate = DateTime(base.year, base.month, base.day);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context
          .read<AppState>()
          .fetchDaySessions(fmtYptIsoDate(_selectedDate));
      if (!mounted) return;
      setState(() {
        _sessions = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppText.formatError(context.read<AppState>().languageCode, e);
        _loading = false;
      });
    }
  }

  Color _colorFor(AppState st, DaySessionLog s) {
    if (s.colorValue != null && s.colorValue != 0) {
      return Color(s.colorValue!);
    }
    final key = s.subjectTitle.trim().toLowerCase();
    for (final subj in st.user?.subjects ?? const <Subject>[]) {
      if (subj.title.trim().toLowerCase() == key) return subj.color;
    }
    return YptColors.orange;
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final weekStart =
        _selectedDate.subtract(Duration(days: _selectedDate.weekday - 1));
    final weekDays = [
      for (var i = 0; i < 7; i++) weekStart.add(Duration(days: i)),
    ];
    final hasTimestamps = _sessions.any((s) => s.startedAt != null);

    return Scaffold(
      backgroundColor: YptColors.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(text('add_edit_study_logs')),
        actions: [
          IconButton(
            tooltip: text('refresh'),
            icon: const Icon(Icons.refresh, size: 21),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: YptConstrainedBody(
        maxWidth: 640,
        child: Column(
          children: [
            // Week selector strip matching YPT screenshot 210301
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: YptColors.divider)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: Column(
                      children: [
                        Text(
                          '${_selectedDate.year}',
                          style: const TextStyle(
                            color: YptColors.textSecondary,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_selectedDate.month}',
                          style: const TextStyle(
                            color: YptColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final day in weekDays)
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() => _selectedDate = day);
                          _load();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              Text(
                                fmtYptWeekdayShort(day),
                                style: TextStyle(
                                  color: _sameDay(day, _selectedDate)
                                      ? YptColors.textPrimary
                                      : YptColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${day.day}',
                                style: TextStyle(
                                  color: _sameDay(day, _selectedDate)
                                      ? YptColors.textPrimary
                                      : YptColors.textSecondary,
                                  fontSize: 14,
                                  fontWeight: _sameDay(day, _selectedDate)
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                width: 18,
                                height: 2,
                                color: _sameDay(day, _selectedDate)
                                    ? YptColors.textPrimary
                                    : Colors.transparent,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: YptColors.overdueAccent),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: _load,
                                  icon: const Icon(Icons.refresh),
                                  label: Text(text('retry')),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _sessions.isEmpty
                          ? _buildEmptyOrFallback(st, text)
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(8, 12, 12, 24),
                              children: _buildTimelineRows(st, hasTimestamps),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyOrFallback(AppState st, String Function(String) text) {
    final isToday = _sameDay(_selectedDate, DateTime.now());
    final subjects = isToday
        ? (st.user?.subjects ?? const <Subject>[])
            .where((s) => st.subjectStudyMs(s) > 0)
            .toList()
        : const <Subject>[];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: YptColors.card,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(
                text('no_sessions_today'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: YptColors.textSecondary,
                  fontSize: 13.5,
                ),
              ),
              if (subjects.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  text('no_sessions_hint'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: YptColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (subjects.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final s in subjects) ...[
            _TimelineCard(
              timeLabel: text('today_label'),
              title: s.title,
              durationLabel: fmtYptHuman(st.subjectStudyMs(s)),
              color: s.color,
              height: 60,
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  List<Widget> _buildTimelineRows(AppState st, bool hasTimestamps) {
    final rows = <Widget>[];
    for (var i = 0; i < _sessions.length; i++) {
      final session = _sessions[i];
      final color = _colorFor(st, session);
      final minutes = session.durationMs / 60000.0;
      final cardHeight = (46.0 + minutes * 1.15).clamp(52.0, 120.0);
      final timeLabel = session.startedAt != null
          ? fmtYptTime12h(session.startedAt!)
          : '${i + 1}';

      rows.add(
        _TimelineCard(
          timeLabel: timeLabel,
          title: session.subjectTitle,
          durationLabel: fmtYptHuman(session.durationMs),
          color: color,
          height: cardHeight,
        ),
      );

      if (hasTimestamps && i + 1 < _sessions.length) {
        final next = _sessions[i + 1];
        if (session.endedAt != null && next.startedAt != null) {
          final gapMs = next.startedAt!.difference(session.endedAt!).inMilliseconds;
          if (gapMs >= 1000) {
            final gapMin = gapMs / 60000.0;
            final gapHeight = (30.0 + gapMin * 0.45).clamp(32.0, 210.0);
            rows.add(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 62,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6, right: 8),
                        child: Text(
                          fmtYptTime12h(session.endedAt!),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: YptColors.textMuted,
                            fontSize: 10.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: gapHeight,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.topLeft,
                        child: Text(
                          '+ ${fmtYptHuman(gapMs)}',
                          style: const TextStyle(
                            color: YptColors.textMuted,
                            fontSize: 12.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
        }
      } else {
        rows.add(const SizedBox(height: 6));
      }
    }
    return rows;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _TimelineCard extends StatelessWidget {
  final String timeLabel;
  final String title;
  final String durationLabel;
  final Color color;
  final double height;

  const _TimelineCard({
    required this.timeLabel,
    required this.title,
    required this.durationLabel,
    required this.color,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: Text(
                timeLabel,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: YptColors.textMuted,
                  fontSize: 10.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: const Color(0xFF1D1D1D),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 4.5,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: YptColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          durationLabel,
                          style: const TextStyle(
                            color: YptColors.textSecondary,
                            fontSize: 12.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Align(
                    alignment: Alignment.topRight,
                    child: Icon(Icons.more_vert,
                        size: 16, color: YptColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
