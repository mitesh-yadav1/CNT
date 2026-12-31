import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';
import 'group_chat_screen.dart';
import 'group_room_screen.dart';
import 'notifications_sheet.dart';
import 'study_group_browse_screen.dart';

/// Matches YPT Android's `My groups` tab (`Screenshot_20261231-210246.YPT.png`):
/// flat borderless rows with right rounded-square chat button & red unread badge,
/// plus a YPT Study group section below (`Screenshot_20261231-210249.YPT.png`).
class GroupsView extends StatefulWidget {
  const GroupsView({super.key});
  @override
  State<GroupsView> createState() => _GroupsViewState();
}

class _GroupsViewState extends State<GroupsView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadGroups();
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final joinedIds = st.joinedGroups.map((g) => g.id).toSet();

    return SafeArea(
      bottom: false,
      child: YptConstrainedBody(
        maxWidth: 620,
        child: RefreshIndicator(
          onRefresh: () => st.loadGroups(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 114),
            children: [
              // Header matching YPT screenshot 210246: `My groups` + notification bell
              Row(
                children: [
                  Text(
                    text('my_groups'),
                    style: const TextStyle(
                      color: YptColors.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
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
                          size: 24,
                          color: YptColors.textPrimary,
                        ),
                        if (st.unreadNotificationCount > 0)
                          Positioned(
                            right: -1,
                            top: -1,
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
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (st.groupSectionErrors.containsKey('my_groups'))
                _SectionError(
                  error: st.groupSectionErrors['my_groups']!,
                  onRetry: () => st.loadGroups(),
                ),

              if (st.joinedGroups.isNotEmpty) ...[
                for (final g in st.joinedGroups)
                  _MyGroupFlatRow(
                    group: g,
                    unreadCount: st.unreadCountForGroup(g.id),
                  ),
                const SizedBox(height: 28),
              ] else if (!st.groupsLoading) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: YptPillButton(
                    backgroundColor: YptColors.card,
                    borderRadius: 16,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const StudyGroupBrowseScreen(),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search,
                            color: YptColors.orange, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            text('open_browse_groups'),
                            style: const TextStyle(
                              color: YptColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const Icon(Icons.chevron_right,
                            color: YptColors.textSecondary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Study group discovery section below using exact 210249 cards
              Row(
                children: [
                  Text(
                    text('study_group'),
                    style: const TextStyle(
                      color: YptColors.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: YptColors.orange,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const StudyGroupBrowseScreen(),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          text('view_all_groups'),
                          style: const TextStyle(fontSize: 13),
                        ),
                        const Icon(Icons.chevron_right, size: 16),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              if (st.groupSectionErrors.containsKey('browse_groups'))
                _SectionError(
                  error: st.groupSectionErrors['browse_groups']!,
                  onRetry: () => st.loadGroups(),
                )
              else if (st.groupsLoading && st.groups.isEmpty)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: YptColors.orange),
                  ),
                )
              else if (st.groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      text('no_groups'),
                      style: const TextStyle(color: YptColors.textMuted),
                    ),
                  ),
                )
              else ...[
                for (final g in st.groups)
                  YptStudyGroupCard(
                    group: g,
                    joined: joinedIds.contains(g.id) || g.isMember,
                    unreadCount: joinedIds.contains(g.id)
                        ? st.unreadCountForGroup(g.id)
                        : 0,
                  ),
                if (st.groupsLoadMoreError != null)
                  _SectionError(
                    error: st.groupsLoadMoreError!,
                    onRetry: () => st.loadMoreGroups(),
                  ),
                if (st.groupsHasMore)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: st.groupsLoadingMore
                          ? const CircularProgressIndicator(
                              color: YptColors.orange)
                          : YptPillButton(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 10),
                              onTap: () => st.loadMoreGroups(),
                              child: Text(
                                text('load_more'),
                                style: const TextStyle(
                                    color: YptColors.textPrimary),
                              ),
                            ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Exact flat joined-group row from YPT Android screenshot 210246.
class _MyGroupFlatRow extends StatelessWidget {
  final Group group;
  final int unreadCount;

  const _MyGroupFlatRow({
    required this.group,
    required this.unreadCount,
  });

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().languageCode;
    String text(String key) => AppText.text(language, key);
    final countText = group.joinedCount != null
        ? '${group.joinedCount}/${group.memberCount}'
        : '${group.memberCount}';
    final metaParts = [
      if (group.category.isNotEmpty) group.category,
      '$countText ${text('people')}',
      if (group.owner.isNotEmpty) group.owner,
    ].join(' · ');

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GroupRoomScreen(group: group, joined: true),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          group.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: YptColors.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (group.hasPassword) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.lock_outline,
                            size: 13, color: Colors.amber[300]),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    metaParts,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: YptColors.textSecondary,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            // Right rounded-square chat button (#232323) with red circular numeric unread badge
            Stack(
              clipBehavior: Clip.none,
              children: [
                Material(
                  color: YptColors.cardAlt,
                  borderRadius: BorderRadius.circular(11),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => GroupChatScreen(group: group),
                      ),
                    ),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.chat_bubble_rounded,
                        size: 20,
                        color: Color(0xFF777777),
                      ),
                    ),
                  ),
                ),
                if (unreadCount > 0)
                  Positioned(
                    right: -5,
                    top: -5,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 20, minHeight: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: YptColors.unreadRed,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        unreadCount > 99 ? '99+' : '$unreadCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionError extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _SectionError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().languageCode;
    final status = RegExp(r'HTTP \d{3}').firstMatch(error)?.group(0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          const Icon(Icons.info_outline,
              size: 18, color: YptColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              [
                AppText.text(language, 'groups_load_failed'),
                if (status != null) status,
              ].join(' · '),
              style: const TextStyle(color: YptColors.textSecondary),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: YptColors.orange),
            onPressed: onRetry,
            child: Text(AppText.text(language, 'retry')),
          ),
        ],
      ),
    );
  }
}
