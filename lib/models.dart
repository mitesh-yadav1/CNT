import 'package:flutter/material.dart';

/// YPT API 응답 모델. 키 해독은 RE 스펙(key_dictionary) 기반.
/// 응답은 축약 키를 쓴다: s=success, jwt=토큰, ss=과목배열, dl=오늘로그, p=프로필.

int intValue(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? intOrNull(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

String stringValue(Object? value) => value?.toString() ?? '';

String? firstStringValue(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value != null) return stringValue(value);
  }
  return null;
}

int firstIntValue(Map<String, dynamic> json, List<String> keys,
    {int fallback = 0}) {
  for (final key in keys) {
    final value = intOrNull(json[key]);
    if (value != null) return value;
  }
  return fallback;
}

bool boolValue(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return fallback;
}

List<Map<String, dynamic>> mapListValue(Object? value) {
  final list = value is List ? value : const [];
  return list.whereType<Map<String, dynamic>>().toList();
}

SubjectTimeSnapshot subjectTimeSnapshotFromJson(
  Map<String, dynamic> json, {
  Map<int, String> titleByIndex = const {},
}) {
  final byId = <int, int>{};
  final byTitle = <String, int>{};

  void addEntries(Object? value) {
    for (final entry in mapListValue(value)) {
      final studyMs = _studyMsFromLog(entry);
      if (studyMs <= 0) continue;
      final id = _subjectIdFromLog(entry);
      final title = _subjectTitleFromLog(entry, titleByIndex);
      if (id != null && id > 0) byId[id] = (byId[id] ?? 0) + studyMs;
      if (title != null && title.trim().isNotEmpty) {
        byTitle[title] = (byTitle[title] ?? 0) + studyMs;
      }
    }
  }

  addEntries(json['ls']);
  addEntries(json['ss']);
  addEntries(json['ts']);
  return SubjectTimeSnapshot(byId: byId, byTitle: byTitle);
}

int? _subjectIdFromLog(Map<String, dynamic> json) {
  final direct = intOrNull(json['si']) ??
      intOrNull(json['sid']) ??
      intOrNull(json['subjectId']) ??
      intOrNull(json['subjectID']) ??
      intOrNull(json['id']);
  if (direct != null) return direct;
  final sb = json['sb'];
  return sb is String ? null : intOrNull(sb);
}

String? _subjectTitleFromLog(
  Map<String, dynamic> json,
  Map<int, String> titleByIndex,
) {
  final direct = firstStringValue(json, const [
    'subject',
    'subjectName',
    'subjectTitle',
    'title',
    'tt',
    't',
  ]);
  if (direct != null && direct.trim().isNotEmpty) return direct;
  final sb = json['sb'];
  if (sb is String && sb.trim().isNotEmpty) return sb;
  final index = intOrNull(json['sbi']) ??
      intOrNull(json['subjectIndex']) ??
      intOrNull(json['subjectBookIndex']) ??
      intOrNull(sb);
  if (index != null) return titleByIndex[index];
  return null;
}

int _studyMsFromLog(Map<String, dynamic> json) {
  final direct = firstIntValue(json, const [
    'sm',
    'studyMs',
    'studyMS',
    'studyTime',
    'todayStudyMs',
    'todayStudyMS',
    'todayStudyTime',
    'todayMs',
    'durationMs',
    'duration',
    'ms',
    'sd',
  ]);
  if (direct > 0) return direct;

  final start = firstIntValue(json, const [
    'startedAt',
    'startAt',
    'start',
    'st',
    'from',
  ]);
  final end = firstIntValue(json, const [
    'endedAt',
    'endAt',
    'end',
    'et',
    'to',
  ]);
  final elapsed = end - start;
  if (start > 0 && elapsed > 0 && elapsed <= 24 * 60 * 60 * 1000) {
    return elapsed;
  }
  return 0;
}

class Subject {
  final int id;
  final String title; // tt
  final int studyMs; // sm — 오늘 이 과목 공부 ms
  final int order; // or
  final int colorValue; // co — ARGB int
  final bool archived; // dl: 보관 여부로 추정(미확정). dl이 true일 때만 숨김 → 안전

  Subject({
    required this.id,
    required this.title,
    required this.studyMs,
    required this.order,
    required this.colorValue,
    required this.archived,
  });

  factory Subject.fromJson(Map<String, dynamic> j) => Subject(
        id: firstIntValue(j, const [
          'id',
          'sid',
          'subjectId',
          'subjectID',
          'si',
        ]),
        title: firstStringValue(j, const [
              'tt',
              't',
              'title',
              'subject',
              'subjectName',
              'subjectTitle',
            ]) ??
            '',
        studyMs: firstIntValue(j, const [
          'sm',
          'studyMs',
          'studyMS',
          'studyTime',
          'todayStudyMs',
          'todayStudyMS',
          'todayStudyTime',
          'todayMs',
          'totalStudyMs',
          'ms',
        ]),
        order: intValue(j['or']),
        colorValue: firstIntValue(j, const ['co', 'c'], fallback: 0xFF888888),
        archived: boolValue(j['dl']),
      );

  Color get color => Color(colorValue == 0 ? 0xFF888888 : colorValue);
}

class DayLog {
  final int studyMs; // sm
  final int restMs; // rm
  final int maxStudyMs; // mm
  final int addedMs; // ad
  final String date; // dt
  final SubjectTimeSnapshot subjectTimes;

  DayLog({
    required this.studyMs,
    required this.restMs,
    required this.maxStudyMs,
    required this.addedMs,
    required this.date,
    required this.subjectTimes,
  });

  factory DayLog.fromJson(Map<String, dynamic> j) => DayLog(
        studyMs: intValue(j['sm']),
        restMs: intValue(j['rm']),
        maxStudyMs: intValue(j['mm']),
        addedMs: intValue(j['ad']),
        date: stringValue(j['dt']),
        subjectTimes: subjectTimeSnapshotFromJson(j),
      );
}

class SubjectTimeSnapshot {
  final Map<int, int> byId;
  final Map<String, int> byTitle;

  const SubjectTimeSnapshot({
    this.byId = const {},
    this.byTitle = const {},
  });
}

/// 로그인/리로드 응답 묶음 (sign-in-jwt, reload/info 공통 구조)
class UserData {
  final String? jwt; // jwt (로그인 시에만)
  final String nickname; // n
  final String category; // ct (예: HS11)
  final String? email; // e
  final List<Subject> subjects; // ss
  final DayLog? dayLog; // dl
  final int categoryId; // ci
  final int countryId; // coid

  UserData({
    this.jwt,
    required this.nickname,
    required this.category,
    this.email,
    required this.subjects,
    this.dayLog,
    this.categoryId = 0,
    this.countryId = 0,
  });

  UserData withDayLog(DayLog? nextDayLog) => UserData(
        jwt: jwt,
        nickname: nickname,
        category: category,
        email: email,
        subjects: subjects,
        dayLog: nextDayLog,
        categoryId: categoryId,
        countryId: countryId,
      );

  factory UserData.fromJson(Map<String, dynamic> j) {
    final ssList = j['ss'] is List ? j['ss'] as List : const [];
    final subjects = ssList
        .whereType<Map<String, dynamic>>()
        .map(Subject.fromJson)
        .where((s) => !s.archived)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    DayLog? dl;
    if (j['dl'] is Map<String, dynamic>) dl = DayLog.fromJson(j['dl']);
    return UserData(
      jwt: j['jwt'] == null ? null : stringValue(j['jwt']),
      nickname: stringValue(j['n']),
      category: stringValue(j['ct']),
      email: j['e'] == null ? null : stringValue(j['e']),
      subjects: subjects,
      dayLog: dl,
      categoryId: intValue(j['ci']),
      countryId: intValue(j['coid']),
    );
  }
}

/// 카테고리 랭킹 멤버 (/logs/category/member/ranks 의 ms 항목)
class RankMember {
  final String nickname; // n
  final int userId; // ud
  final String category; // ct
  final int studyMs; // dl.sm, or sd
  final int studiconId; // si
  final bool studying; // dl.is
  final DateTime? activeStudyStartedAt; // dl.st

  RankMember({
    required this.nickname,
    required this.userId,
    required this.category,
    required this.studyMs,
    required this.studiconId,
    required this.studying,
    required this.activeStudyStartedAt,
  });

  int get currentStudyMs {
    if (!studying || activeStudyStartedAt == null) return studyMs;
    final elapsed = DateTime.now().difference(activeStudyStartedAt!);
    if (elapsed.isNegative) return studyMs;
    return studyMs + elapsed.inMilliseconds;
  }

  factory RankMember.fromJson(Map<String, dynamic> j) {
    final dl = j['dl'] is Map ? (j['dl'] as Map).cast<String, dynamic>() : null;
    final rawStart = dl?['st']?.toString();
    int sm = 0;
    if (dl != null) sm = intValue(dl['sm']);
    if (sm <= 0) sm = intValue(j['sd']);
    if (sm < 0) sm = 0;
    return RankMember(
      nickname: stringValue(j['n']),
      userId: intValue(j['ud']),
      category: stringValue(j['ct']),
      studyMs: sm,
      studiconId: intValue(j['si']),
      studying: boolValue(dl?['is']),
      activeStudyStartedAt:
          rawStart == null ? null : DateTime.tryParse(rawStart)?.toLocal(),
    );
  }
}

/// 스터디 그룹 (/group/list-new-2, /group/groups/v2, /group/list/search-2 의 gs 항목)
class Group {
  final int id; // id (멤버 API가 쓰는 groupID. gd는 별개 id이므로 쓰지 않음)
  final String title; // t
  final String category; // c
  final String owner; // on (방장 닉네임)
  final String slogan; // sn
  final int memberCount; // mc (정원)
  final int? joinedCount; // jc (현재 참여 인원)
  final bool hasPassword; // hp (비밀번호 여부)
  final bool isMember; // im
  final int waitingCount; // wc (승인 대기 인원)
  final int? goalHours; // gt / goalTime
  final int? attendancePct; // ar / at
  final int? studyTimeMs; // st / tsm / sm
  final String startedAt; // sa / ca / createdAt
  final bool isCam; // ic / isCam
  final bool promoted; // p / pr

  Group({
    required this.id,
    required this.title,
    required this.category,
    required this.owner,
    required this.slogan,
    required this.memberCount,
    this.joinedCount,
    this.hasPassword = false,
    this.isMember = false,
    this.waitingCount = 0,
    this.goalHours,
    this.attendancePct,
    this.studyTimeMs,
    this.startedAt = '',
    this.isCam = false,
    this.promoted = false,
  });

  factory Group.fromJson(Map<String, dynamic> j) => Group(
        id: intValue(j['id'] ?? j['gd']), // groupID = id (멤버 API가 쓰는 값)
        title: stringValue(j['t']),
        category: stringValue(j['c']),
        owner: stringValue(j['on']),
        slogan: stringValue(j['sn']),
        memberCount: intValue(j['mc']),
        joinedCount: intOrNull(j['jc']),
        hasPassword: boolValue(j['hp']),
        isMember: boolValue(j['im']),
        waitingCount: intValue(j['wc']),
        goalHours: intOrNull(j['gt'] ?? j['goalTime'] ?? j['g']),
        attendancePct: intOrNull(j['ar'] ?? j['at'] ?? j['attendance']),
        studyTimeMs: intOrNull(j['tsm'] ?? j['sm'] ?? j['studyTime']),
        startedAt: firstStringValue(
                j, const ['sa', 'ca', 'createdAt', 'created_at']) ??
            '',
        isCam: boolValue(j['ic'] ?? j['isCam']),
        promoted: boolValue(j['pr'] ?? j['promoted'] ?? j['p']),
      );
}

/// 그룹 가입 요구사항 (/logs/group/members/v2 의 gji 객체)
class GroupJoinRequirements {
  final bool usesApproval; // ua
  final List<String> questions; // qs (원문 키 보존 — groupQaList 전송 시 키로 사용)
  final String nicknameRule; // nr

  const GroupJoinRequirements({
    this.usesApproval = false,
    this.questions = const [],
    this.nicknameRule = '',
  });

  bool get hasRequirements =>
      usesApproval || questions.isNotEmpty || nicknameRule.trim().isNotEmpty;

  factory GroupJoinRequirements.fromJson(Map<String, dynamic> j) {
    final rawQs = j['qs'];
    final questions = rawQs is List
        ? rawQs
            .map((e) => e?.toString() ?? '')
            .where((s) => s.trim().isNotEmpty)
            .toList()
        : const <String>[];
    return GroupJoinRequirements(
      usesApproval: boolValue(j['ua']),
      questions: questions,
      nicknameRule: stringValue(j['nr']),
    );
  }
}

/// 그룹 가입 사전 정보 (/group/search-info/v2)
class GroupSearchInfo {
  final String notice; // nt
  final bool usesApplication; // ua (신청서 필요 여부)

  const GroupSearchInfo({
    this.notice = '',
    this.usesApplication = false,
  });

  factory GroupSearchInfo.fromJson(Map<String, dynamic> j) => GroupSearchInfo(
        notice: stringValue(j['nt']),
        usesApplication: boolValue(j['ua']),
      );
}

/// 사용자 알림 항목 (GET /user/notifications -> {s: true, ns: [...]})
class UserNotification {
  final String id;
  final String title;
  final String message;
  final String createdAt;

  const UserNotification({
    required this.id,
    this.title = '',
    required this.message,
    this.createdAt = '',
  });

  factory UserNotification.fromJson(Map<String, dynamic> j) {
    final rawId = firstStringValue(j, const [
      'id',
      'nid',
      'did',
      'notification_id',
      'notificationId',
    ]);
    final title = firstStringValue(j, const [
          'tt',
          'title',
          'gn',
          'groupName',
        ]) ??
        '';
    var msg = firstStringValue(j, const [
          'm',
          'msg',
          'message',
          'body',
          'content',
          't',
          'text',
        ]) ??
        '';
    final created = firstStringValue(j, const [
          'ca',
          'ct',
          'createdAt',
          'created_at',
          'dt',
          'ts',
        ]) ??
        '';
    if (msg.trim().isEmpty) {
      final fallbackParts = <String>[];
      for (final entry in j.entries) {
        final v = entry.value;
        if (v is String &&
            v.trim().isNotEmpty &&
            entry.key != 'id' &&
            entry.key != 'ca' &&
            entry.key != 'ct') {
          fallbackParts.add(v.trim());
        }
      }
      msg = fallbackParts.join(' · ');
    }
    final fallbackId = '${title}_${msg}_$created';
    return UserNotification(
      id: (rawId != null && rawId.isNotEmpty) ? rawId : fallbackId,
      title: title,
      message: msg,
      createdAt: created,
    );
  }
}

/// 국가 항목 (GET picf.tgclab.com/category/countries -> {s: true, cs: [...]})
class CountryOption {
  final int id; // id
  final String title; // t
  final String code; // c
  final String timezone; // tz

  const CountryOption({
    required this.id,
    required this.title,
    this.code = '',
    this.timezone = '',
  });

  factory CountryOption.fromJson(Map<String, dynamic> j) => CountryOption(
        id: intValue(j['id']),
        title: stringValue(j['t']),
        code: stringValue(j['c']),
        timezone: stringValue(j['tz']),
      );
}

/// 카테고리 항목 (GET picf.tgclab.com/category/category-by-country?country_id=22)
class CategoryOption {
  final int id; // id
  final String title; // tt
  final String shortTitle; // t
  final int order; // o
  final String section; // sc

  const CategoryOption({
    required this.id,
    required this.title,
    required this.shortTitle,
    required this.order,
    required this.section,
  });

  factory CategoryOption.fromJson(Map<String, dynamic> j) => CategoryOption(
        id: intValue(j['id']),
        title: stringValue(j['tt']).isNotEmpty
            ? stringValue(j['tt'])
            : stringValue(j['t']),
        shortTitle: stringValue(j['t']),
        order: intValue(j['o']),
        section: stringValue(j['sc']),
      );

  /// HTTP Toolkit 캡처로 검증된 Türkiye (country_id=22) 기본 카테고리 목록
  static const List<CategoryOption> verifiedTurkeyDefaults = [
    CategoryOption(
      id: 192,
      title: 'İlkokul 1–4',
      shortTitle: 'İlkokul',
      order: 1,
      section: 'Öğrenciler',
    ),
    CategoryOption(
      id: 772,
      title: 'Ortaokul 5–7',
      shortTitle: 'Ortaokul',
      order: 3,
      section: 'Öğrenciler',
    ),
    CategoryOption(
      id: 193,
      title: 'Ortaokul 8 – LGS',
      shortTitle: 'LGS',
      order: 4,
      section: 'Öğrenciler',
    ),
    CategoryOption(
      id: 194,
      title: 'Lise 9–12, mezun ve YKS',
      shortTitle: 'YKS',
      order: 11,
      section: 'Öğrenciler',
    ),
    CategoryOption(
      id: 195,
      title: 'Üniversite',
      shortTitle: 'Üniversite',
      order: 21,
      section: 'Üniversite',
    ),
    CategoryOption(
      id: 773,
      title: 'KPSS, ALES, DGS ve kamu sınavları',
      shortTitle: 'KPSS',
      order: 31,
      section: 'Meslek & Kamu Sınavları',
    ),
    CategoryOption(
      id: 774,
      title: 'Hakimlik, savcılık ve avukatlık',
      shortTitle: 'Hakimlik',
      order: 32,
      section: 'Meslek & Kamu Sınavları',
    ),
    CategoryOption(
      id: 775,
      title: 'TUS, DUS ve EUS uzmanlık sınavları',
      shortTitle: 'TUS/DUS/EUS',
      order: 33,
      section: 'Meslek & Kamu Sınavları',
    ),
    CategoryOption(
      id: 196,
      title: 'Yabancı dil, YDS, YÖKDİL ve IELTS',
      shortTitle: 'Yabancı dil',
      order: 55,
      section: 'Diğer',
    ),
    CategoryOption(
      id: 197,
      title: 'Diğer',
      shortTitle: 'Diğer',
      order: 56,
      section: 'Diğer',
    ),
  ];
}

/// 그룹 멤버 (/logs/group/members/v2 의 ms 항목)
class GroupMember {
  final int userId; // ud
  final int groupUserId; // gd
  final String nickname; // n
  final String category; // ct
  final int studyMs; // dl.sm — saved study time for today
  final bool studying; // dl.is — timer currently running
  final DateTime? activeStudyStartedAt; // dl.st
  final String studyDate; // dl.dt

  GroupMember({
    required this.userId,
    this.groupUserId = 0,
    required this.nickname,
    required this.category,
    required this.studyMs,
    required this.studying,
    required this.activeStudyStartedAt,
    this.studyDate = '',
  });

  int get currentStudyMs {
    if (!studying || activeStudyStartedAt == null) return studyMs;
    final elapsed = DateTime.now().difference(activeStudyStartedAt!);
    if (elapsed.isNegative) return studyMs;
    return studyMs + elapsed.inMilliseconds;
  }

  factory GroupMember.fromJson(Map<String, dynamic> j) {
    final dl = j['dl'] is Map ? (j['dl'] as Map).cast<String, dynamic>() : null;
    final rawStart = dl?['st']?.toString();
    return GroupMember(
      userId: intValue(j['ud']),
      groupUserId: intValue(j['gd']),
      nickname: stringValue(j['n']),
      category: stringValue(j['ct']),
      studyMs: intValue(dl?['sm']),
      studying: boolValue(dl?['is'] ?? j['im']),
      activeStudyStartedAt:
          rawStart == null ? null : DateTime.tryParse(rawStart)?.toLocal(),
      studyDate: stringValue(dl?['dt'] ?? dl?['dd']),
    );
  }
}

class MemberDialogInfo {
  final String statusMessage; // m
  final String joinedAt; // ja
  final DayLog? dayLog; // dl

  const MemberDialogInfo({
    this.statusMessage = '',
    this.joinedAt = '',
    this.dayLog,
  });

  factory MemberDialogInfo.fromJson(Map<String, dynamic> j) => MemberDialogInfo(
        statusMessage: stringValue(j['m']),
        joinedAt: stringValue(j['ja']),
        dayLog: j['dl'] is Map<String, dynamic>
            ? DayLog.fromJson(j['dl'] as Map<String, dynamic>)
            : null,
      );
}

class MemberDayRecord {
  final String date; // dt (YYYY-MM-DD)
  final int studyMs; // sm
  final int maxSessionMs; // mm
  final int addedMs; // ad
  final int restMs; // rm
  final SubjectTimeSnapshot subjectTimes; // ls

  const MemberDayRecord({
    required this.date,
    required this.studyMs,
    this.maxSessionMs = 0,
    this.addedMs = 0,
    this.restMs = 0,
    this.subjectTimes = const SubjectTimeSnapshot(),
  });

  factory MemberDayRecord.fromJson(Map<String, dynamic> j) => MemberDayRecord(
        date: stringValue(j['dt']),
        studyMs: intValue(j['sm']),
        maxSessionMs: intValue(j['mm']),
        addedMs: intValue(j['ad']),
        restMs: intValue(j['rm']),
        subjectTimes: subjectTimeSnapshotFromJson(j),
      );
}

class MemberRangeReport {
  final List<MemberDayRecord> days;
  final Map<String, int> subjectTotals;

  const MemberRangeReport({
    required this.days,
    required this.subjectTotals,
  });

  factory MemberRangeReport.fromJson(Map<String, dynamic> j) {
    final rawDays = j['ls'] is List ? j['ls'] as List : const [];
    final days = rawDays
        .whereType<Map>()
        .map((e) => MemberDayRecord.fromJson(e.cast<String, dynamic>()))
        .where((d) => d.date.isNotEmpty)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final subjectTotals = <String, int>{};
    final topSubjects = subjectTimeSnapshotFromJson(j);
    if (topSubjects.byTitle.isNotEmpty) {
      subjectTotals.addAll(topSubjects.byTitle);
    } else {
      for (final day in days) {
        for (final entry in day.subjectTimes.byTitle.entries) {
          subjectTotals[entry.key] =
              (subjectTotals[entry.key] ?? 0) + entry.value;
        }
      }
    }
    return MemberRangeReport(days: days, subjectTotals: subjectTotals);
  }
}

/// Group chat message. The official response uses compact and versioned keys,
/// so accept the common aliases seen in the app payloads.
class GroupMessage {
  final String id;
  final String sender;
  final int senderUserId;
  final String category;
  final String text;
  final String time;
  final String image;
  final String thumbnail;
  final bool deleted;
  final Map<String, List<int>> reactions;
  final Map<String, dynamic>? parentPayload;
  final GroupMessage? replyTo;

  const GroupMessage({
    required this.id,
    required this.sender,
    this.senderUserId = 0,
    this.category = '',
    required this.text,
    required this.time,
    this.image = '',
    this.thumbnail = '',
    this.deleted = false,
    this.reactions = const {},
    this.parentPayload,
    this.replyTo,
  });

  Map<String, dynamic> toReplyParent() => parentPayload ?? const {};

  DateTime? get sentAt {
    final parsed = DateTime.tryParse(time);
    if (parsed != null) return parsed;
    final idTimestamp = int.tryParse(id.split('_').last);
    if (idTimestamp == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      idTimestamp > 1000000000000 ? idTimestamp : idTimestamp * 1000,
      isUtc: true,
    );
  }

  factory GroupMessage.fromJson(Map<String, dynamic> json) {
    String firstText(List<String> keys, [String fallback = '']) {
      for (final key in keys) {
        final value = json[key];
        if (value != null && value.toString().isNotEmpty) {
          return value.toString();
        }
      }
      return fallback;
    }

    Map<String, List<int>> parseReactions(dynamic raw) {
      if (raw is! Map) return const {};
      final parsed = <String, List<int>>{};
      for (final entry in raw.entries) {
        final emoji = entry.key.toString();
        final rawUsers = entry.value;
        final users = rawUsers is List
            ? rawUsers.map(intValue).where((id) => id > 0).toList()
            : <int>[];
        if (emoji.isNotEmpty && users.isNotEmpty) parsed[emoji] = users;
      }
      return parsed;
    }

    final rawParent = json['p'] ?? json['parent'];
    final parentPayload =
        rawParent is Map ? rawParent.cast<String, dynamic>() : null;
    final rawReactions = json['r'] ?? json['reactions'];
    final rawTimestamp = json['ts'] ?? json['created_at'] ?? json['createdAt'];
    final rawCreatedAt = json['createdAt'];
    String? createdAt;
    if (rawCreatedAt != null) {
      createdAt = rawCreatedAt.toString();
    } else if (rawTimestamp is num) {
      createdAt = DateTime.fromMillisecondsSinceEpoch(
        (rawTimestamp * 1000).round(),
        isUtc: true,
      ).toLocal().toIso8601String();
    }

    Map<String, String> replyReactions() {
      final inverted = <String, String>{};
      for (final entry in parseReactions(rawReactions).entries) {
        for (final userId in entry.value) {
          inverted['$userId'] = entry.key;
        }
      }
      return inverted;
    }

    final id = firstText(
      ['did', 'id', 'message_id', 'messageId', 'mid', 'documentID'],
    );
    final sender = firstText(
      ['nn', 'n', 'nickname', 'name', 'user_name'],
      'Member',
    );
    final senderUserId = intValue(
      json['uid'] ?? json['userID'] ?? json['user_id'] ?? json['ud'],
    );
    final category = firstText(['cat', 'ct', 'category']);
    final text = firstText(['msg', 'm', 'message', 'text', 'content']);
    final messageTime = _messageTime(json);
    final reactions = parseReactions(rawReactions);
    final replyPayload = {
      'nickname': sender,
      'userID': senderUserId,
      'message': text,
      'category': category,
      'createdAt': createdAt,
      'isDelete': boolValue(json['idel'] ?? json['isDelete']),
      'documentID': id,
      'reactions': replyReactions(),
    };
    final parent = parentPayload == null || parentPayload.isEmpty
        ? null
        : GroupMessage.fromJson(parentPayload);

    return GroupMessage(
      id: id,
      sender: sender,
      senderUserId: senderUserId,
      category: category,
      text: text,
      time: messageTime,
      image: firstText(['img', 'image', 'image_url', 'imageUrl']),
      thumbnail: firstText(['th', 'thumbnail', 'thumb', 'thumbnail_url']),
      deleted: boolValue(json['idel'] ?? json['isDelete']),
      reactions: reactions,
      parentPayload: replyPayload,
      replyTo: parent,
    );
  }

  static String _messageTime(Map<String, dynamic> json) {
    final raw = json['ts'] ??
        json['created_at'] ??
        json['createdAt'] ??
        json['date'] ??
        json['time'];
    if (raw is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        (raw * 1000).round(),
        isUtc: true,
      ).toLocal().toString();
    }
    return raw?.toString() ?? '';
  }
}

/// 로그인 결과
sealed class SignInResult {}

class SignInOk extends SignInResult {
  final UserData data;
  SignInOk(this.data);
}

class SignInError extends SignInResult {
  final String code; // c — 113=계정/비번오류 등
  SignInError(this.code);
}

/// Individual study session extracted from `/logs/day` (`ls`/`ts`) when timestamps exist.
class DaySessionLog {
  final String subjectTitle;
  final int durationMs;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int? colorValue;
  final bool isManual;

  const DaySessionLog({
    required this.subjectTitle,
    required this.durationMs,
    this.startedAt,
    this.endedAt,
    this.colorValue,
    this.isManual = false,
  });
}

/// Local persisted countdown item (e.g. "JEE Mains", target date, Main pill badge).
class CountdownItem {
  final String id;
  final String title;
  final DateTime targetDate;
  final bool isMain;

  const CountdownItem({
    required this.id,
    required this.title,
    required this.targetDate,
    this.isMain = false,
  });

  int daysRemaining([DateTime? now]) {
    final base = now ?? DateTime.now();
    final today = DateTime(base.year, base.month, base.day);
    final target = DateTime(targetDate.year, targetDate.month, targetDate.day);
    return target.difference(today).inDays;
  }

  String dLabel([DateTime? now]) {
    final diff = daysRemaining(now);
    if (diff == 0) return 'D-Day';
    if (diff > 0) return 'D-$diff';
    return 'D+${-diff}';
  }

  CountdownItem copyWith({
    String? title,
    DateTime? targetDate,
    bool? isMain,
  }) =>
      CountdownItem(
        id: id,
        title: title ?? this.title,
        targetDate: targetDate ?? this.targetDate,
        isMain: isMain ?? this.isMain,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetDate': targetDate.toIso8601String(),
        'isMain': isMain,
      };

  factory CountdownItem.fromJson(Map<String, dynamic> j) => CountdownItem(
        id: stringValue(j['id']),
        title: stringValue(j['title']),
        targetDate:
            DateTime.tryParse(stringValue(j['targetDate'])) ?? DateTime.now(),
        isMain: boolValue(j['isMain']),
      );
}

/// Local persisted To-Do item for the YPT Android To-Do tab.
class TodoItem {
  final String id;
  final String title;
  final String category;
  final DateTime? dueDate;
  final bool done;

  const TodoItem({
    required this.id,
    required this.title,
    this.category = '',
    this.dueDate,
    this.done = false,
  });

  bool isOverdue([DateTime? now]) {
    if (done || dueDate == null) return false;
    final base = now ?? DateTime.now();
    final today = DateTime(base.year, base.month, base.day);
    final due = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    return due.isBefore(today);
  }

  TodoItem copyWith({
    String? title,
    String? category,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? done,
  }) =>
      TodoItem(
        id: id,
        title: title ?? this.title,
        category: category ?? this.category,
        dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
        done: done ?? this.done,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'dueDate': dueDate?.toIso8601String(),
        'done': done,
      };

  factory TodoItem.fromJson(Map<String, dynamic> j) => TodoItem(
        id: stringValue(j['id']),
        title: stringValue(j['title']),
        category: stringValue(j['category']),
        dueDate: j['dueDate'] == null
            ? null
            : DateTime.tryParse(stringValue(j['dueDate'])),
        done: boolValue(j['done']),
      );
}
