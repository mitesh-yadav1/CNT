import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';
import 'timer_view.dart' show fmtMs;

/// Standalone pushed Statistics route matching YPT screenshot 210330.
class StatsScreen extends StatelessWidget {
  final String initialMode;
  const StatsScreen({super.key, this.initialMode = 'compare'});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(text('stats')),
        actions: [
          IconButton(
            tooltip: text('refresh'),
            icon: const Icon(Icons.refresh, size: 21),
            onPressed: () => context.read<AppState>().loadStats(),
          ),
        ],
      ),
      body: YptConstrainedBody(
        maxWidth: 640,
        child: StatsView(initialMode: initialMode, embedded: false),
      ),
    );
  }
}

/// Statistics view styled after YPT Android screenshot 210330 (`Compare`, `Period`,
/// `Day`, `Week`, `Month`, warm `#2E231F` Overview card, live category rankings).
class StatsView extends StatefulWidget {
  final bool embedded;
  final String initialMode;
  const StatsView({
    super.key,
    this.embedded = false,
    this.initialMode = 'compare',
  });

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  Timer? _activeRankTicker;
  late String _mode; // 'compare' | 'period' | 'day' | 'week' | 'month'
  MemberRangeReport? _rangeReport;
  bool _rangeLoading = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _activeRankTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final hasActiveRank =
          context.read<AppState>().ranks.any((rank) => rank.studying);
      if (hasActiveRank) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadStats();
      if (_mode == 'week' || _mode == 'month' || _mode == 'period') {
        _loadRange();
      }
    });
  }

  @override
  void dispose() {
    _activeRankTicker?.cancel();
    super.dispose();
  }

  Future<void> _loadRange() async {
    final st = context.read<AppState>();
    final uid = st.currentUserId;
    if (uid == null || uid <= 0 || _rangeLoading) return;
    setState(() => _rangeLoading = true);
    try {
      final now = DateTime.now();
      final start = _mode == 'week'
          ? now.subtract(Duration(days: now.weekday - 1))
          : DateTime(now.year, now.month, 1);
      final report = await st.fetchMemberRangeDays(
        uid,
        start: DateTime(start.year, start.month, start.day),
        end: DateTime(now.year, now.month, now.day).add(const Duration(days: 1)),
      );
      if (!mounted) return;
      setState(() {
        _rangeReport = report;
        _rangeLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _rangeLoading = false);
    }
  }

  void _selectMode(String mode) {
    setState(() => _mode = mode);
    if (mode == 'week' || mode == 'month' || mode == 'period') {
      _loadRange();
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final user = st.user!;
    final dl = user.dayLog;
    int t(Subject s) => st.subjectStudyMs(s);
    final subjects = [...user.subjects]..sort((a, b) => t(b).compareTo(t(a)));
    final maxMs =
        subjects.isEmpty ? 1 : subjects.map(t).fold(1, (a, b) => a > b ? a : b);
    final bottomPad = widget.embedded ? 112.0 : 28.0;

    return RefreshIndicator(
      onRefresh: () async {
        await context.read<AppState>().loadStats();
        if (_mode == 'week' || _mode == 'month' || _mode == 'period') {
          await _loadRange();
        }
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPad),
        children: [
          // Top horizontal pill tabs matching YPT screenshot 210330
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _modeChip('compare', text('compare'), icon: Icons.auto_awesome),
                const SizedBox(width: 8),
                _modeChip('period', text('period')),
                const SizedBox(width: 8),
                _modeChip('day', text('day')),
                const SizedBox(width: 8),
                _modeChip('week', text('week')),
                const SizedBox(width: 8),
                _modeChip('month', text('month')),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Filter header row (`All` + country/category pills)
          Row(
            children: [
              Text(
                _mode == 'week'
                    ? text('week')
                    : _mode == 'month'
                        ? text('month')
                        : text('all'),
                style: const TextStyle(
                  color: YptColors.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_down,
                  color: YptColors.textPrimary, size: 22),
              const Spacer(),
              Text(
                st.activeStatsDate,
                style: const TextStyle(
                  color: YptColors.textSecondary,
                  fontSize: 12.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: YptColors.orange,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  text('country_wide'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (user.category.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: YptColors.border),
                  ),
                  child: Text(
                    user.category,
                    style: const TextStyle(
                      color: YptColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (st.statsErrorText != null) ...[
            const SizedBox(height: 10),
            Text(
              st.statsErrorText!,
              style:
                  const TextStyle(color: YptColors.overdueAccent, fontSize: 12),
            ),
          ],

          const SizedBox(height: 16),

          // Warm-tinted Overview card matching YPT screenshot 210330
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: YptColors.card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      text('overview'),
                      style: const TextStyle(
                        color: YptColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.info_outline,
                        size: 18, color: YptColors.textSecondary),
                  ],
                ),
                const SizedBox(height: 12),
                _overviewRow(
                  text('study'),
                  fmtYptClock(dl?.studyMs ?? 0),
                ),
                const SizedBox(height: 8),
                _overviewRow(
                  text('max_session'),
                  fmtYptClock(dl?.maxStudyMs ?? 0),
                ),
                const SizedBox(height: 8),
                _overviewRow(
                  text('added'),
                  fmtYptClock(dl?.addedMs ?? 0),
                ),
                if ((dl?.restMs ?? 0) > 0) ...[
                  const SizedBox(height: 8),
                  _overviewRow(text('rest'), fmtYptClock(dl!.restMs)),
                ],
                const SizedBox(height: 8),
                _overviewRow(
                  text('my_rank'),
                  st.myRank != null ? '#${st.myRank}' : '—',
                ),
              ],
            ),
          ),

          if (_mode == 'week' || _mode == 'month' || _mode == 'period') ...[
            const SizedBox(height: 18),
            _buildRangeSection(text),
          ],

          const SizedBox(height: 22),

          // Per-subject breakdown card
          Text(
            text('today_by_subject'),
            style: const TextStyle(
              color: YptColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: YptColors.card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: subjects.isEmpty
                ? Text(
                    text('no_subjects'),
                    style: const TextStyle(
                        color: YptColors.textSecondary, fontSize: 13),
                  )
                : Column(
                    children: [
                      for (final s in subjects)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: s.color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 96,
                                child: Text(
                                  s.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: YptColors.textPrimary,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: maxMs == 0 ? 0 : t(s) / maxMs,
                                    minHeight: 10,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.06),
                                    valueColor: AlwaysStoppedAnimation(s.color),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 64,
                                child: Text(
                                  fmtYptClock(t(s)),
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    color: YptColors.textSecondary,
                                    fontSize: 13,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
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

          const SizedBox(height: 22),

          // Today + Category / Countrywide ranking
          Text(
            text('today_label'),
            style: const TextStyle(
              color: YptColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${text('category_ranking')}${user.category.isNotEmpty ? ' · ${user.category}' : ''}',
            style: const TextStyle(
              color: YptColors.orange,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),

          if (st.statsLoading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: CircularProgressIndicator(color: YptColors.orange),
              ),
            )
          else ...[
            // My Live Rank card matching YPT screenshot 210330
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: YptColors.card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Text(
                    text('my_live_rank'),
                    style: const TextStyle(
                      color: YptColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: YptColors.cardAlt,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      text('now_badge'),
                      style: const TextStyle(
                        color: YptColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    st.myRank != null ? '#${st.myRank}' : '—',
                    style: const TextStyle(
                      color: YptColors.orange,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (st.ranks.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8, left: 2),
                child: Text(
                  text('country_ranking'),
                  style: const TextStyle(
                    color: YptColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: YptColors.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < st.ranks.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: i < 3
                                    ? YptColors.orangeTint
                                    : YptColors.cardAlt,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  color: i < 3
                                      ? YptColors.orange
                                      : YptColors.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    st.ranks[i].nickname,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: YptColors.textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (st.ranks[i].category.isNotEmpty)
                                    Text(
                                      st.ranks[i].category,
                                      style: const TextStyle(
                                        color: YptColors.textMuted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (st.ranks[i].studying)
                              Container(
                                width: 7,
                                height: 7,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: const BoxDecoration(
                                  color: YptColors.studyingGreen,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            Text(
                              fmtMs(st.ranks[i].currentStudyMs),
                              style: const TextStyle(
                                color: YptColors.textSecondary,
                                fontSize: 13.5,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i + 1 < st.ranks.length)
                        const Divider(
                          height: 1,
                          indent: 54,
                          endIndent: 14,
                          color: YptColors.divider,
                        ),
                    ],
                  ],
                ),
              ),
            ],
            if (st.rankHasMore)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: st.rankLoadingMore
                      ? const CircularProgressIndicator(color: YptColors.orange)
                      : YptPillButton(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 10),
                          onTap: () => context.read<AppState>().loadMoreRanks(),
                          child: Text(
                            text('load_more'),
                            style: const TextStyle(
                              color: YptColors.textPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildRangeSection(String Function(String) text) {
    if (_rangeLoading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: CircularProgressIndicator(color: YptColors.orange),
        ),
      );
    }
    final days = _rangeReport?.days ?? const <MemberDayRecord>[];
    if (days.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: YptColors.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          text('no_history'),
          style: const TextStyle(color: YptColors.textSecondary, fontSize: 13),
        ),
      );
    }
    final totalMs = days.fold<int>(0, (acc, d) => acc + d.studyMs);
    final maxDay = days.fold<int>(1, (acc, d) => d.studyMs > acc ? d.studyMs : acc);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: YptColors.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                _mode == 'week' ? text('this_week') : text('this_month'),
                style: const TextStyle(
                  color: YptColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                fmtYptHuman(totalMs),
                style: const TextStyle(
                  color: YptColors.orange,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final d in days.take(10))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(
                      d.date,
                      style: const TextStyle(
                        color: YptColors.textSecondary,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: d.studyMs / maxDay,
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.06),
                        valueColor:
                            const AlwaysStoppedAnimation(YptColors.orange),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 58,
                    child: Text(
                      fmtYptHm(d.studyMs),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: YptColors.textPrimary,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _modeChip(String mode, String label, {IconData? icon}) {
    final active = _mode == mode;
    return Material(
      color: active ? YptColors.orange : Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => _selectMode(mode),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: active
                ? null
                : Border.all(color: YptColors.border, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : YptColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 5),
                Icon(icon, size: 15, color: Colors.white),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _overviewRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: YptColors.warmCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: YptColors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              color: YptColors.orange,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
