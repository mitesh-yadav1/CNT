import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../theme.dart';
import 'calendar_view.dart';
import 'groups_view.dart';
import 'info_settings_dialog.dart';
import 'notifications_sheet.dart';
import 'study_group_browse_screen.dart';
import 'timer_view.dart';
import 'todo_view.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final st = context.read<AppState>();
      st.ensureLocalExtrasLoaded();
      st.desktopShell.onNotificationClicked = () {
        if (!mounted) return;
        if (st.totalUnreadGroupMessages > 0 && st.unreadNotificationCount == 0) {
          setState(() => _tab = 3);
          if (!st.groupsLoading && st.groups.isEmpty) {
            st.loadGroups();
          }
        } else {
          showNotificationsAndBackgroundDialog(context);
        }
      };
    });
  }

  void _selectTab(int index) {
    final st = context.read<AppState>();
    setState(() => _tab = index);
    if (index == 3 && !st.groupsLoading && st.groups.isEmpty) {
      st.loadGroups();
    }
  }

  void _onRightAction() {
    final st = context.read<AppState>();
    switch (_tab) {
      case 0:
        showInfoAndSettingsDialog(context);
      case 1:
        showNotificationsAndBackgroundDialog(context);
      case 2:
        st.reloadProfile();
      case 3:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const StudyGroupBrowseScreen()),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final user = st.user;
    if (user == null) return const SizedBox.shrink();

    final rightTooltip = switch (_tab) {
      0 => text('info_and_settings'),
      1 => text('notifications'),
      2 => text('refresh'),
      _ => text('open_browse_groups'),
    };
    final rightIcon = switch (_tab) {
      0 => Icons.tune_rounded,
      1 => Icons.inbox_outlined,
      2 => Icons.filter_alt_outlined,
      _ => Icons.person_add_alt_1_outlined,
    };

    return Scaffold(
      backgroundColor: YptColors.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: _tab,
              children: const [
                TimerView(),
                TodoView(),
                CalendarView(),
                GroupsView(),
              ],
            ),
          ),
          // Floating YPT Android bottom navigation capsule + right action circle
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Container(
                          height: 62,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: YptColors.navBg.withValues(alpha: 0.96),
                            borderRadius: BorderRadius.circular(34),
                            border: Border.all(
                              color: YptColors.border.withValues(alpha: 0.85),
                              width: 0.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.48),
                                blurRadius: 20,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              _NavCapsuleItem(
                                selected: _tab == 0,
                                label: text('home'),
                                icon: Icon(
                                  _tab == 0
                                      ? Icons.home_rounded
                                      : Icons.home_outlined,
                                  size: 22,
                                  color: YptColors.textPrimary,
                                ),
                                onTap: () => _selectTab(0),
                              ),
                              _NavCapsuleItem(
                                selected: _tab == 1,
                                label: text('todo'),
                                icon: Icon(
                                  _tab == 1
                                      ? Icons.check_box_rounded
                                      : Icons.check_box_outlined,
                                  size: 22,
                                  color: YptColors.textPrimary,
                                ),
                                onTap: () => _selectTab(1),
                              ),
                              _NavCapsuleItem(
                                selected: _tab == 2,
                                label: text('calendar'),
                                icon: YptCalendarNavIcon(
                                  selected: _tab == 2,
                                  size: 21,
                                ),
                                onTap: () => _selectTab(2),
                              ),
                              _NavCapsuleItem(
                                selected: _tab == 3,
                                label: text('groups'),
                                showDot: st.totalUnreadGroupMessages > 0,
                                icon: Icon(
                                  _tab == 3
                                      ? Icons.groups_rounded
                                      : Icons.groups_outlined,
                                  size: 23,
                                  color: YptColors.textPrimary,
                                ),
                                onTap: () => _selectTab(3),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Tooltip(
                        message: rightTooltip,
                        child: Material(
                          color: YptColors.navBg.withValues(alpha: 0.96),
                          shape: CircleBorder(
                            side: BorderSide(
                              color: YptColors.border.withValues(alpha: 0.85),
                              width: 0.8,
                            ),
                          ),
                          elevation: 8,
                          shadowColor: Colors.black.withValues(alpha: 0.5),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _onRightAction,
                            child: SizedBox(
                              width: 60,
                              height: 60,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Icon(
                                    rightIcon,
                                    size: 23,
                                    color: YptColors.textPrimary,
                                  ),
                                  if (_tab == 1 &&
                                      st.unreadNotificationCount > 0)
                                    Positioned(
                                      top: 10,
                                      right: 10,
                                      child: Container(
                                        width: 16,
                                        height: 16,
                                        alignment: Alignment.center,
                                        decoration: const BoxDecoration(
                                          color: YptColors.unreadRed,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          st.unreadNotificationCount > 9
                                              ? 'N'
                                              : '${st.unreadNotificationCount}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavCapsuleItem extends StatelessWidget {
  final bool selected;
  final String label;
  final Widget icon;
  final bool showDot;
  final VoidCallback onTap;

  const _NavCapsuleItem({
    required this.selected,
    required this.label,
    required this.icon,
    required this.onTap,
    this.showDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? YptColors.navActive : Colors.transparent,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    icon,
                    if (showDot)
                      Positioned(
                        right: -4,
                        top: -2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: YptColors.unreadRed,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? YptColors.textPrimary
                        : YptColors.textSecondary,
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    height: 1.05,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
