import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_text.dart';
import 'desktop_shell.dart';
import 'ypt_api.dart';
import 'models.dart';
import 'social_auth.dart';

enum StopPhase {
  idle,
  savingLocal,
  waitingServer,
  refreshingTotals,
  confirmed,
  confirmedRefreshFailed,
  unconfirmed,
}

class AppState extends ChangeNotifier {
  final YptApi api;
  final DesktopShellBridge desktopShell;
  final bool enableBadgePolling;
  AppState({
    YptApi? api,
    DesktopShellBridge? desktopShell,
    this.enableBadgePolling = true,
  })  : api = api ?? YptApi(),
        desktopShell = desktopShell ?? DesktopShellBridge();
  UserData? user;
  bool onboardingInProgress = false;
  int _authEpoch = 0;
  String languageCode = 'en';
  bool loading = false;
  String? errorText;

  // Windows 배경 실행 / 알림 상태
  bool backgroundTrayEnabled = true;
  bool launchAtStartupEnabled = false;
  bool desktopNotificationsEnabled = true;
  List<UserNotification> notifications = [];
  Set<String> seenNotificationIds = {};
  Set<String> clearedNotificationIds = {};
  final Set<String> _alertedNotificationIds = {};
  Map<int, int> _notifiedUnreadByGroup = {};
  int? _loadedAlertStateUserId;
  bool notificationsLoading = false;
  String? notificationsError;

  // 타이머 상태
  Subject? activeSubject;
  int? _startedAtMs;
  Timer? _ticker;
  Duration elapsed = Duration.zero;
  bool timerLoading = false;
  String? timerErrorText;
  StopPhase stopPhase = StopPhase.idle;
  int? lastStopLocalMs;
  int? lastStopServerMs;
  bool stopTimedOut = false;

  // 과목별 오늘 공부시간. /logs/day 응답이 비거나 제목 표기가 살짝 달라도
  // reload/info 의 subject 시간 값을 fallback으로 쓴다.
  Map<int, int> subjectTimesById = {};
  Map<String, int> subjectTimes = {};

  // Local persisted Countdowns & To-Do items (YPT Android UI tabs/modals).
  List<CountdownItem> countdowns = [];
  List<TodoItem> todos = [];
  int? _loadedLocalExtrasUserId;

  // Groups sort filter tab ('new' | 'study_time')
  List<Group> activeGroupList = [];
  bool activeGroupsLoading = false;

  CountdownItem? get mainCountdown {
    if (countdowns.isEmpty) return null;
    for (final item in countdowns) {
      if (item.isMain) return item;
    }
    return countdowns.first;
  }

  Future<void> ensureLocalExtrasLoaded() async {
    final uid = api.currentUserId ?? 0;
    if (_loadedLocalExtrasUserId == uid && uid != 0) return;
    final sp = await SharedPreferences.getInstance();
    final cdRaw = sp.getString('ypt_countdowns_$uid');
    if (cdRaw != null && cdRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cdRaw);
        if (decoded is List) {
          countdowns = decoded
              .whereType<Map>()
              .map((e) => CountdownItem.fromJson(e.cast<String, dynamic>()))
              .where((e) => e.title.trim().isNotEmpty)
              .toList();
        }
      } catch (_) {}
    } else {
      countdowns = [];
    }
    final tdRaw = sp.getString('ypt_todos_$uid');
    if (tdRaw != null && tdRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(tdRaw);
        if (decoded is List) {
          todos = decoded
              .whereType<Map>()
              .map((e) => TodoItem.fromJson(e.cast<String, dynamic>()))
              .where((e) => e.title.trim().isNotEmpty)
              .toList();
        }
      } catch (_) {}
    } else {
      todos = [];
    }
    _loadedLocalExtrasUserId = uid;
    notifyListeners();
  }

  Future<void> _persistCountdowns() async {
    final uid = api.currentUserId ?? 0;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        'ypt_countdowns_$uid',
        jsonEncode(countdowns.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _persistTodos() async {
    final uid = api.currentUserId ?? 0;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        'ypt_todos_$uid',
        jsonEncode(todos.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> addOrUpdateCountdown({
    String? id,
    required String title,
    required DateTime targetDate,
    bool isMain = false,
  }) async {
    await ensureLocalExtrasLoaded();
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final targetId = id ?? 'cd_${DateTime.now().microsecondsSinceEpoch}';
    final makeMain = isMain || countdowns.isEmpty;
    final updated = <CountdownItem>[];
    var replaced = false;
    for (final item in countdowns) {
      if (item.id == targetId) {
        updated.add(CountdownItem(
          id: targetId,
          title: trimmed,
          targetDate: targetDate,
          isMain: makeMain,
        ));
        replaced = true;
      } else {
        updated.add(makeMain ? item.copyWith(isMain: false) : item);
      }
    }
    if (!replaced) {
      updated.add(CountdownItem(
        id: targetId,
        title: trimmed,
        targetDate: targetDate,
        isMain: makeMain,
      ));
    }
    countdowns = updated;
    notifyListeners();
    await _persistCountdowns();
  }

  Future<void> setMainCountdown(String id) async {
    countdowns = [
      for (final c in countdowns) c.copyWith(isMain: c.id == id),
    ];
    notifyListeners();
    await _persistCountdowns();
  }

  Future<void> deleteCountdown(String id) async {
    countdowns = countdowns.where((c) => c.id != id).toList();
    if (countdowns.isNotEmpty && !countdowns.any((c) => c.isMain)) {
      countdowns[0] = countdowns[0].copyWith(isMain: true);
    }
    notifyListeners();
    await _persistCountdowns();
  }

  Future<void> addTodo({
    required String title,
    String category = '',
    DateTime? dueDate,
  }) async {
    await ensureLocalExtrasLoaded();
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    todos = [
      TodoItem(
        id: 'td_${DateTime.now().microsecondsSinceEpoch}',
        title: trimmed,
        category: category.trim(),
        dueDate: dueDate,
        done: false,
      ),
      ...todos,
    ];
    notifyListeners();
    await _persistTodos();
  }

  Future<void> toggleTodo(String id) async {
    todos = [
      for (final t in todos)
        if (t.id == id) t.copyWith(done: !t.done) else t,
    ];
    notifyListeners();
    await _persistTodos();
  }

  Future<void> deleteTodo(String id) async {
    todos = todos.where((t) => t.id != id).toList();
    notifyListeners();
    await _persistTodos();
  }

  Future<List<DaySessionLog>> fetchDaySessions(String date, {int? memberId}) =>
      api.dayLogSessions(date, memberId: memberId);

  Future<MemberRangeReport?> fetchMyMonthLogs(DateTime monthStart) async {
    final uid = api.currentUserId;
    if (uid == null || uid <= 0 || api.jwt == null) return null;
    final start = DateTime(monthStart.year, monthStart.month, 1);
    final end = DateTime(monthStart.year, monthStart.month + 1, 1);
    return fetchMemberRangeDays(uid, start: start, end: end);
  }

  Future<void> loadActiveGroups({int page = 1}) async {
    final currentUser = user;
    final epoch = _authEpoch;
    if (currentUser == null || activeGroupsLoading) return;
    activeGroupsLoading = true;
    notifyListeners();
    try {
      final result = await api.activeGroups(currentUser.countryId, page: page);
      if (user != null && epoch == _authEpoch) {
        if (page == 1) {
          activeGroupList = result;
        } else {
          final seen = activeGroupList.map((g) => g.id).toSet();
          activeGroupList = [
            ...activeGroupList,
            for (final g in result)
              if (seen.add(g.id)) g,
          ];
        }
      }
    } catch (_) {
    } finally {
      activeGroupsLoading = false;
      if (epoch == _authEpoch) notifyListeners();
    }
  }

  /// 오늘 총 공부시간 = 과목별 합(타이머+수동추가 포함, dl.sm+dl.ad와 일치).
  /// 과목별 데이터 없으면 dl.sm 폴백.
  int get todayStudyMs {
    if (subjectTimes.isNotEmpty) {
      return subjectTimes.values.fold(0, (a, b) => a + b);
    }
    return user?.dayLog?.studyMs ?? 0;
  }

  // 프로필/과목 재동기화 (새로고침 버튼용)
  bool profileLoading = false;

  Future<void> reloadProfile() async {
    if (api.jwt == null) return;
    profileLoading = true;
    errorText = null;
    notifyListeners();
    try {
      user = await api.reloadInfo();
      await _refreshSubjectTimesQuietly();
    } catch (e) {
      errorText = 'Could not load subjects: ${_readableError(e)}';
    }
    profileLoading = false;
    notifyListeners();
  }

  Future<void> refreshSubjectTimes() async {
    final loggedTimes = await api.dayLogSubjects(_currentLogDate());
    final mergedTimes = _mergedSubjectTimes(loggedTimes);
    subjectTimesById = mergedTimes.byId;
    subjectTimes = mergedTimes.byTitle;
    notifyListeners();
  }

  // 통계 상태
  int? myRank;
  List<RankMember> ranks = [];
  bool statsLoading = false;
  String? statsErrorText;
  static const int _rankPageSize = 28;
  int _rankPage = 0;
  String? _activeRankDate;
  bool rankHasMore = false;
  bool rankLoadingMore = false;

  String get activeStatsDate => _activeRankDate ?? _currentLogDate();

  int? get currentUserId => api.currentUserId;

  // 그룹 상태
  List<Group> groups = [];
  List<Group> joinedGroups = [];
  List<Group> searchResults = [];
  bool groupsLoading = false;
  bool groupsLoadingMore = false;
  bool groupsHasMore = false;
  int _browsePage = 1;
  String? groupsLoadMoreError;
  bool searchLoading = false;
  bool searchLoadingMore = false;
  bool searchHasMore = false;
  int _searchPage = 1;
  String activeSearchQuery = '';
  int _searchRequestSeq = 0;
  String? searchErrorText;
  String? searchLoadMoreError;
  Map<String, String> groupSectionErrors = {};
  Map<int, int> groupUnreadCounts = {};
  Timer? _badgePoller;

  int get totalUnreadGroupMessages =>
      groupUnreadCounts.values.fold(0, (a, b) => a + b);

  int get unreadNotificationCount =>
      notifications.where((n) => !seenNotificationIds.contains(n.id)).length;

  int unreadCountForGroup(int groupId) => groupUnreadCounts[groupId] ?? 0;

  void _startBadgePolling() {
    if (!enableBadgePolling || api.jwt == null || user == null) return;
    _badgePoller?.cancel();
    _badgePoller = Timer.periodic(const Duration(seconds: 45), (_) {
      refreshGroupChatBadges();
      refreshNotifications();
    });
  }

  Future<void> _ensureAlertStateLoaded() async {
    final uid = api.currentUserId;
    if (uid == null || uid <= 0 || _loadedAlertStateUserId == uid) return;
    final sp = await SharedPreferences.getInstance();
    final storedSeen = sp.getStringList('seen_notifications_$uid') ?? const [];
    final storedCleared =
        sp.getStringList('cleared_notifications_$uid') ?? const [];
    seenNotificationIds = storedSeen.toSet();
    clearedNotificationIds = storedCleared.toSet();
    _alertedNotificationIds
      ..clear()
      ..addAll(storedSeen)
      ..addAll(storedCleared);

    final rawBadges = sp.getString('notified_chat_badges_$uid');
    final parsedBadges = <int, int>{};
    if (rawBadges != null && rawBadges.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBadges);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final gid = int.tryParse(k.toString());
            final cnt = intValue(v);
            if (gid != null && gid > 0 && cnt > 0) parsedBadges[gid] = cnt;
          });
        }
      } catch (_) {}
    }
    _notifiedUnreadByGroup = parsedBadges;
    _loadedAlertStateUserId = uid;
  }

  Future<void> _persistNotifiedBadges() async {
    final uid = api.currentUserId;
    if (uid == null || uid <= 0) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final encoded = <String, int>{};
      _notifiedUnreadByGroup.forEach((k, v) {
        if (v > 0) encoded['$k'] = v;
      });
      await sp.setString('notified_chat_badges_$uid', jsonEncode(encoded));
    } catch (_) {}
  }

  Future<void> _persistSeenNotifications() async {
    final uid = api.currentUserId;
    if (uid == null || uid <= 0) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final trimmed = seenNotificationIds.take(300).toList();
      await sp.setStringList('seen_notifications_$uid', trimmed);
    } catch (_) {}
  }

  Future<void> refreshGroupChatBadges() async {
    final currentUser = user;
    final epoch = _authEpoch;
    if (currentUser == null || api.jwt == null) return;
    try {
      await _ensureAlertStateLoaded();
      final counts = await api.groupChatBadges();
      if (user == null || epoch != _authEpoch) return;
      groupUnreadCounts = counts;

      final newlyIncreased = <int, int>{};
      var changedNotified = false;
      for (final prevId in _notifiedUnreadByGroup.keys.toList()) {
        if ((counts[prevId] ?? 0) == 0) {
          _notifiedUnreadByGroup.remove(prevId);
          changedNotified = true;
        }
      }
      counts.forEach((groupId, unread) {
        final previous = _notifiedUnreadByGroup[groupId] ?? 0;
        if (unread > previous) {
          newlyIncreased[groupId] = unread;
          _notifiedUnreadByGroup[groupId] = unread;
          changedNotified = true;
        } else if (unread < previous) {
          _notifiedUnreadByGroup[groupId] = unread;
          changedNotified = true;
        }
      });
      if (changedNotified) {
        unawaited(_persistNotifiedBadges());
      }
      notifyListeners();

      if (desktopNotificationsEnabled && newlyIncreased.isNotEmpty) {
        final groupTitles = <int, String>{
          for (final g in joinedGroups) g.id: g.title,
          for (final g in groups) g.id: g.title,
        };
        final parts = newlyIncreased.entries.take(3).map((e) {
          final name = groupTitles[e.key] ?? '#${e.key}';
          return '$name (${e.value})';
        }).join(', ');
        unawaited(
          desktopShell.showNotification(
            title: AppText.text(languageCode, 'new_group_messages_title'),
            body: parts,
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _persistClearedNotifications() async {
    final uid = api.currentUserId;
    if (uid == null || uid <= 0) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final trimmed = clearedNotificationIds.take(500).toList();
      await sp.setStringList('cleared_notifications_$uid', trimmed);
    } catch (_) {}
  }

  Future<void> refreshNotifications({bool allowDesktopAlert = true}) async {
    final currentUser = user;
    final epoch = _authEpoch;
    if (currentUser == null || api.jwt == null || notificationsLoading) return;
    notificationsLoading = true;
    notificationsError = null;
    notifyListeners();
    try {
      await _ensureAlertStateLoaded();
      final list = await api.userNotifications();
      if (user == null || epoch != _authEpoch) return;
      final visible =
          list.where((n) => !clearedNotificationIds.contains(n.id)).toList();
      notifications = visible;

      final freshAlerts = <UserNotification>[];
      for (final item in visible) {
        if (!seenNotificationIds.contains(item.id) &&
            _alertedNotificationIds.add(item.id)) {
          freshAlerts.add(item);
        }
      }
      if (desktopNotificationsEnabled &&
          allowDesktopAlert &&
          freshAlerts.isNotEmpty) {
        final first = freshAlerts.first;
        final title = first.title.isNotEmpty
            ? first.title
            : AppText.text(languageCode, 'new_notification_title');
        final body = freshAlerts.length == 1
            ? first.message
            : '${first.message} (+${freshAlerts.length - 1})';
        unawaited(desktopShell.showNotification(title: title, body: body));
      }
    } catch (e) {
      if (user != null && epoch == _authEpoch) {
        notificationsError = _readableError(e);
      }
    } finally {
      notificationsLoading = false;
      if (epoch == _authEpoch) notifyListeners();
    }
  }

  Future<void> markAllNotificationsRead() async {
    if (notifications.isEmpty) return;
    var added = false;
    for (final n in notifications) {
      if (seenNotificationIds.add(n.id)) added = true;
      _alertedNotificationIds.add(n.id);
    }
    if (added) {
      notifyListeners();
      await _persistSeenNotifications();
    }
  }

  /// Locally hides all currently loaded notifications immediately and keeps them
  /// hidden across refreshes and app restarts (server has no DELETE endpoint for
  /// `/user/notifications`).
  Future<void> clearNotifications() async {
    await _ensureAlertStateLoaded();
    for (final n in notifications) {
      clearedNotificationIds.add(n.id);
      seenNotificationIds.add(n.id);
      _alertedNotificationIds.add(n.id);
    }
    notifications = [];
    notifyListeners();
    await Future.wait([
      _persistClearedNotifications(),
      _persistSeenNotifications(),
    ]);
  }

  void markGroupChatRead(int groupId) {
    final hadNotified = _notifiedUnreadByGroup.remove(groupId) != null;
    if (hadNotified) {
      unawaited(_persistNotifiedBadges());
    }
    if ((groupUnreadCounts[groupId] ?? 0) == 0) return;
    groupUnreadCounts = {...groupUnreadCounts, groupId: 0};
    notifyListeners();
  }

  Future<void> loadGroups() async {
    final currentUser = user;
    final epoch = _authEpoch;
    if (currentUser == null || groupsLoading) return;
    groupsLoading = true;
    groupsLoadingMore = false;
    groupsLoadMoreError = null;
    groupSectionErrors = {};
    notifyListeners();
    Future<void> loadSection(
      String section,
      Future<List<Group>> request,
      void Function(List<Group>) update,
    ) async {
      try {
        final result = await request;
        if (user != null && epoch == _authEpoch) update(result);
      } catch (e) {
        if (user != null && epoch == _authEpoch) {
          groupSectionErrors[section] = _readableError(e);
        }
      }
      if (user != null && epoch == _authEpoch) notifyListeners();
    }
    await Future.wait([
      loadSection('my_groups', api.myGroups(), (value) => joinedGroups = value),
      loadSection('browse_groups', api.browseGroups(currentUser.countryId, page: 1),
          (value) {
        groups = value;
        _browsePage = 1;
        groupsHasMore = value.isNotEmpty;
      }),
    ]);
    groupsLoading = false;
    notifyListeners();
    await refreshGroupChatBadges();
  }

  Future<void> searchGroups(String query) async {
    final currentUser = user;
    final epoch = _authEpoch;
    final trimmed = query.trim();
    if (currentUser == null) return;
    if (trimmed.isEmpty) {
      clearGroupSearch();
      return;
    }
    final seq = ++_searchRequestSeq;
    activeSearchQuery = trimmed;
    searchLoading = true;
    searchLoadingMore = false;
    searchHasMore = false;
    _searchPage = 1;
    searchErrorText = null;
    searchLoadMoreError = null;
    notifyListeners();
    try {
      final results = await api.searchGroups(trimmed, page: 1);
      if (user == null || epoch != _authEpoch || seq != _searchRequestSeq) {
        return;
      }
      searchResults = results;
      _searchPage = 1;
      searchHasMore = results.isNotEmpty;
    } catch (e) {
      if (user == null || epoch != _authEpoch || seq != _searchRequestSeq) {
        return;
      }
      searchErrorText = _readableError(e);
      searchResults = [];
    } finally {
      if (user != null && epoch == _authEpoch && seq == _searchRequestSeq) {
        searchLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreSearchGroups() async {
    final currentUser = user;
    final epoch = _authEpoch;
    if (currentUser == null ||
        activeSearchQuery.isEmpty ||
        searchLoading ||
        searchLoadingMore ||
        !searchHasMore) {
      return;
    }
    final seq = _searchRequestSeq;
    final query = activeSearchQuery;
    searchLoadingMore = true;
    searchLoadMoreError = null;
    notifyListeners();
    try {
      final nextPage = _searchPage + 1;
      final page = await api.searchGroups(query, page: nextPage);
      if (user == null || epoch != _authEpoch || seq != _searchRequestSeq) {
        return;
      }
      final existingIds = searchResults.map((group) => group.id).toSet();
      final appended = <Group>[];
      for (final group in page) {
        if (existingIds.add(group.id)) appended.add(group);
      }
      searchResults = [...searchResults, ...appended];
      _searchPage = nextPage;
      searchHasMore = appended.isNotEmpty;
    } catch (e) {
      if (user != null && epoch == _authEpoch && seq == _searchRequestSeq) {
        searchLoadMoreError = _readableError(e);
      }
    } finally {
      if (seq == _searchRequestSeq) {
        searchLoadingMore = false;
        notifyListeners();
      }
    }
  }

  void clearGroupSearch() {
    _searchRequestSeq++;
    activeSearchQuery = '';
    searchResults = [];
    searchLoading = false;
    searchLoadingMore = false;
    searchHasMore = false;
    _searchPage = 1;
    searchErrorText = null;
    searchLoadMoreError = null;
    notifyListeners();
  }

  Future<void> loadMoreGroups() async {
    final currentUser = user;
    final epoch = _authEpoch;
    if (currentUser == null || groupsLoading || groupsLoadingMore || !groupsHasMore) {
      return;
    }
    groupsLoadingMore = true;
    groupsLoadMoreError = null;
    notifyListeners();
    try {
      final nextPage = _browsePage + 1;
      final page = await api.browseGroups(currentUser.countryId, page: nextPage);
      if (user == null || epoch != _authEpoch) return;
      final existingIds = groups.map((group) => group.id).toSet();
      final appended = <Group>[];
      for (final group in page) {
        if (existingIds.add(group.id)) appended.add(group);
      }
      groups = [...groups, ...appended];
      _browsePage = nextPage;
      groupsHasMore = appended.isNotEmpty;
    } catch (e) {
      if (user != null && epoch == _authEpoch) {
        groupsLoadMoreError = _readableError(e);
      }
    } finally {
      groupsLoadingMore = false;
      notifyListeners();
    }
  }

  Future<List<GroupMember>> fetchMembers(int groupId, {bool isLooking = true}) {
    final cid = (user?.countryId ?? 0) > 0 ? user!.countryId : 22;
    return api.groupMembers(groupId, cid, isLooking: isLooking);
  }

  Future<Group> createGroup({
    required String title,
    required int categoryId,
    required String notice,
    required int goalTime,
    required String password,
    required int maxMemberCount,
    required bool useApproval,
    List<String> questions = const [],
    String nicknameRule = '',
  }) async {
    final trimmedTitle = title.trim();
    await api.validateGroupTitle(trimmedTitle);
    final created = await api.createGroup(
      title: trimmedTitle,
      categoryId: categoryId,
      notice: notice.trim(),
      goalTime: goalTime,
      password: password,
      maxMemberCount: maxMemberCount,
      useApproval: useApproval,
      questions: questions
          .map((q) => q.trim())
          .where((q) => q.isNotEmpty)
          .toList(),
      nicknameRule: nicknameRule.trim(),
    );
    await loadGroups();
    return created;
  }

  Future<MemberDialogInfo?> fetchMemberDialog(int groupId, GroupMember member) {
    if (member.groupUserId <= 0) return Future.value(null);
    final date = member.studyDate.isNotEmpty
        ? member.studyDate
        : _currentLogDate();
    return api.groupMemberDialog(
      memberId: member.userId,
      date: date,
      groupUserId: member.groupUserId,
      groupId: groupId,
    );
  }

  Future<MemberRangeReport> fetchMemberRangeDays(
    int memberId, {
    required DateTime start,
    required DateTime end,
  }) {
    String fmtUnpadded(DateTime d) => '${d.year}-${d.month}-${d.day}';
    return api.memberRangeDays(
      memberId: memberId,
      startDate: fmtUnpadded(start),
      endDate: fmtUnpadded(end),
      isMember: true,
    );
  }

  Future<SubjectTimeSnapshot> fetchMemberDaySubjects(
    int memberId,
    String date,
  ) =>
      api.dayLogSubjects(date, memberId: memberId);

  /// Groups whose join request was sent but still waits for owner approval.
  Set<int> pendingApprovalGroupIds = {};

  bool isGroupPendingApproval(int groupId) =>
      pendingApprovalGroupIds.contains(groupId);

  /// `gji` from GET /logs/group/members/v2 (ua / qs / nr).
  Future<GroupJoinRequirements> fetchGroupJoinRequirements(int groupId) {
    final countryId = user?.countryId ?? 0;
    return api.fetchGroupJoinRequirements(
        groupId, countryId > 0 ? countryId : 22);
  }

  /// Returns `true` when joined, `false` when the request waits for approval.
  Future<bool> joinGroup(
    int groupId, {
    String? password,
    String? nicknameOverride,
    List<Map<String, String>>? groupQaList,
    bool knownUsesApproval = false,
  }) async {
    final currentUser = user;
    if (currentUser == null) {
      throw StateError('Sign in before joining a group.');
    }
    if (password != null && password.isNotEmpty) {
      await api.checkGroupPassword(groupId, password);
    }
    final nickname = (nicknameOverride != null &&
            nicknameOverride.trim().isNotEmpty)
        ? nicknameOverride.trim()
        : currentUser.nickname;
    final joined = await api.joinGroup(
      groupId,
      nickname: nickname,
      password: password,
      groupQaList: groupQaList,
    );
    List<Group> confirmed;
    try {
      confirmed = await api.myGroups();
    } catch (_) {
      throw StateError('Participation could not be verified. Refresh groups before retrying.');
    }
    joinedGroups = confirmed;
    notifyListeners();
    if (confirmed.any((group) => group.id == groupId)) {
      pendingApprovalGroupIds.remove(groupId);
      await loadGroups();
      return true;
    }
    final awaitingApproval = knownUsesApproval ||
        (groupQaList != null && groupQaList.isNotEmpty) ||
        (joined != null && !joined.isMember && joined.waitingCount > 0);
    if (awaitingApproval) {
      pendingApprovalGroupIds = {...pendingApprovalGroupIds, groupId};
      notifyListeners();
      await loadGroups();
      return false;
    }
    throw StateError('Participation is not confirmed. The group may require approval.');
  }

  Future<void> leaveGroup(int groupId) async {
    await api.leaveGroup(groupId);
    List<Group> confirmed;
    try {
      confirmed = await api.myGroups();
    } catch (_) {
      throw StateError('Group leave could not be verified. Refresh groups before retrying.');
    }
    joinedGroups = confirmed;
    groupUnreadCounts = {...groupUnreadCounts}..remove(groupId);
    notifyListeners();
    if (confirmed.any((group) => group.id == groupId)) {
      throw StateError('Group leave was not confirmed.');
    }
    await loadGroups();
  }

  Future<void> nudgeGroupMember(int groupId, int userId) {
    final currentUser = user;
    if (currentUser == null) {
      throw StateError('Sign in before sending a nudge.');
    }
    return api.nudgeMember(
      userId: userId,
      groupId: groupId,
      fromNickname: currentUser.nickname,
    );
  }

  Future<List<GroupMessage>> fetchGroupMessages(int groupId) =>
      api.groupMessages(groupId);

  Future<void> sendGroupMessage(int groupId, String message,
      {GroupMessage? replyTo}) {
    final currentUser = user;
    if (currentUser == null) {
      throw StateError('Sign in before sending a group message.');
    }
    return api.sendGroupMessage(groupId, message,
        nickname: currentUser.nickname,
        category: currentUser.category,
        parent: replyTo?.toReplyParent());
  }

  Future<void> addGroupMessageReaction(
          int groupId, String messageId, String emoji) =>
      api.addGroupMessageReaction(groupId, messageId, emoji);

  Future<void> removeGroupMessageReaction(
          int groupId, String messageId, String emoji) =>
      api.removeGroupMessageReaction(groupId, messageId, emoji);

  Future<void> deleteGroupMessage(int groupId, String messageId) =>
      api.deleteGroupMessage(groupId, messageId);

  Future<void> sendGroupImageMessage(
      int groupId, Uint8List imageBytes, String contentType, String extension,
      {String caption = '', GroupMessage? replyTo}) {
    final currentUser = user;
    if (currentUser == null) {
      throw StateError('Sign in before sending a group image.');
    }
    return api.sendGroupImageMessage(
      groupId,
      imageBytes,
      contentType: contentType,
      extension: extension,
      nickname: currentUser.nickname,
      category: currentUser.category,
      caption: caption,
      parent: replyTo?.toReplyParent(),
    );
  }

  bool get loggedIn =>
      user != null && api.jwt != null && !onboardingInProgress;
  bool get studying => activeSubject != null;

  /// 공식 YPT 비밀번호 규칙: 최소 8자 + 대문자/소문자/숫자/특수문자 중 2종 이상 포함.
  static bool isValidYptPassword(String password) {
    if (password.length < 8) return false;
    var categories = 0;
    if (RegExp(r'[A-Z]').hasMatch(password)) categories++;
    if (RegExp(r'[a-z]').hasMatch(password)) categories++;
    if (RegExp(r'[0-9]').hasMatch(password)) categories++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) categories++;
    return categories >= 2;
  }

  /// 공식 YPT 닉네임 길이 기준: UTF-8 바이트 수 (최대 60 Bytes).
  static int utf8ByteLength(String value) => utf8.encode(value).length;

  Future<void> _syncTrayLabels() async {
    if (!desktopShell.isSupported) return;
    await desktopShell.updateTrayLabels(
      tooltip: AppText.text(languageCode, 'app_name'),
      showLabel: AppText.text(languageCode, 'tray_show'),
      quitLabel: AppText.text(languageCode, 'tray_quit'),
    );
  }

  Future<void> _syncDesktopShell(SharedPreferences sp) async {
    backgroundTrayEnabled = sp.getBool('background_tray_enabled') ?? true;
    desktopNotificationsEnabled =
        sp.getBool('desktop_notifications_enabled') ?? true;
    if (desktopShell.isSupported) {
      final nativeSettings = await desktopShell.getSettings();
      launchAtStartupEnabled = nativeSettings.launchAtStartup;
      await desktopShell.setBackgroundTray(backgroundTrayEnabled);
      await _syncTrayLabels();
    }
  }

  Future<void> setBackgroundTrayEnabled(bool enabled) async {
    backgroundTrayEnabled = enabled;
    notifyListeners();
    await desktopShell.setBackgroundTray(enabled);
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('background_tray_enabled', enabled);
  }

  Future<void> setLaunchAtStartupEnabled(bool enabled) async {
    final applied = await desktopShell.setLaunchAtStartup(enabled);
    launchAtStartupEnabled = desktopShell.isSupported ? applied : enabled;
    notifyListeners();
  }

  Future<void> setDesktopNotificationsEnabled(bool enabled) async {
    desktopNotificationsEnabled = enabled;
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('desktop_notifications_enabled', enabled);
  }

  Future<void> sendPasswordResetCode(String email) =>
      api.sendPasswordResetCode(email.trim(), language: 'en');

  Future<void> resetPasswordAndLogin({
    required String email,
    required String password,
    required String code,
  }) async {
    final res = await api.resetPassword(
      email: email.trim(),
      password: password,
      code: code.trim(),
    );
    switch (res) {
      case SignInOk(:final data):
        _authEpoch++;
        onboardingInProgress = false;
        user = data;
        errorText = null;
        final sp = await SharedPreferences.getInstance();
        await sp.setString('jwt', data.jwt!);
        try {
          user = await api.reloadInfo();
        } catch (_) {}
        await _restorePendingStop();
        await _refreshSubjectTimesQuietly();
        _startBadgePolling();
        unawaited(refreshGroupChatBadges());
        unawaited(refreshNotifications(allowDesktopAlert: false));
        notifyListeners();
      case SignInError(:final code):
        throw YptApiException(code);
    }
  }

  /// GET /user/unregister — permanently deletes the account, then logs out.
  Future<void> deleteAccount() async {
    if (studying) await stopTimer();
    await api.unregisterAccount();
    _clearTimer();
    stopPending = false;
    timerLoading = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingKey = _pendingStopKey;
      final activeKey = _activeSessionKey;
      if (pendingKey != null) await prefs.remove(pendingKey);
      if (activeKey != null) await prefs.remove(activeKey);
    } catch (_) {}
    await logout();
  }

  Future<void> sendSignupCode(String email) =>
      api.sendSignupCode(email.trim(), language: 'en');

  Future<void> verifySignupCode(String email, String code) =>
      api.verifySignupCode(email.trim(), code.trim());

  Future<void> beginEmailAccountSignup({
    required String email,
    required String password,
    required String code,
  }) async {
    final res = await api.createEmailAccount(
      email: email.trim(),
      password: password,
      code: code.trim(),
      language: 'en',
    );
    switch (res) {
      case SignInOk(:final data):
        _authEpoch++;
        onboardingInProgress = true;
        user = data;
        final sp = await SharedPreferences.getInstance();
        await sp.setString('jwt', data.jwt!);
        notifyListeners();
      case SignInError(:final code):
        throw YptApiException(code);
    }
  }

  Future<void> submitSignupNickname(String nickname) async {
    final trimmed = nickname.trim();
    await api.changeNickname(trimmed);
    if (user != null) {
      user = UserData(
        jwt: user!.jwt,
        nickname: trimmed,
        category: user!.category,
        email: user!.email,
        subjects: user!.subjects,
        dayLog: user!.dayLog,
        categoryId: user!.categoryId,
        countryId: user!.countryId,
      );
      notifyListeners();
    }
  }

  Future<List<CountryOption>> fetchSignupCountries() => api.fetchCountries();

  Future<List<CategoryOption>> fetchSignupCategories(int countryId) async {
    try {
      final list = await api.fetchCategoriesByCountry(countryId);
      if (list.isNotEmpty) return list;
    } catch (_) {
      if (countryId != 22) rethrow;
    }
    if (countryId == 22) {
      return CategoryOption.verifiedTurkeyDefaults;
    }
    return const [];
  }

  Future<void> completeSignupCategory(int categoryId) async {
    await api.selectCategoryByCountry(categoryId);
    try {
      user = await api.reloadInfo();
    } catch (_) {}
    onboardingInProgress = false;
    await _refreshSubjectTimesQuietly();
    _startBadgePolling();
    unawaited(refreshGroupChatBadges());
    unawaited(refreshNotifications(allowDesktopAlert: false));
    notifyListeners();
  }

  int subjectStudyMs(Subject subject) {
    // 과목별 오늘 시간은 ls에 title로만 와서 byTitle에 있음. byId는 0 기본값이라
    // containsKey만 보면 0을 반환해 버림 → byId/byTitle 중 큰 값 채택.
    final byTitle = subjectTimes[_subjectKey(subject.title)] ?? 0;
    final byId = subject.id > 0 ? (subjectTimesById[subject.id] ?? 0) : 0;
    final best = byId > byTitle ? byId : byTitle;
    return best > 0 ? best : subject.studyMs;
  }

  static String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  static String todayStr() => _formatDate(DateTime.now());

  static String _yesterdayStr() =>
      _formatDate(DateTime.now().subtract(const Duration(days: 1)));

  String _currentLogDate() {
    final date = user?.dayLog?.date.trim();
    if (date != null && date.length >= 10) return date.substring(0, 10);
    return todayStr();
  }

  Future<void> loadStats() async {
    final currentUser = user;
    final epoch = _authEpoch;
    if (currentUser == null) return;
    statsLoading = true;
    statsErrorText = null;
    ranks = [];
    _rankPage = 0;
    _activeRankDate = null;
    rankHasMore = false;
    rankLoadingMore = false;
    notifyListeners();
    // Refresh profile/dayLog date quietly if needed, or keep current user dayLog date.
    try {
      final refreshed = await api.reloadInfo();
      if (user != null && epoch == _authEpoch) {
        user = refreshed;
      }
    } catch (_) {}
    // 각각 독립 실행 — 하나 실패해도 나머지는 로드 (랭킹이 과목시간 실패에 막히지 않게)
    try {
      await refreshSubjectTimes();
    } catch (_) {}
    try {
      myRank = await api.myCategoryRank(user!.categoryId, user!.countryId);
    } catch (e) {
      statsErrorText = 'Could not load rank: ${_readableError(e)}';
    }
    try {
      var targetDate = _currentLogDate();
      var firstPage = await api.categoryRanks(0, user!.countryId,
          date: targetDate, type: 'day', page: 1, groupId: 0, isCam: false);
      if (firstPage.isEmpty && targetDate == todayStr()) {
        final fallbackDate = _yesterdayStr();
        final fallbackPage = await api.categoryRanks(0, user!.countryId,
            date: fallbackDate,
            type: 'day',
            page: 1,
            groupId: 0,
            isCam: false);
        if (fallbackPage.isNotEmpty) {
          targetDate = fallbackDate;
          firstPage = fallbackPage;
        }
      }
      _activeRankDate = targetDate;
      ranks = firstPage;
      _rankPage = 1;
      rankHasMore = firstPage.length >= _rankPageSize;
    } catch (e) {
      statsErrorText ??= 'Could not load ranking: ${_readableError(e)}';
    }
    statsLoading = false;
    notifyListeners();
  }

  Future<void> loadMoreRanks() async {
    if (user == null || !rankHasMore || rankLoadingMore) return;
    rankLoadingMore = true;
    notifyListeners();
    try {
      final nextPage = _rankPage + 1;
      final page = await api.categoryRanks(0, user!.countryId,
          date: _activeRankDate ?? _currentLogDate(),
          type: 'day',
          page: nextPage,
          groupId: 0,
          isCam: false);
      final existingIds = ranks.map((member) => member.userId).toSet();
      final appended = <RankMember>[];
      for (final member in page) {
        if (existingIds.add(member.userId)) appended.add(member);
      }
      ranks = [...ranks, ...appended];
      _rankPage = nextPage;
      rankHasMore = page.length >= _rankPageSize;
    } catch (e) {
      statsErrorText = 'Could not load more ranking: ${_readableError(e)}';
    } finally {
      rankLoadingMore = false;
      notifyListeners();
    }
  }

  Future<void> tryAutoLogin() async {
    final sp = await SharedPreferences.getInstance();
    languageCode = sp.getString('language_code') ?? 'en';
    unawaited(_syncDesktopShell(sp));
    notifyListeners();
    final t = sp.getString('jwt');
    if (t == null || t.isEmpty) return;
    api.jwt = t;
    loading = true;
    notifyListeners();
    try {
      _authEpoch++;
      onboardingInProgress = false;
      user = await api.reloadInfo();
      await _restorePendingStop();
      await _refreshSubjectTimesQuietly(); // 과목별 오늘 시간
      _startBadgePolling();
      unawaited(refreshGroupChatBadges());
      unawaited(refreshNotifications());
    } catch (_) {
      api.jwt = null; // 만료/오류
      user = null;
      await sp.remove('jwt');
    }
    loading = false;
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    if (!const {'en', 'tr', 'ku'}.contains(code) || code == languageCode) {
      return;
    }
    languageCode = code;
    notifyListeners();
    unawaited(_syncTrayLabels());
    final sp = await SharedPreferences.getInstance();
    await sp.setString('language_code', code);
  }

  Future<bool> login(String email, String password) async {
    loading = true;
    errorText = null;
    notifyListeners();
    try {
      final res = await api.signIn(email, password);
      switch (res) {
        case SignInOk(:final data):
          _authEpoch++;
          onboardingInProgress = false;
          user = data;
          final sp = await SharedPreferences.getInstance();
          await sp.setString('jwt', data.jwt!);
          await _restorePendingStop();
          await _refreshSubjectTimesQuietly(); // 과목별 오늘 시간
          _startBadgePolling();
          unawaited(refreshGroupChatBadges());
          unawaited(refreshNotifications());
          loading = false;
          notifyListeners();
          return true;
        case SignInError(:final code):
          errorText = errorMessage(code);
      }
    } catch (e) {
      errorText = 'Network error: ${_readableError(e)}';
    }
    loading = false;
    notifyListeners();
    return false;
  }

  /// 소셜 로그인 (Kakao/Naver): 시스템 브라우저 OAuth → YPT 교환 → jwt 저장.
  /// 반환: true=성공, false=실패/취소.
  Future<bool> socialLogin(SocialProvider provider) async {
    loading = true;
    errorText = null;
    notifyListeners();
    final auth = SocialAuth(provider);
    try {
      final cred = await auth.authenticate();
      final res = await api.socialSignIn(cred);
      switch (res) {
        case SignInOk(:final data):
          _authEpoch++;
          user = data;
          final sp = await SharedPreferences.getInstance();
          await sp.setString('jwt', data.jwt!);
          // sign-up-jwt 응답은 과목(ss)을 비워 줄 수 있어 전체 데이터로 동기화
          try {
            user = await api.reloadInfo();
          } catch (_) {}
          await _restorePendingStop();
          await _refreshSubjectTimesQuietly();
          _startBadgePolling();
          unawaited(refreshGroupChatBadges());
          loading = false;
          notifyListeners();
          return true;
        case SignInError(:final code):
          errorText = errorMessage(code);
      }
    } on SocialAuthCancelled {
      // 사용자가 로그인 안 함(취소/타임아웃) — 조용히 무시
    } catch (e) {
      errorText = '${provider.name} login failed: ${_readableError(e)}';
    } finally {
      auth.close();
    }
    loading = false;
    notifyListeners();
    return false;
  }

  Future<void> logout() async {
    await stopTimer();
    if (studying || timerLoading) return;
    final sp = await SharedPreferences.getInstance();
    await sp.remove('jwt');
    _authEpoch++;
    onboardingInProgress = false;
    api.jwt = null;
    user = null;
    notifications = [];
    seenNotificationIds = {};
    clearedNotificationIds = {};
    _alertedNotificationIds.clear();
    _notifiedUnreadByGroup = {};
    _loadedAlertStateUserId = null;
    _loadedLocalExtrasUserId = null;
    countdowns = [];
    todos = [];
    activeGroupList = [];
    activeGroupsLoading = false;
    notificationsLoading = false;
    notificationsError = null;
    subjectTimesById = {};
    subjectTimes = {};
    myRank = null;
    ranks = [];
    _rankPage = 0;
    _activeRankDate = null;
    rankHasMore = false;
    rankLoadingMore = false;
    groups = [];
    joinedGroups = [];
    searchResults = [];
    groupsLoading = false;
    groupsLoadingMore = false;
    groupsHasMore = false;
    _browsePage = 1;
    groupsLoadMoreError = null;
    searchLoading = false;
    searchLoadingMore = false;
    searchHasMore = false;
    _searchPage = 1;
    activeSearchQuery = '';
    _searchRequestSeq++;
    searchErrorText = null;
    searchLoadMoreError = null;
    groupUnreadCounts = {};
    pendingApprovalGroupIds = {};
    _badgePoller?.cancel();
    _badgePoller = null;
    errorText = null;
    timerErrorText = null;
    stopPhase = StopPhase.idle;
    lastStopLocalMs = null;
    lastStopServerMs = null;
    stopTimedOut = false;
    stopPending = false;
    statsErrorText = null;
    groupSectionErrors = {};
    notifyListeners();
  }

  Future<void> startTimer(Subject s) async {
    if (timerLoading || stopPending) return;
    if (studying) await stopTimer();
    if (studying) return;
    final startedAtMs = DateTime.now().millisecondsSinceEpoch;
    timerLoading = true;
    timerErrorText = null;
    stopPhase = StopPhase.idle;
    lastStopLocalMs = null;
    lastStopServerMs = null;
    stopTimedOut = false;
    notifyListeners();
    try {
      await api.studyStart(s.title, taskId: null);
      activeSubject = s;
      _startedAtMs = startedAtMs;
      _startTicker();
      final activeKey = _activeSessionKey;
      if (activeKey != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setStringList(activeKey, [
            '$startedAtMs',
            '${s.id}',
            _currentLogDate(),
          ]);
        } catch (_) {}
      }
    } catch (e) {
      timerErrorText = 'Could not start timer: ${_readableError(e)}';
    }
    timerLoading = false;
    notifyListeners();
  }

  bool stopPending = false;

  String? get _pendingStopKey {
    final id = api.currentUserId;
    return id != null && id > 0 ? 'pending_study_stop_$id' : null;
  }

  String? get _activeSessionKey {
    final id = api.currentUserId;
    return id != null && id > 0 ? 'active_study_session_$id' : null;
  }

  Future<void> _restorePendingStop() async {
    final key = _pendingStopKey;
    if (key == null || user == null) return;
    final prefs = await SharedPreferences.getInstance();
    final record = prefs.getStringList(key);
    if (record != null && record.length >= 3) {
      final started = int.tryParse(record[0]);
      final subjectId = int.tryParse(record[1]);
      final duration = int.tryParse(record[2]);
      if (started != null &&
          subjectId != null &&
          duration != null &&
          duration >= 0) {
        for (final subject in user!.subjects) {
          if (subject.id == subjectId) {
            activeSubject = subject;
            _startedAtMs = started;
            elapsed = Duration(milliseconds: duration);
            stopPending = true;
            stopPhase = StopPhase.unconfirmed;
            timerErrorText = 'Saving could not be confirmed.';
            return;
          }
        }
      }
      await prefs.remove(key);
    }

    final activeKey = _activeSessionKey;
    if (activeKey == null) return;
    final activeRecord = prefs.getStringList(activeKey);
    if (activeRecord == null || activeRecord.length < 3) return;
    final started = int.tryParse(activeRecord[0]);
    final subjectId = int.tryParse(activeRecord[1]);
    final logDate = activeRecord[2];
    if (started == null ||
        subjectId == null ||
        logDate != _currentLogDate()) {
      await prefs.remove(activeKey);
      return;
    }
    for (final subject in user!.subjects) {
      if (subject.id == subjectId) {
        activeSubject = subject;
        _startedAtMs = started;
        _startTicker();
        return;
      }
    }
    await prefs.remove(activeKey);
  }

  Future<void> checkServerAndClearPendingStop() async {
    if (timerLoading) return;
    timerLoading = true;
    timerErrorText = null;
    notifyListeners();
    try {
      if (api.jwt != null) {
        user = await api.reloadInfo();
        await _refreshSubjectTimesQuietly();
      }
    } catch (e) {
      timerErrorText = _readableError(e);
      timerLoading = false;
      notifyListeners();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final key = _pendingStopKey;
    if (key != null) await prefs.remove(key);
    final activeKey = _activeSessionKey;
    if (activeKey != null) await prefs.remove(activeKey);
    _clearTimer();
    stopPending = false;
    stopTimedOut = false;
    stopPhase = StopPhase.idle;
    timerLoading = false;
    notifyListeners();
  }

  Future<void> stopTimer() async {
    if (timerLoading) return;
    final previousSubject = activeSubject;
    final started = _startedAtMs;
    if (previousSubject == null || started == null) {
      _clearTimer();
      stopPending = false;
      stopPhase = StopPhase.idle;
      notifyListeners();
      return;
    }
    // Freeze the display immediately while preserving the original start time.
    _syncElapsedIfRunning();
    _ticker?.cancel();
    _ticker = null;
    stopPending = true;
    timerLoading = true;
    stopPhase = StopPhase.savingLocal;
    timerErrorText = null;
    stopTimedOut = false;
    lastStopLocalMs = null;
    lastStopServerMs = null;
    notifyListeners();
    final localClock = Stopwatch()..start();
    final requestClock = Stopwatch();
    DayLog? stopDayLog;
    try {
      final key = _pendingStopKey;
      if (key != null) {
        final prefs = await SharedPreferences.getInstance();
        final stored = await prefs.setStringList(key, [
          '$started',
          '${previousSubject.id}',
          '${elapsed.inMilliseconds}',
          _currentLogDate(),
          '$todayStudyMs',
        ]);
        if (!stored) throw StateError('Could not keep the session locally.');
        final activeKey = _activeSessionKey;
        if (activeKey != null) await prefs.remove(activeKey);
      }
      localClock.stop();
      lastStopLocalMs = localClock.elapsedMilliseconds;
      stopPhase = StopPhase.waitingServer;
      notifyListeners();
      requestClock.start();
      stopDayLog = await api.studyStop(started);
      requestClock.stop();
      lastStopServerMs = requestClock.elapsedMilliseconds;
    } catch (e) {
      localClock.stop();
      requestClock.stop();
      lastStopLocalMs ??= localClock.elapsedMilliseconds;
      if (requestClock.elapsedMilliseconds > 0 ||
          stopPhase == StopPhase.waitingServer) {
        lastStopServerMs = requestClock.elapsedMilliseconds;
      }
      stopTimedOut = e is TimeoutException ||
          e.toString().startsWith('TimeoutException');
      stopPhase = StopPhase.unconfirmed;
      timerErrorText = _readableError(e);
      timerLoading = false;
      notifyListeners();
      return;
    } finally {
      localClock.stop();
      requestClock.stop();
      if (kDebugMode) {
        debugPrint('Stop local storage: ${localClock.elapsedMilliseconds} ms; '
            'request: ${requestClock.elapsedMilliseconds} ms');
      }
    }
    // A refresh failure must never turn a confirmed stop into a retry.
    final key = _pendingStopKey;
    final activeKey = _activeSessionKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (key != null) await prefs.remove(key);
      if (activeKey != null) await prefs.remove(activeKey);
    } catch (_) {
      if (kDebugMode) debugPrint('Could not remove the local pending session.');
    }
    if (stopDayLog != null && user != null) {
      user = user!.withDayLog(stopDayLog);
      if (stopDayLog.subjectTimes.byId.isNotEmpty ||
          stopDayLog.subjectTimes.byTitle.isNotEmpty) {
        final merged = _mergedSubjectTimes(stopDayLog.subjectTimes);
        subjectTimesById = merged.byId;
        subjectTimes = merged.byTitle;
      }
    }
    _clearTimer();
    stopPending = false;
    stopTimedOut = false;
    timerLoading = false;
    stopPhase = StopPhase.refreshingTotals;
    notifyListeners();
    final epoch = _authEpoch;
    try {
      final refreshed = await api.reloadInfo();
      if (user == null || epoch != _authEpoch) return;
      user = refreshed;
      await _refreshSubjectTimesQuietly();
      stopPhase = StopPhase.confirmed;
      notifyListeners();
    } catch (e) {
      if (user != null && epoch == _authEpoch) {
        stopPhase = StopPhase.confirmedRefreshFailed;
        timerErrorText = 'Saved, but refresh failed: ${_readableError(e)}';
        notifyListeners();
      }
    }
  }

  void _syncElapsedIfRunning() {
    if (!stopPending) _syncElapsed();
  }

  void _startTicker() {
    _ticker?.cancel();
    _syncElapsed();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _syncElapsed();
      notifyListeners();
    });
  }

  void _syncElapsed() {
    final started = _startedAtMs;
    if (started == null) {
      elapsed = Duration.zero;
      return;
    }
    final current = DateTime.now().millisecondsSinceEpoch - started;
    elapsed = Duration(milliseconds: current < 0 ? 0 : current);
  }

  void _clearTimer() {
    _ticker?.cancel();
    _ticker = null;
    activeSubject = null;
    _startedAtMs = null;
    elapsed = Duration.zero;
  }

  Future<void> _refreshSubjectTimesQuietly() async {
    try {
      await refreshSubjectTimes();
    } catch (_) {}
  }

  SubjectTimeSnapshot _mergedSubjectTimes(SubjectTimeSnapshot loggedTimes) {
    final byId = <int, int>{};
    final byTitle = <String, int>{};

    void merge(SubjectTimeSnapshot snapshot) {
      for (final entry in snapshot.byId.entries) {
        if (entry.value > 0 || !byId.containsKey(entry.key)) {
          byId[entry.key] = entry.value;
        }
      }
      for (final entry in snapshot.byTitle.entries) {
        final key = _subjectKey(entry.key);
        if (entry.value > 0 || !byTitle.containsKey(key)) {
          byTitle[key] = entry.value;
        }
      }
    }

    for (final subject in user?.subjects ?? const <Subject>[]) {
      if (subject.id > 0) byId[subject.id] = subject.studyMs;
      byTitle[_subjectKey(subject.title)] = subject.studyMs;
    }
    final dayLogTimes = user?.dayLog?.subjectTimes;
    if (dayLogTimes != null) merge(dayLogTimes);
    merge(loggedTimes);
    return SubjectTimeSnapshot(byId: byId, byTitle: byTitle);
  }

  static String _subjectKey(String title) =>
      title.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  static String _readableError(Object e) {
    final text = e.toString();
    if (text.startsWith('TimeoutException')) return 'request timed out';
    // 소셜 네이티브 인터셉터 미구현 플랫폼(현재 Windows/macOS)
    if (text.startsWith('MissingPluginException')) {
      return 'not supported on this platform yet';
    }
    if (text.startsWith('Exception: ')) return text.substring(11);
    return text;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _badgePoller?.cancel();
    api.close();
    super.dispose();
  }
}
