import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';
import 'create_group_screen.dart';
import 'group_password_dialog.dart';
import 'group_room_screen.dart';

/// Matches YPT Android's Study group browse/search screen (`Screenshot_20261231-210249.YPT.png`).
class StudyGroupBrowseScreen extends StatefulWidget {
  const StudyGroupBrowseScreen({super.key});

  @override
  State<StudyGroupBrowseScreen> createState() => _StudyGroupBrowseScreenState();
}

class _StudyGroupBrowseScreenState extends State<StudyGroupBrowseScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _showSearch = false;
  String _query = '';
  String _sortTab = 'new'; // 'new' | 'study_time' | 'cam'
  bool _filterCategory = false;
  bool _filterAvailable = false;
  bool _filterPublic = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final st = context.read<AppState>();
      if (st.groups.isEmpty && !st.groupsLoading) st.loadGroups();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    setState(() => _query = val);
    _debounce?.cancel();
    final trimmed = val.trim();
    if (trimmed.isEmpty) {
      context.read<AppState>().clearGroupSearch();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) context.read<AppState>().searchGroups(trimmed);
    });
  }

  void _selectSortTab(String tab) {
    setState(() => _sortTab = tab);
    final st = context.read<AppState>();
    if (tab == 'study_time' && st.activeGroupList.isEmpty) {
      st.loadActiveGroups(page: 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final userCat = st.user?.category ?? '';
    final isSearching = _query.trim().isNotEmpty;
    final joinedIds = st.joinedGroups.map((g) => g.id).toSet();

    List<Group> source;
    if (isSearching) {
      source = st.searchResults;
    } else if (_sortTab == 'study_time') {
      source = st.activeGroupList;
    } else if (_sortTab == 'cam') {
      source = st.groups.where((g) => g.isCam).toList();
    } else {
      source = st.groups;
    }

    final filtered = source.where((g) {
      if (_filterCategory &&
          userCat.isNotEmpty &&
          g.category.toLowerCase() != userCat.toLowerCase()) {
        return false;
      }
      if (_filterAvailable &&
          g.joinedCount != null &&
          g.joinedCount! >= g.memberCount) {
        return false;
      }
      if (_filterPublic && g.hasPassword) return false;
      return true;
    }).toList();

    final loading = isSearching
        ? (st.searchLoading && st.searchResults.isEmpty)
        : _sortTab == 'study_time'
            ? (st.activeGroupsLoading && st.activeGroupList.isEmpty)
            : (st.groupsLoading && st.groups.isEmpty);

    return Scaffold(
      backgroundColor: YptColors.bgSub,
      appBar: AppBar(
        backgroundColor: YptColors.bgSub,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: _showSearch
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: _onSearchChanged,
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) st.searchGroups(v.trim());
                },
                decoration: InputDecoration(
                  hintText: text('search_groups'),
                  fillColor: YptColors.card,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                ),
              )
            : Text(text('study_group')),
        actions: [
          IconButton(
            tooltip: _showSearch ? text('clear_search') : text('search_groups'),
            icon: Icon(_showSearch ? Icons.close : Icons.search, size: 24),
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _searchCtrl.clear();
                  _query = '';
                  st.clearGroupSearch();
                }
              });
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: YptColors.orange,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
        ),
        child: const Icon(Icons.add, size: 28),
      ),
      body: YptConstrainedBody(
        maxWidth: 640,
        child: Column(
          children: [
            // Horizontal sort chips (`New`, `Attendance`, `Study time`, `Cam Study`)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _sortChip('new', text('new_tab')),
                  const SizedBox(width: 8),
                  _sortChip('study_time', text('study_time')),
                  const SizedBox(width: 8),
                  _sortChip('cam', text('cam_study')),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Checkmark sub-filters (`✓ JEE Dropper`, `✓ Available`, `✓ Public`)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (userCat.isNotEmpty) ...[
                      _checkFilter(
                        userCat,
                        _filterCategory,
                        () => setState(() => _filterCategory = !_filterCategory),
                      ),
                      const SizedBox(width: 16),
                    ],
                    _checkFilter(
                      text('available'),
                      _filterAvailable,
                      () =>
                          setState(() => _filterAvailable = !_filterAvailable),
                    ),
                    const SizedBox(width: 16),
                    _checkFilter(
                      text('public_group'),
                      _filterPublic,
                      () => setState(() => _filterPublic = !_filterPublic),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await st.loadGroups();
                  if (_sortTab == 'study_time') await st.loadActiveGroups();
                  if (isSearching) await st.searchGroups(_query.trim());
                },
                child: loading
                    ? const Center(
                        child:
                            CircularProgressIndicator(color: YptColors.orange),
                      )
                    : filtered.isEmpty
                        ? ListView(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(36),
                                child: Text(
                                  isSearching
                                      ? text('no_matching_groups')
                                      : text('no_groups'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: YptColors.textSecondary),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                            children: [
                              for (final g in filtered)
                                YptStudyGroupCard(
                                  group: g,
                                  joined: joinedIds.contains(g.id) || g.isMember,
                                ),
                              if (isSearching && st.searchHasMore)
                                Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    child: st.searchLoadingMore
                                        ? const CircularProgressIndicator(
                                            color: YptColors.orange)
                                        : YptPillButton(
                                            onTap: () =>
                                                st.loadMoreSearchGroups(),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 20, vertical: 10),
                                            child: Text(text('load_more')),
                                          ),
                                  ),
                                )
                              else if (!isSearching &&
                                  _sortTab == 'new' &&
                                  st.groupsHasMore)
                                Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    child: st.groupsLoadingMore
                                        ? const CircularProgressIndicator(
                                            color: YptColors.orange)
                                        : YptPillButton(
                                            onTap: () => st.loadMoreGroups(),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 20, vertical: 10),
                                            child: Text(text('load_more')),
                                          ),
                                  ),
                                ),
                            ],
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sortChip(String key, String label) {
    final active = _sortTab == key;
    return Material(
      color: active ? YptColors.orange : YptColors.cardAlt,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _selectSortTab(key),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : YptColors.textSecondary,
                fontSize: 14,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _checkFilter(String label, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check,
              size: 16,
              color: active ? YptColors.orange : YptColors.textMuted,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: active ? YptColors.textPrimary : YptColors.textSecondary,
                fontSize: 13.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Exact `#1C1C1E` Study group card matching YPT Android screenshot 210249.
class YptStudyGroupCard extends StatefulWidget {
  final Group group;
  final bool joined;
  final int unreadCount;

  const YptStudyGroupCard({
    super.key,
    required this.group,
    required this.joined,
    this.unreadCount = 0,
  });

  @override
  State<YptStudyGroupCard> createState() => _YptStudyGroupCardState();
}

class _YptStudyGroupCardState extends State<YptStudyGroupCard> {
  bool _joining = false;

  Future<void> _join() async {
    final app = context.read<AppState>();
    if (_joining) return;
    try {
      await joinGroupWithFlow(context, widget.group, onBusy: (busy) {
        if (mounted) setState(() => _joining = busy);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${AppText.text(app.languageCode, 'could_not_join_group')}: ${AppText.formatError(app.languageCode, error)}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final st = context.watch<AppState>();
    final language = st.languageCode;
    String text(String key) => AppText.text(language, key);
    final pending = !widget.joined && st.isGroupPendingApproval(g.id);
    final countText = g.joinedCount != null
        ? '${g.joinedCount}/${g.memberCount}'
        : '${g.memberCount}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: YptColors.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  GroupRoomScreen(group: g, joined: widget.joined),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: orange category (+ optional cam/lock) + right Promoted / Join
                Row(
                  children: [
                    Text(
                      g.category.isNotEmpty ? g.category : text('study_group'),
                      style: const TextStyle(
                        color: YptColors.orange,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (g.isCam) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.videocam_outlined,
                          size: 16, color: YptColors.orange),
                    ],
                    if (g.hasPassword) ...[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: text('password_protected_group'),
                        child: Icon(Icons.lock_outline,
                            size: 14, color: Colors.amber[300]),
                      ),
                    ],
                    const Spacer(),
                    if (widget.joined)
                      const Icon(Icons.check_circle,
                          size: 16, color: YptColors.orange)
                    else if (pending)
                      Text(
                        text('pending_approval_badge'),
                        style:
                            TextStyle(color: Colors.amber[300], fontSize: 12),
                      )
                    else if (g.promoted)
                      Text(
                        text('promoted'),
                        style: const TextStyle(
                          color: YptColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                // Title + compact Join TextButton (preserves easy 1-click join & widget test compatibility)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        g.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: YptColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!widget.joined && !pending)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: YptColors.orange,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 2),
                        ),
                        onPressed: _joining ? null : _join,
                        child: _joining
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: YptColors.orange,
                                ),
                              )
                            : Text(
                                text('join'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // Meta row: Goal | Members | Group leader
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if (g.goalHours != null && g.goalHours! > 0)
                      _metaPair(text('goal'), '${g.goalHours}h'),
                    _metaPair(text('members'), '$countText ${text('people')}'),
                    if (g.owner.isNotEmpty)
                      _metaPair(text('group_leader'), g.owner),
                  ],
                ),
                if (g.attendancePct != null ||
                    (g.studyTimeMs != null && g.studyTimeMs! > 0)) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      if (g.attendancePct != null)
                        _metaPair(text('attendance'), '${g.attendancePct}%'),
                      if (g.studyTimeMs != null && g.studyTimeMs! > 0)
                        _metaPair(
                            text('study_time'), fmtYptHuman(g.studyTimeMs!)),
                    ],
                  ),
                ],
                if (g.slogan.trim().isNotEmpty) ...[
                  const SizedBox(height: 11),
                  const Divider(height: 1, color: Color(0xFF282828)),
                  const SizedBox(height: 10),
                  Text(
                    g.slogan.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: YptColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _metaPair(String label, String value) => RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label ',
              style: const TextStyle(
                color: YptColors.textSecondary,
                fontSize: 13,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                color: YptColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
}
