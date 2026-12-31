import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';
import 'countdowns_sheet.dart';
import 'info_settings_dialog.dart';
import 'notifications_sheet.dart';
import 'planner_view.dart';
import 'stats_view.dart';
import 'study_logs_screen.dart';

String fmt(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

String fmtMs(int ms) => fmt(Duration(milliseconds: ms));

class TimerView extends StatefulWidget {
  const TimerView({super.key});

  @override
  State<TimerView> createState() => _TimerViewState();
}

class _TimerViewState extends State<TimerView> {
  int _subTab = 0; // 0=Timer, 1=Books, 2=Statistics, 3=Planner

  void _showTodayInfo(BuildContext context, AppState st, String Function(String) text) {
    final dl = st.user?.dayLog;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YptColors.card,
        title: Text(text('today'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text('total_today_hint'),
              style: const TextStyle(
                  color: YptColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 14),
            _InfoLine(text('study'), fmtYptClock(st.todayStudyMs)),
            _InfoLine(text('max_session'), fmtYptClock(dl?.maxStudyMs ?? 0)),
            _InfoLine(text('added'), fmtYptClock(dl?.addedMs ?? 0)),
            _InfoLine(text('rest'), fmtYptClock(dl?.restMs ?? 0)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(text('done')),
          ),
        ],
      ),
    );
  }

  void _showEditSubjectDialog(BuildContext context, AppState st, String Function(String) text) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YptColors.card,
        title: Text(text('edit_subject'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: Text(
          text('subjects_manage_note'),
          style: const TextStyle(color: YptColors.textSecondary, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              st.reloadProfile();
            },
            child: Text(text('refresh')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: YptColors.orange),
            onPressed: () => Navigator.pop(ctx),
            child: Text(text('done'),
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _openTopMenu(
      BuildContext context, AppState st, String Function(String) text) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    final box = context.findRenderObject() as RenderBox;
    final offset = box.localToGlobal(Offset.zero, ancestor: overlay);
    final selected = await showMenu<String>(
      context: context,
      color: YptColors.menuSurface,
      elevation: 16,
      constraints: const BoxConstraints(minWidth: 230, maxWidth: 260),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF3A3A3A), width: 0.8),
      ),
      position: RelativeRect.fromLTRB(
        overlay.size.width - 252,
        offset.dy + 44,
        14,
        overlay.size.height - (offset.dy + 400),
      ),
      items: [
        PopupMenuItem<String>(
          value: 'timer',
          height: 58,
          child: Row(
            children: [
              const Icon(Icons.timer_outlined,
                  size: 20, color: YptColors.textPrimary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(text('timer'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 1),
                    Text(
                      text('timer_menu_sub'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: YptColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right,
                  size: 18, color: YptColors.textSecondary),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        _menuRow('stats', Icons.bar_chart_rounded, text('stats')),
        _menuRow('rankings', Icons.star_outline_rounded, text('rankings')),
        _menuRow(
          'study_logs',
          Icons.edit_calendar_outlined,
          text('study_logs'),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: YptColors.eventRed,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text(
              'Log',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        _menuRow('countdowns', Icons.event_outlined, text('countdowns')),
        const PopupMenuDivider(height: 8),
        _menuRow(
          'notifications',
          Icons.campaign_outlined,
          text('notices_help'),
        ),
        _menuRow('settings', Icons.settings_outlined, text('settings')),
        const PopupMenuDivider(height: 8),
        PopupMenuItem<String>(
          value: 'logout',
          height: 46,
          child: Row(
            children: [
              const Icon(Icons.logout_rounded,
                  size: 20, color: YptColors.orange),
              const SizedBox(width: 14),
              Text(
                text('logout'),
                style: const TextStyle(
                  color: YptColors.orange,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!context.mounted || selected == null) return;
    switch (selected) {
      case 'timer':
        setState(() => _subTab = 0);
      case 'stats':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const StatsScreen(initialMode: 'compare'),
          ),
        );
      case 'rankings':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const StatsScreen(initialMode: 'day'),
          ),
        );
      case 'study_logs':
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const StudyLogsScreen()),
        );
      case 'countdowns':
        showCountdownsSheet(context);
      case 'notifications':
        showNotificationsAndBackgroundDialog(context);
      case 'settings':
        showInfoAndSettingsDialog(context);
      case 'logout':
        st.logout();
    }
  }

  PopupMenuItem<String> _menuRow(
    String value,
    IconData icon,
    String label, {
    Widget? trailing,
  }) =>
      PopupMenuItem<String>(
        value: value,
        height: 44,
        child: Row(
          children: [
            Icon(icon, size: 20, color: YptColors.textPrimary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w400),
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final user = st.user!;
    final baseMs = st.todayStudyMs;
    final liveMs = baseMs + (st.studying ? st.elapsed.inMilliseconds : 0);
    final active = st.activeSubject;
    final dl = user.dayLog;
    final countdown = st.mainCountdown;
    final dLabel = countdown?.dLabel() ?? 'D-Day';

    // Secondary muted duration beneath hero clock (rest time / added / active session)
    String secondaryLabel;
    if (st.studying) {
      secondaryLabel = fmtYptHuman(st.elapsed.inMilliseconds);
    } else if ((dl?.restMs ?? 0) > 0) {
      secondaryLabel = fmtYptHuman(dl!.restMs);
    } else if ((dl?.addedMs ?? 0) > 0) {
      secondaryLabel = '+ ${fmtYptHuman(dl!.addedMs)}';
    } else if ((dl?.maxStudyMs ?? 0) > 0) {
      secondaryLabel = fmtYptHuman(dl!.maxStudyMs);
    } else {
      secondaryLabel = text('tap_subject');
    }

    return SafeArea(
      bottom: false,
      child: YptConstrainedBody(
        maxWidth: 560,
        child: Column(
          children: [
            // Top bar matching YPT Android screenshot 210231: `D-20` | `Thu, 12/31` | bell + 4-square menu
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 4),
              child: Row(
                children: [
                  YptPillButton(
                    backgroundColor: const Color(0xFF1F1F1F),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 6),
                    onTap: () => showCountdownsSheet(context),
                    child: Text(
                      dLabel,
                      style: const TextStyle(
                        color: YptColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      fmtYptShortDate(DateTime.now()),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: YptColors.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  // Subtle bell button preserves tooltip 'notifications' & quick access
                  IconButton(
                    tooltip: text('notifications'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        showNotificationsAndBackgroundDialog(context),
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        const Icon(
                          Icons.notifications_none_rounded,
                          size: 21,
                          color: YptColors.textSecondary,
                        ),
                        if (st.unreadNotificationCount > 0)
                          Positioned(
                            right: -1,
                            top: -1,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: YptColors.unreadRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Builder(
                    builder: (btnCtx) => IconButton(
                      tooltip: text('more_features'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _openTopMenu(btnCtx, st, text),
                      icon: const Icon(
                        Icons.grid_view_rounded,
                        size: 22,
                        color: YptColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Hero total timer clock (pure YPT Android layout — big clean tabular text)
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 26),
                Text(
                  fmtYptClock(liveMs),
                  style: TextStyle(
                    color: st.studying
                        ? YptColors.textPrimary
                        : const Color(0xFFEDEDED),
                    fontSize: 48,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.6,
                    height: 1.05,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _showTodayInfo(context, st, text),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.help_outline_rounded,
                      size: 17,
                      color: YptColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (st.studying && active != null) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: active.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${active.title} · ',
                    style: TextStyle(
                      color: active.color,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                Text(
                  secondaryLabel,
                  style: const TextStyle(
                    color: YptColors.textSecondary,
                    fontSize: 12.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),

            // Active stop / pending recovery controls (preserves all retry & timing diagnostics)
            if (st.studying) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: active?.color ?? YptColors.orange,
                      foregroundColor: yptPlayIconColor(
                        active?.color ?? YptColors.orange,
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    onPressed: st.timerLoading
                        ? null
                        : () => context.read<AppState>().stopTimer(),
                    icon: st.timerLoading
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF111111),
                            ),
                          )
                        : const Icon(Icons.stop_rounded, size: 18),
                    label: Text(
                      text(st.timerLoading
                          ? 'saving'
                          : st.stopPending
                              ? 'stop_retry'
                              : 'stop'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  if (st.stopPending && !st.timerLoading)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: YptColors.textPrimary,
                        side: const BorderSide(color: YptColors.border),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      onPressed: () async {
                        final app = context.read<AppState>();
                        await app.checkServerAndClearPendingStop();
                        if (!context.mounted) return;
                        if (!app.stopPending && app.timerErrorText == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(text('pending_session_cleared')),
                            ),
                          );
                        }
                      },
                      child: Text(
                        text('check_and_clear_pending'),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                ],
              ),
            ],
            if (st.timerLoading && st.stopPending) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  text('saving_server_wait'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: YptColors.textSecondary, fontSize: 11.5),
                ),
              ),
            ],
            if (st.timerErrorText != null) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  _formatTimerError(st, text),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: YptColors.overdueAccent, fontSize: 12),
                ),
              ),
            ],
            if (!st.timerLoading &&
                (st.lastStopLocalMs != null || st.lastStopServerMs != null)) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  _formatStopTimings(st, text),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: YptColors.textMuted, fontSize: 11),
                ),
              ),
            ],

            const SizedBox(height: 22),

            // Underline sub-tab bar matching YPT screenshot 210231: Timer | Books | Statistics | Planner
            Container(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: YptColors.divider)),
              ),
              child: Row(
                children: [
                  _SubTab(
                    label: text('timer'),
                    selected: _subTab == 0,
                    onTap: () => setState(() => _subTab = 0),
                  ),
                  _SubTab(
                    label: text('books'),
                    selected: _subTab == 1,
                    onTap: () => setState(() => _subTab = 1),
                  ),
                  _SubTab(
                    label: text('stats'),
                    selected: _subTab == 2,
                    onTap: () => setState(() => _subTab = 2),
                  ),
                  _SubTab(
                    label: text('planner'),
                    selected: _subTab == 3,
                    onTap: () => setState(() => _subTab = 3),
                  ),
                ],
              ),
            ),

            // Active sub-tab body
            Expanded(
              child: switch (_subTab) {
                0 => _buildTimerSubjectsList(context, st, user, text),
                1 => _buildBooksPlaceholder(text),
                2 => const StatsView(embedded: true),
                _ => const Padding(
                    padding: EdgeInsets.only(bottom: 90),
                    child: PlannerView(),
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimerSubjectsList(
    BuildContext context,
    AppState st,
    UserData user,
    String Function(String) text,
  ) {
    if (user.subjects.isEmpty) {
      return Center(
        child: st.profileLoading
            ? const CircularProgressIndicator(color: YptColors.orange)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text('no_subjects'),
                    style: const TextStyle(
                      color: YptColors.textSecondary,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  YptPillButton(
                    onTap: () => context.read<AppState>().reloadProfile(),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.refresh,
                            size: 16, color: YptColors.orange),
                        const SizedBox(width: 6),
                        Text(
                          text('refresh'),
                          style: const TextStyle(
                            color: YptColors.orange,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 114),
      children: [
        for (final subject in user.subjects)
          _YptSubjectRow(
            subject: subject,
            onViewLogs: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const StudyLogsScreen()),
            ),
          ),
        const SizedBox(height: 22),
        Align(
          alignment: Alignment.centerLeft,
          child: YptPillButton(
            backgroundColor: YptColors.pill,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            onTap: () => _showEditSubjectDialog(context, st, text),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.edit_rounded,
                    size: 14, color: YptColors.textSecondary),
                const SizedBox(width: 6),
                Text(
                  text('edit_subject'),
                  style: const TextStyle(
                    color: YptColors.textSecondary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBooksPlaceholder(String Function(String) text) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 110),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: YptColors.card,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              const Icon(Icons.menu_book_outlined,
                  size: 32, color: YptColors.orange),
              const SizedBox(height: 12),
              Text(
                text('books'),
                style: const TextStyle(
                  color: YptColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                text('books_unavailable'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: YptColors.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SubTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SubTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected
                      ? YptColors.textPrimary
                      : YptColors.textSecondary,
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 2.2,
                decoration: BoxDecoration(
                  color:
                      selected ? YptColors.textPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Flat borderless subject row matching YPT Android screenshot 210231.
/// Colored circle with dark play triangle, title, tabular `H:MM:SS`, 3-dots menu.
class _YptSubjectRow extends StatelessWidget {
  final Subject subject;
  final VoidCallback onViewLogs;

  const _YptSubjectRow({
    required this.subject,
    required this.onViewLogs,
  });

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final s = subject;
    final active = st.activeSubject?.id == s.id;
    final disabled = st.timerLoading || (st.stopPending && !active);
    final today = st.subjectStudyMs(s);
    final liveMs = today + (active ? st.elapsed.inMilliseconds : 0);

    void toggle() {
      final app = context.read<AppState>();
      if (active) {
        app.stopTimer();
      } else {
        app.startTimer(s);
      }
    }

    return Opacity(
      opacity: disabled && !active ? 0.5 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: disabled ? null : toggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: s.color,
                  shape: BoxShape.circle,
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: s.color.withValues(alpha: 0.45),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  active ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: yptPlayIconColor(s.color),
                  size: 23,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? Colors.white : const Color(0xFFEEEEEE),
                    fontSize: 16,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                fmtYptClock(liveMs),
                style: TextStyle(
                  color: active ? s.color : const Color(0xFFEBEBEB),
                  fontSize: 15.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: s.title,
                padding: EdgeInsets.zero,
                iconSize: 19,
                iconColor: YptColors.textSecondary,
                onSelected: (v) {
                  if (v == 'toggle' && !disabled) toggle();
                  if (v == 'logs') onViewLogs();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(active ? text('stop') : text('timer')),
                  ),
                  PopupMenuItem(
                    value: 'logs',
                    child: Text(text('study_logs')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final String label;
  final String value;
  const _InfoLine(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Text(label,
                style: const TextStyle(
                    color: YptColors.textSecondary, fontSize: 13.5)),
            const Spacer(),
            Text(value,
                style: const TextStyle(
                  color: YptColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                )),
          ],
        ),
      );
}

String _formatTimerError(AppState st, String Function(String) text) {
  final raw = st.timerErrorText ?? '';
  if (st.stopPending) {
    final detail = st.stopTimedOut
        ? text('stop_error_timeout')
        : (raw.isEmpty || raw == 'Saving could not be confirmed.')
            ? ''
            : raw;
    return detail.isEmpty
        ? text('save_unconfirmed')
        : '${text('save_unconfirmed')} ($detail)';
  }
  if (raw.startsWith('Saved,')) return text('saved_refresh_failed');
  return raw;
}

String _formatStopTimings(AppState st, String Function(String) text) {
  final parts = <String>[
    if (st.lastStopLocalMs != null)
      '${text('stop_timing_local')}: ${st.lastStopLocalMs} ms',
    if (st.lastStopServerMs != null)
      '${text('stop_timing_server')}: ${st.lastStopServerMs} ms',
  ];
  return parts.join(' · ');
}
