import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';
import 'study_logs_screen.dart';

/// Matches YPT Android's Planner daily 10-minute timetable grid (5 AM → 4 AM).
class PlannerView extends StatefulWidget {
  const PlannerView({super.key});

  @override
  State<PlannerView> createState() => _PlannerViewState();
}

class _PlannerViewState extends State<PlannerView> {
  List<DaySessionLog> _sessions = const [];
  bool _showGridColors = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSessions());
  }

  Future<void> _loadSessions() async {
    final st = context.read<AppState>();
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final list = await st.fetchDaySessions(fmtYptIsoDate(DateTime.now()));
      if (!mounted) return;
      setState(() {
        _sessions = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _colorFor(AppState st, DaySessionLog s) {
    if (s.colorValue != null && s.colorValue != 0) return Color(s.colorValue!);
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
    final now = DateTime.now();
    final totalMs =
        st.todayStudyMs + (st.studying ? st.elapsed.inMilliseconds : 0);
    final subjects = (st.user?.subjects ?? const <Subject>[])
        .where((s) =>
            st.subjectStudyMs(s) > 0 || st.activeSubject?.id == s.id)
        .toList();

    // Build 24h × 6 (10-minute slots) occupancy map starting at 05:00 AM.
    final slotColors = List<Color?>.filled(24 * 6, null);
    if (_showGridColors) {
      for (final s in _sessions) {
        if (s.startedAt == null || s.endedAt == null) continue;
        final color = _colorFor(st, s);
        final startMin = ((s.startedAt!.hour - 5 + 24) % 24) * 60 + s.startedAt!.minute;
        final durMin = (s.endedAt!.difference(s.startedAt!).inMilliseconds / 60000.0)
            .clamp(0.0, 24 * 60.0);
        final endMin = (startMin + durMin).clamp(0.0, 24 * 60.0);
        final firstSlot = (startMin ~/ 10).clamp(0, 143);
        final lastSlot = ((endMin - 0.01) ~/ 10).clamp(firstSlot, 143);
        for (var idx = firstSlot; idx <= lastSlot; idx++) {
          slotColors[idx] = color;
        }
      }
      // If a timer is actively running, paint the current active slot live.
      if (st.studying && st.activeSubject != null) {
        final end = DateTime.now();
        final start = end.subtract(st.elapsed);
        final startMin = ((start.hour - 5 + 24) % 24) * 60 + start.minute;
        final durMin = (st.elapsed.inMilliseconds / 60000.0).clamp(1.0, 24 * 60.0);
        final endMin = (startMin + durMin).clamp(0.0, 24 * 60.0);
        final firstSlot = (startMin ~/ 10).clamp(0, 143);
        final lastSlot = ((endMin - 0.01) ~/ 10).clamp(firstSlot, 143);
        for (var idx = firstSlot; idx <= lastSlot; idx++) {
          slotColors[idx] = st.activeSubject!.color;
        }
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Text(
                fmtYptFullDate(now),
                style: const TextStyle(
                  color: YptColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Text(
                fmtYptHeaderHm(totalMs),
                style: const TextStyle(
                  color: YptColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.4,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: YptColors.divider),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left column: subject summary + To-do shortcut
              Expanded(
                flex: 53,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                  children: [
                    if (subjects.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          text('tap_subject'),
                          style: const TextStyle(
                            color: YptColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    for (final s in subjects) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 3.5,
                              height: 14,
                              decoration: BoxDecoration(
                                color: s.color,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: YptColors.textPrimary,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              fmtYptClock(
                                st.subjectStudyMs(s) +
                                    (st.activeSubject?.id == s.id
                                        ? st.elapsed.inMilliseconds
                                        : 0),
                              ),
                              style: const TextStyle(
                                color: YptColors.textSecondary,
                                fontSize: 13,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    const Divider(height: 1, color: YptColors.divider),
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const StudyLogsScreen()),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: YptColors.cardAlt,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.add,
                                  size: 16, color: YptColors.textSecondary),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              text('study_logs'),
                              style: const TextStyle(
                                color: YptColors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1, color: YptColors.divider),
              // Right column: 24-hour × 6 (10-min) vertical grid (5 AM -> 4 AM)
              Expanded(
                flex: 47,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 8, 8),
                  child: Column(
                    children: [
                      for (var row = 0; row < 24; row++)
                        Expanded(
                          child: Row(
                            children: [
                              SizedBox(
                                width: 20,
                                child: Text(
                                  '${((row + 5) % 12 == 0) ? 12 : (row + 5) % 12}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: YptColors.textMuted,
                                    fontSize: 9.5,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ),
                              for (var col = 0; col < 6; col++)
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: slotColors[row * 6 + col] ??
                                          Colors.transparent,
                                      border: Border.all(
                                        color: const Color(0xFF222222),
                                        width: 0.4,
                                      ),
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
            ],
          ),
        ),
        // Bottom subtle toolbar matching YPT screenshot 210343
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
          child: Row(
            children: [
              IconButton(
                tooltip: text('planner'),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _showGridColors
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 19,
                  color: YptColors.textSecondary,
                ),
                onPressed: () =>
                    setState(() => _showGridColors = !_showGridColors),
              ),
              IconButton(
                tooltip: text('add_edit_study_logs'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 19,
                  color: YptColors.textSecondary,
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const StudyLogsScreen()),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: text('refresh'),
                visualDensity: VisualDensity.compact,
                icon: _loading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 1.8),
                      )
                    : const Icon(Icons.refresh,
                        size: 18, color: YptColors.textSecondary),
                onPressed: _loading ? null : _loadSessions,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
