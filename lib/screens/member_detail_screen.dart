import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../main.dart' show kBrand, kCard;
import '../models.dart';
import '../theme.dart';
import 'timer_view.dart' show fmtMs;

class MemberDetailScreen extends StatefulWidget {
  final Group group;
  final GroupMember member;

  const MemberDetailScreen({
    super.key,
    required this.group,
    required this.member,
  });

  @override
  State<MemberDetailScreen> createState() => _MemberDetailScreenState();
}

class _MemberDetailScreenState extends State<MemberDetailScreen> {
  late GroupMember _member;
  MemberDialogInfo? _dialog;
  MemberRangeReport? _report;
  MemberRangeReport? _historyReport;
  DateTime? _historyMonth;
  bool _historyLoading = false;
  Timer? _liveTicker;
  bool _loadingDetails = true;
  bool _refreshing = false;
  bool _nudging = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _member = widget.member;
    _liveTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _member.studying) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDetails();
    });
  }

  @override
  void dispose() {
    _liveTicker?.cancel();
    super.dispose();
  }

  DateTime _referenceDate(AppState app) {
    final candidates = [_member.studyDate, app.activeStatsDate];
    for (final raw in candidates) {
      if (raw.length >= 10) {
        final parsed = DateTime.tryParse(raw.substring(0, 10));
        if (parsed != null) return parsed;
      }
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  String _isoDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  Future<void> _loadDetails({bool refreshMembers = false}) async {
    final app = context.read<AppState>();
    setState(() {
      if (_report == null) _loadingDetails = true;
      _refreshing = refreshMembers;
      _loadError = null;
    });
    if (refreshMembers) {
      try {
        final isJoined = app.joinedGroups.any((g) => g.id == widget.group.id);
        final members =
            await app.fetchMembers(widget.group.id, isLooking: !isJoined);
        if (!mounted) return;
        for (final item in members) {
          if (item.userId == _member.userId) {
            _member = item;
            break;
          }
        }
      } catch (e) {
        if (mounted) _loadError = AppText.formatError(app.languageCode, e);
      }
    }

    final ref = _referenceDate(app);
    final weekStart = ref.subtract(Duration(days: ref.weekday - 1));
    final monthStart = DateTime(ref.year, ref.month, 1);
    final rangeStart = weekStart.isBefore(monthStart) ? weekStart : monthStart;
    final rangeEndExclusive = ref.add(const Duration(days: 1));

    try {
      final results = await Future.wait<Object?>([
        app.fetchMemberDialog(widget.group.id, _member).catchError((_) => null),
        app.fetchMemberRangeDays(
          _member.userId,
          start: rangeStart,
          end: rangeEndExclusive,
        ),
      ]);
      if (!mounted) return;
      _dialog = results[0] as MemberDialogInfo?;
      _report = results[1] as MemberRangeReport;
      _historyMonth ??= DateTime(ref.year, ref.month, 1);
      if (_historyMonth!.year == ref.year && _historyMonth!.month == ref.month) {
        _historyReport = _report;
      }
    } catch (e) {
      if (mounted) _loadError ??= AppText.formatError(app.languageCode, e);
    } finally {
      if (mounted) {
        setState(() {
          _loadingDetails = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _selectHistoryMonth(DateTime monthStart) async {
    if (_historyLoading) return;
    final app = context.read<AppState>();
    final ref = _referenceDate(app);
    final normalized = DateTime(monthStart.year, monthStart.month, 1);
    setState(() {
      _historyMonth = normalized;
      _historyLoading = true;
    });
    if (normalized.year == ref.year && normalized.month == ref.month && _report != null) {
      setState(() {
        _historyReport = _report;
        _historyLoading = false;
      });
      return;
    }
    final nextMonth = DateTime(normalized.year, normalized.month + 1, 1);
    try {
      final report = await app.fetchMemberRangeDays(
        _member.userId,
        start: normalized,
        end: nextMonth,
      );
      if (!mounted) return;
      setState(() {
        _historyReport = report;
        _historyLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _nudge() async {
    if (_nudging) return;
    final app = context.read<AppState>();
    String text(String key) => AppText.text(app.languageCode, key);
    setState(() => _nudging = true);
    try {
      await app.nudgeGroupMember(widget.group.id, _member.userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${text('nudge_sent')}: ${_member.nickname}')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${text('could_not_nudge')}: $error')),
      );
    } finally {
      if (mounted) setState(() => _nudging = false);
    }
  }

  String _formatStartTime(DateTime? dt) {
    if (dt == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}';
  }

  int _sumForRange(DateTime start, DateTime end, String todayIso, int todayLiveMs) {
    final days = _report?.days ?? const <MemberDayRecord>[];
    final startIso = _isoDate(start);
    final endIso = _isoDate(end);
    var total = 0;
    var sawToday = false;
    for (final day in days) {
      if (day.date.compareTo(startIso) < 0 || day.date.compareTo(endIso) > 0) {
        continue;
      }
      if (day.date == todayIso) {
        sawToday = true;
        total += todayLiveMs > day.studyMs ? todayLiveMs : day.studyMs;
      } else {
        total += day.studyMs;
      }
    }
    if (!sawToday &&
        todayIso.compareTo(startIso) >= 0 &&
        todayIso.compareTo(endIso) <= 0) {
      total += todayLiveMs;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final m = _member;
    final activeElapsed = m.studying && m.activeStudyStartedAt != null
        ? DateTime.now().difference(m.activeStudyStartedAt!)
        : Duration.zero;
    final safeActiveMs =
        activeElapsed.isNegative ? 0 : activeElapsed.inMilliseconds;
    final canNudge = st.joinedGroups.any((g) => g.id == widget.group.id) &&
        m.userId > 0 &&
        m.userId != st.currentUserId;

    final ref = _referenceDate(st);
    final todayIso = _isoDate(ref);
    final weekStart = ref.subtract(Duration(days: ref.weekday - 1));
    final monthStart = DateTime(ref.year, ref.month, 1);

    final todayLiveMs = m.currentStudyMs;
    final weeklyMs = _report == null
        ? null
        : _sumForRange(weekStart, ref, todayIso, todayLiveMs);
    final monthlyMs = _report == null
        ? null
        : _sumForRange(monthStart, ref, todayIso, todayLiveMs);
    final maxSessionMs = _dialog?.dayLog?.maxStudyMs ??
        _report?.days
            .where((d) => d.date == todayIso)
            .map((d) => d.maxSessionMs)
            .firstOrNull;
    final activeHistoryMonth = _historyMonth ?? monthStart;
    final canGoNextMonth = activeHistoryMonth.year < ref.year ||
        (activeHistoryMonth.year == ref.year &&
            activeHistoryMonth.month < ref.month);
    final historyDays =
        (_historyReport ?? _report)?.days ?? const <MemberDayRecord>[];

    return Scaffold(
      backgroundColor: YptColors.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
            m.nickname.isNotEmpty ? m.nickname : text('member_stats_title')),
        actions: [
          if (canNudge)
            IconButton(
              tooltip: text('nudge'),
              icon: _nudging
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.notifications_active_outlined),
              onPressed: _nudging ? null : _nudge,
            ),
          IconButton(
            tooltip: text('refresh'),
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed:
                _refreshing ? null : () => _loadDetails(refreshMembers: true),
          ),
        ],
      ),
      body: YptConstrainedBody(
        maxWidth: 640,
        child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: kBrand.withValues(alpha: 0.2),
                  child: Text(
                    m.nickname.isNotEmpty ? m.nickname.characters.first : '?',
                    style: const TextStyle(
                        color: kBrand,
                        fontSize: 20,
                        fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.nickname,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (m.category.isNotEmpty) m.category,
                          widget.group.title,
                        ].join(' · '),
                        style: TextStyle(color: Colors.grey[400], fontSize: 12),
                      ),
                      if (_dialog != null &&
                          _dialog!.statusMessage.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          _dialog!.statusMessage,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: Colors.grey[300], fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color:
                                  m.studying ? Colors.greenAccent : Colors.grey,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            m.studying
                                ? text('studying_now')
                                : text('not_studying'),
                            style: TextStyle(
                              color: m.studying
                                  ? Colors.greenAccent
                                  : Colors.grey[400],
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_loadError != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${text('could_not_load_member_stats')}: $_loadError',
                    style:
                        const TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: () => _loadDetails(refreshMembers: true),
                  child: Text(text('retry')),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${text('daily_study_time')} · $todayIso',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  fmtMs(todayLiveMs),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _MetaChip(
                      label: text('saved_today'),
                      value: fmtMs(m.studyMs),
                    ),
                    if (maxSessionMs != null && maxSessionMs > 0)
                      _MetaChip(
                        label: text('max_session'),
                        value: fmtMs(maxSessionMs),
                      ),
                    if (m.studying) ...[
                      _MetaChip(
                        label: text('active_session'),
                        value: fmtMs(safeActiveMs),
                      ),
                      _MetaChip(
                        label: text('started_at'),
                        value: _formatStartTime(m.activeStudyStartedAt),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _PeriodCard(
                  title: text('weekly_study_time'),
                  subtitle: '${_isoDate(weekStart)} – $todayIso',
                  value: _loadingDetails && weeklyMs == null
                      ? '…'
                      : weeklyMs != null
                          ? fmtMs(weeklyMs)
                          : '—',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PeriodCard(
                  title: text('monthly_study_time'),
                  subtitle: '${_isoDate(monthStart)} – $todayIso',
                  value: _loadingDetails && monthlyMs == null
                      ? '…'
                      : monthlyMs != null
                          ? fmtMs(monthlyMs)
                          : '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${text('study_history')} · ${activeHistoryMonth.year}-${activeHistoryMonth.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      tooltip: text('previous_month'),
                      visualDensity: VisualDensity.compact,
                      onPressed: _historyLoading
                          ? null
                          : () => _selectHistoryMonth(
                                DateTime(
                                  activeHistoryMonth.year,
                                  activeHistoryMonth.month - 1,
                                  1,
                                ),
                              ),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      tooltip: text('next_month'),
                      visualDensity: VisualDensity.compact,
                      onPressed: _historyLoading || !canGoNextMonth
                          ? null
                          : () => _selectHistoryMonth(
                                DateTime(
                                  activeHistoryMonth.year,
                                  activeHistoryMonth.month + 1,
                                  1,
                                ),
                              ),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_historyLoading || (_loadingDetails && _report == null))
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (historyDays.isEmpty)
                  Text(
                    text('no_history'),
                    style: TextStyle(color: Colors.grey[400], fontSize: 12),
                  )
                else
                  ...historyDays.map(
                    (day) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Text(
                            day.date,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const Spacer(),
                          if (day.maxSessionMs > 0)
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Text(
                                '${text('max_session')}: ${fmtMs(day.maxSessionMs)}',
                                style: TextStyle(
                                  color: Colors.grey[500],
                                  fontSize: 11,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ),
                          Text(
                            fmtMs(day.studyMs),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final String value;

  const _MetaChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[500], fontSize: 11)),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
}

class _PeriodCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String value;

  const _PeriodCard({
    required this.title,
    required this.subtitle,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(color: Colors.grey[500], fontSize: 11),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
}
