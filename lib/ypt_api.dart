import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'models.dart';
import 'social_auth.dart';

/// YPT API 클라이언트. RE 스펙(YPT_API_SPEC_FINAL.md) 기반.
/// base=https://pi.tgclab.com, 인증=Authorization: JWT <token>.
class YptApi {
  static const String base = 'https://pi.tgclab.com';
  static const String rankHost = 'picf.tgclab.com';
  static const Duration requestTimeout = Duration(seconds: 15);

  // 실제 앱과 동일하게 보이도록 — 안드로이드 기기 모델 + dart:io UA.
  // (실제 앱은 Build.MODEL 과 Dart/<버전> (dart:io) 를 보낸다.)
  static const String deviceModel = 'SM-S921N'; // Galaxy S24 (흔한 한국 모델)
  static const String userAgent = 'Dart/3.11 (dart:io)';
  static const int appVersion = 810138;

  final http.Client _client;
  String? jwt;

  int? get _jwtUserId {
    final token = jwt;
    if (token == null) return null;
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map) return null;
      return intValue(
          payload['user_id'] ?? payload['userID'] ?? payload['uid']);
    } catch (_) {
      return null;
    }
  }

  int? get currentUserId => _jwtUserId;

  YptApi({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> _headers({bool auth = true}) => {
        'Content-Type': 'application/json',
        'Accept-Encoding': 'gzip',
        'User-Agent': userAgent, // 실제 앱과 동일 (Dart/3.11 dart:io)
        if (auth && jwt != null) 'authorization': 'JWT $jwt',
      };

  Uri _u(String path) => Uri.parse('$base$path');

  Future<http.Response> _get(String path) =>
      _client.get(_u(path), headers: _headers()).timeout(requestTimeout);

  Future<http.Response> _getAtHost(
    String host,
    String path, {
    Map<String, String>? queryParameters,
  }) =>
      _client
          .get(Uri.https(host, path, queryParameters), headers: _headers())
          .timeout(requestTimeout);

  Future<http.Response> _post(
    String path,
    Map<String, Object?> body, {
    bool auth = true,
  }) =>
      _client
          .post(_u(path), headers: _headers(auth: auth), body: jsonEncode(body))
          .timeout(requestTimeout);

  Map<String, dynamic> _decodeObject(http.Response r) {
    final decoded = jsonDecode(utf8.decode(r.bodyBytes));
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.cast<String, dynamic>();
    throw const FormatException('Expected a JSON object response.');
  }

  void _ensureOk(http.Response r, String endpoint) {
    if (r.statusCode != 200) {
      throw YptApiException('$endpoint HTTP ${r.statusCode}');
    }
  }

  void close() {
    _client.close();
  }

  /// POST /user/sign-in-jwt — 이메일 로그인. 성공 시 jwt 저장.
  Future<SignInResult> signIn(String email, String password) async {
    final r = await _post(
        '/user/sign-in-jwt',
        {
          'email': email,
          'password': password,
          'loginProvider': 'Email',
          'new': true,
          'getx': true,
          'language': 'en',
        },
        auth: false);
    if (r.statusCode != 200) return SignInError('http_${r.statusCode}');
    final j = _decodeObject(r);
    if (j['s'] == true) {
      final token = j['jwt']?.toString();
      if (token == null || token.isEmpty) return SignInError('missing_jwt');
      jwt = token;
      return SignInOk(UserData.fromJson(j));
    }
    return SignInError(j['c']?.toString() ?? 'unknown');
  }

  /// POST /user/v2/send-signup-code — 이메일 가입 인증코드 발송.
  Future<void> sendSignupCode(String email, {String language = 'en'}) async {
    final r = await _post(
      '/user/v2/send-signup-code',
      {
        'email': email,
        'language': language,
      },
      auth: false,
    );
    _ensureOk(r, 'user/v2/send-signup-code');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'send_signup_code_failed');
    }
  }

  /// POST /user/v2/verify-code — 이메일 가입 인증코드 확인.
  Future<void> verifySignupCode(String email, String code) async {
    final r = await _post(
      '/user/v2/verify-code',
      {
        'email': email,
        'code': code,
      },
      auth: false,
    );
    _ensureOk(r, 'user/v2/verify-code');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'verify_code_failed');
    }
  }

  /// POST /user/v2/create-email-account — 이메일 + 비밀번호 계정 생성. 성공 시 jwt 저장.
  Future<SignInResult> createEmailAccount({
    required String email,
    required String password,
    required String code,
    String language = 'en',
  }) async {
    final r = await _post(
      '/user/v2/create-email-account',
      {
        'email': email,
        'password': password,
        'code': code,
        'loginProvider': 'Email',
        'language': language,
        'version': appVersion,
      },
      auth: false,
    );
    if (r.statusCode != 200) return SignInError('http_${r.statusCode}');
    final j = _decodeObject(r);
    if (j['s'] == true) {
      final token = j['jwt']?.toString();
      if (token == null || token.isEmpty) return SignInError('missing_jwt');
      jwt = token;
      return SignInOk(UserData.fromJson(j));
    }
    return SignInError(j['c']?.toString() ?? 'unknown');
  }

  /// POST /user/v2/send-password-reset-code — 비밀번호 재설정 인증코드 발송.
  Future<void> sendPasswordResetCode(
    String email, {
    String language = 'en',
  }) async {
    final r = await _post(
      '/user/v2/send-password-reset-code',
      {
        'email': email,
        'language': language,
      },
      auth: false,
    );
    _ensureOk(r, 'user/v2/send-password-reset-code');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(
          j['c']?.toString() ?? 'send_password_reset_code_failed');
    }
  }

  /// POST /user/v2/reset-password — 인증코드로 새 비밀번호 확정. 성공 시 새 jwt 반환.
  Future<SignInResult> resetPassword({
    required String email,
    required String password,
    required String code,
  }) async {
    final r = await _post(
      '/user/v2/reset-password',
      {
        'email': email,
        'password': password,
        'code': code,
      },
      auth: false,
    );
    if (r.statusCode != 200) return SignInError('http_${r.statusCode}');
    final j = _decodeObject(r);
    if (j['s'] == true) {
      final token = j['jwt']?.toString();
      if (token == null || token.isEmpty) return SignInError('missing_jwt');
      jwt = token;
      return SignInOk(UserData.fromJson(j));
    }
    return SignInError(j['c']?.toString() ?? 'unknown');
  }

  /// GET /user/unregister — 계정 영구 탈퇴 ({s: true, m: "..."}).
  Future<void> unregisterAccount() async {
    final r = await _get('/user/unregister');
    _ensureOk(r, 'user/unregister');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'unregister_failed');
    }
  }

  /// POST /user/nickname/change — 닉네임 설정/변경 (최대 60 UTF-8 바이트).
  Future<void> changeNickname(String nickname) async {
    final r = await _post('/user/nickname/change', {'nickname': nickname});
    _ensureOk(r, 'user/nickname/change');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'nickname_change_failed');
    }
  }

  /// GET picf.tgclab.com/category/countries — 국가 목록 조회.
  Future<List<CountryOption>> fetchCountries() async {
    final r = await _getAtHost(rankHost, '/category/countries');
    _ensureOk(r, 'category/countries');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'countries_failed');
    }
    final cs = j['cs'] is List ? j['cs'] as List : const [];
    return cs
        .whereType<Map<String, dynamic>>()
        .map(CountryOption.fromJson)
        .where((c) => c.id > 0 && c.title.isNotEmpty)
        .toList();
  }

  /// GET picf.tgclab.com/category/category-by-country?country_id= — 국가별 카테고리 목록 조회.
  Future<List<CategoryOption>> fetchCategoriesByCountry(int countryId) async {
    final r = await _getAtHost(
      rankHost,
      '/category/category-by-country',
      queryParameters: {'country_id': '$countryId'},
    );
    _ensureOk(r, 'category/category-by-country');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'categories_failed');
    }
    final cs = j['cs'] is List ? j['cs'] as List : const [];
    return cs
        .whereType<Map<String, dynamic>>()
        .map(CategoryOption.fromJson)
        .where((c) => c.id > 0 && c.title.isNotEmpty)
        .toList();
  }

  /// POST /category/category-by-country — 카테고리 확정 (24시간 재변경 불가).
  Future<void> selectCategoryByCountry(int categoryId) async {
    final r = await _post('/category/category-by-country', {
      'category_id': categoryId,
    });
    _ensureOk(r, 'category/category-by-country');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'select_category_failed');
    }
  }

  /// POST /user/social/sign-up-jwt — 소셜 로그인/가입(멱등). 성공 시 jwt 저장.
  /// 실제 앱과 동일 바디: {accessToken, providerId, email, loginProvider, new, getx, version}.
  /// providerId가 신규면 가입, 기존이면 그 계정으로 로그인 (RE: spec/SOCIAL_LOGIN.md).
  Future<SignInResult> socialSignIn(SocialCredential cred) async {
    final r = await _post(
        '/user/social/sign-up-jwt',
        {
          'accessToken': cred.accessToken,
          'providerId': cred.providerId,
          'email': cred.email,
          'loginProvider': cred.loginProvider,
          'new': true,
          'getx': true,
          'version': 810046,
        },
        auth: false);
    if (r.statusCode != 200) return SignInError('http_${r.statusCode}');
    final j = _decodeObject(r);
    if (j['s'] == true) {
      final token = j['jwt']?.toString();
      if (token == null || token.isEmpty) return SignInError('missing_jwt');
      jwt = token;
      return SignInOk(UserData.fromJson(j));
    }
    return SignInError(j['c']?.toString() ?? 'unknown');
  }

  /// POST /user/v2/reload/info — 프로필/과목/오늘로그 갱신.
  /// 실제 앱과 동일: cd 값을 전부 null로 보내야 전체 데이터(ss 등)를 받는다.
  /// (오래된 타임스탬프를 보내면 델타만 와서 과목이 빠짐 — 캡처로 확인)
  Future<UserData> reloadInfo() async {
    final r = await _post('/user/v2/reload/info', {
      'pv': 0,
      'cd': {
        'su': null,
        'sbu': null,
        'cu': null,
        'eu': null,
        'du': null,
        'tu': null,
      },
    });
    _ensureOk(r, 'reload/info');
    return UserData.fromJson(_decodeObject(r));
  }

  /// GET /logs/my-category-rank — 내 카테고리 등수. 응답 {s, mr}.
  Future<int?> myCategoryRank(int categoryId, int countryId) async {
    final r = await _get(
        '/logs/my-category-rank?category_id=$categoryId&country_id=$countryId');
    _ensureOk(r, 'logs/my-category-rank');
    final j = _decodeObject(r);
    if (j['s'] == true) return intOrNull(j['mr']);
    return null;
  }

  /// GET picf.tgclab.com/logs/category/member/ranks — YPT 랭킹 페이지.
  /// `categoryId=0` and `groupId=0` request the country-wide ranking.
  /// Captured response: {s, ms:[{gd,ud,ct,n,g,si,sd,dl}], sc,tc,ic}.
  Future<List<RankMember>> categoryRanks(int categoryId, int countryId,
      {String type = 'day',
      int page = 1,
      int groupId = 0,
      bool isCam = false,
      required String date}) async {
    final r = await _getAtHost(
      rankHost,
      '/logs/category/member/ranks',
      queryParameters: {
        'type': type,
        'countryID': '$countryId',
        'categoryID': '$categoryId',
        'groupID': '$groupId',
        'isCam': '$isCam',
        'date': date,
        'page': '$page',
      },
    );
    _ensureOk(r, 'logs/category/member/ranks');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'category_ranks_failed');
    }
    final ms = j['ms'] is List ? j['ms'] as List : const [];
    return ms
        .whereType<Map<String, dynamic>>()
        .map(RankMember.fromJson)
        .toList();
  }

  /// GET /logs/day?date= — 오늘 과목별 공부시간 (dayLog.ls).
  /// API 버전에 따라 과목 식별자가 제목 또는 id 계열 키로 내려올 수 있다.
  Future<SubjectTimeSnapshot> dayLogSubjects(
    String date, {
    int? memberId,
  }) async {
    final query = memberId != null && memberId > 0
        ? '/logs/day?date=$date&memberID=$memberId'
        : '/logs/day?date=$date';
    final r = await _get(query);
    _ensureOk(r, 'logs/day');
    final j = _decodeObject(r);
    final dl = j['dl'];
    final subjectBooks = mapListValue(j['sbs']);
    final titleByIndex = <int, String>{};
    for (var i = 0; i < subjectBooks.length; i++) {
      final title = firstStringValue(subjectBooks[i], const ['t', 'title']);
      if (title != null && title.trim().isNotEmpty) titleByIndex[i] = title;
    }

    final byId = <int, int>{};
    final byTitle = <String, int>{};

    void merge(SubjectTimeSnapshot snapshot) {
      for (final entry in snapshot.byId.entries) {
        byId[entry.key] = (byId[entry.key] ?? 0) + entry.value;
      }
      for (final entry in snapshot.byTitle.entries) {
        byTitle[entry.key] = (byTitle[entry.key] ?? 0) + entry.value;
      }
    }

    if (dl is Map<String, dynamic>) {
      merge(subjectTimeSnapshotFromJson(dl, titleByIndex: titleByIndex));
    }
    merge(subjectTimeSnapshotFromJson(j, titleByIndex: titleByIndex));
    return SubjectTimeSnapshot(byId: byId, byTitle: byTitle);
  }

  /// GET /logs/day?date= — extracts individual timestamped study sessions when available.
  Future<List<DaySessionLog>> dayLogSessions(
    String date, {
    int? memberId,
  }) async {
    final query = memberId != null && memberId > 0
        ? '/logs/day?date=$date&memberID=$memberId'
        : '/logs/day?date=$date';
    final r = await _get(query);
    _ensureOk(r, 'logs/day');
    final j = _decodeObject(r);
    final dl = j['dl'];
    final subjectBooks = mapListValue(j['sbs']);
    final titleByIndex = <int, String>{};
    for (var i = 0; i < subjectBooks.length; i++) {
      final title = firstStringValue(subjectBooks[i], const ['t', 'title']);
      if (title != null && title.trim().isNotEmpty) titleByIndex[i] = title;
    }

    DateTime? parseTime(Object? raw) {
      if (raw == null) return null;
      if (raw is int) {
        if (raw <= 0) return null;
        return DateTime.fromMillisecondsSinceEpoch(
          raw > 1000000000000 ? raw : raw * 1000,
          isUtc: true,
        ).toLocal();
      }
      if (raw is num) {
        final v = raw.toInt();
        if (v <= 0) return null;
        return DateTime.fromMillisecondsSinceEpoch(
          v > 1000000000000 ? v : v * 1000,
          isUtc: true,
        ).toLocal();
      }
      final s = raw.toString().trim();
      if (s.isEmpty) return null;
      final asInt = int.tryParse(s);
      if (asInt != null && asInt > 100000000) {
        return DateTime.fromMillisecondsSinceEpoch(
          asInt > 1000000000000 ? asInt : asInt * 1000,
          isUtc: true,
        ).toLocal();
      }
      return DateTime.tryParse(s)?.toLocal();
    }

    final sessions = <DaySessionLog>[];
    void parseList(Object? rawList) {
      for (final entry in mapListValue(rawList)) {
        final directTitle = firstStringValue(entry, const [
          'subject',
          'subjectName',
          'subjectTitle',
          'title',
          'tt',
          't',
        ]);
        final sb = entry['sb'];
        String title = directTitle ?? '';
        if (title.isEmpty && sb is String) title = sb;
        if (title.isEmpty) {
          final idx = intOrNull(entry['sbi']) ??
              intOrNull(entry['subjectIndex']) ??
              intOrNull(sb);
          if (idx != null) title = titleByIndex[idx] ?? '';
        }
        final started = parseTime(
          entry['startedAt'] ??
              entry['startAt'] ??
              entry['start'] ??
              entry['st'] ??
              entry['from'],
        );
        final ended = parseTime(
          entry['endedAt'] ??
              entry['endAt'] ??
              entry['end'] ??
              entry['et'] ??
              entry['to'],
        );
        var dur = firstIntValue(entry, const [
          'sm',
          'studyMs',
          'studyTime',
          'durationMs',
          'duration',
          'ms',
          'sd',
        ]);
        if (dur <= 0 && started != null && ended != null) {
          final diff = ended.difference(started).inMilliseconds;
          if (diff > 0 && diff <= 24 * 60 * 60 * 1000) dur = diff;
        }
        if (dur <= 0 && started == null) continue;
        final colorVal = intOrNull(entry['co'] ?? entry['c']);
        final isManual = boolValue(entry['ad'] ?? entry['isManual'] ?? entry['mn']);
        sessions.add(DaySessionLog(
          subjectTitle: title.isEmpty ? 'Study' : title,
          durationMs: dur,
          startedAt: started,
          endedAt: ended ??
              (started != null && dur > 0
                  ? started.add(Duration(milliseconds: dur))
                  : null),
          colorValue: colorVal,
          isManual: isManual,
        ));
      }
    }

    if (dl is Map<String, dynamic>) {
      parseList(dl['ts']);
      parseList(dl['ls']);
    }
    if (sessions.isEmpty) {
      parseList(j['ts']);
      parseList(j['ls']);
    }
    sessions.sort((a, b) {
      if (a.startedAt == null && b.startedAt == null) return 0;
      if (a.startedAt == null) return 1;
      if (b.startedAt == null) return -1;
      return a.startedAt!.compareTo(b.startedAt!);
    });
    return sessions;
  }

  /// GET /group/list-new-2 — 둘러보기(신규) 그룹 목록. 응답 {s, gs:[...]}.
  Future<List<Group>> browseGroups(int countryId, {int page = 1}) async {
    final r = await _get(
        '/group/list-new-2?category_id=0&order_type=promotedAt&only_available=false&only_open=false&only_cam=false&page=$page&country_id=$countryId&p=true');
    _ensureOk(r, 'group/list-new-2');
    final j = _decodeObject(r);
    final gs = j['gs'] is List ? j['gs'] as List : const [];
    return gs.whereType<Map<String, dynamic>>().map(Group.fromJson).toList();
  }

  /// GET /group/list-time-2R — groups ordered by recent study activity.
  Future<List<Group>> activeGroups(int countryId, {int page = 1}) async {
    final r = await _get(
        '/group/list-time-2R?category_id=0&order_type=studyTime&only_available=false&only_open=false&only_cam=false&page=$page&country_id=$countryId&p=true');
    _ensureOk(r, 'group/list-time-2R');
    final j = _decodeObject(r);
    final gs = j['gs'] is List ? j['gs'] as List : const [];
    return gs.whereType<Map<String, dynamic>>().map(Group.fromJson).toList();
  }

  /// GET /group/groups/v2 — 내가 속한 그룹. 응답 {s, gs, ms, cs, ps} 4개 배열에 분산.
  Future<List<Group>> myGroups() async {
    final r = await _get('/group/groups/v2');
    _ensureOk(r, 'group/groups/v2');
    final j = _decodeObject(r);
    final out = <Group>[];
    final seen = <int>{};
    for (final key in ['gs', 'ms', 'cs', 'ps']) {
      final list = j[key] is List ? j[key] as List : const [];
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final g = Group.fromJson(item);
        if (g.title.isNotEmpty && seen.add(g.id)) out.add(g);
      }
    }
    return out;
  }

  /// GET /logs/group/members/v2 — 그룹 멤버(공부 현황). 응답 {s, ms:[...], gji:{ua,qs,nr}}.
  Future<List<GroupMember>> groupMembers(
    int groupId,
    int countryId, {
    bool isLooking = true,
  }) async {
    final effectiveCountryId = countryId > 0 ? countryId : 22;
    final r = await _get(
        '/logs/group/members/v2?groupID=$groupId&countryID=$effectiveCountryId&isLooking=$isLooking&version=$appVersion');
    _ensureOk(r, 'logs/group/members/v2');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'group_members_failed');
    }
    final ms = j['ms'] is List ? j['ms'] as List : const [];
    return ms
        .whereType<Map>()
        .map((e) => GroupMember.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  /// GET /logs/group/members/v2 -> gji 객체 조회 (승인제 여부 ua, 동적 질문 qs, 닉네임 규칙 nr).
  Future<GroupJoinRequirements> fetchGroupJoinRequirements(
    int groupId,
    int countryId,
  ) async {
    try {
      final r = await _get(
        '/logs/group/members/v2?groupID=$groupId&countryID=$countryId&isLooking=true&version=$appVersion',
      );
      if (r.statusCode == 200) {
        final j = _decodeObject(r);
        if (j['gji'] is Map) {
          return GroupJoinRequirements.fromJson(
            (j['gji'] as Map).cast<String, dynamic>(),
          );
        }
      }
    } catch (_) {}

    try {
      final info = await groupSearchInfo(groupId);
      return GroupJoinRequirements(usesApproval: info.usesApplication);
    } catch (_) {
      return const GroupJoinRequirements();
    }
  }

  /// GET /logs/group/member/dialog/v3 — member daily summary + status message.
  Future<MemberDialogInfo> groupMemberDialog({
    required int memberId,
    required String date,
    required int groupUserId,
    required int groupId,
  }) async {
    final r = await _get(
      '/logs/group/member/dialog/v3?memberID=$memberId&date=$date&groupUserID=$groupUserId&groupID=$groupId&type=day&from=group',
    );
    _ensureOk(r, 'logs/group/member/dialog/v3');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'member_dialog_failed');
    }
    return MemberDialogInfo.fromJson(j);
  }

  /// POST /logs/range/days — member daily history over a date range.
  Future<MemberRangeReport> memberRangeDays({
    required int memberId,
    required String startDate,
    required String endDate,
    bool isMember = true,
  }) async {
    final r = await _post('/logs/range/days', {
      'id': memberId,
      'isMember': isMember,
      'startDate': startDate,
      'endDate': endDate,
    });
    _ensureOk(r, 'logs/range/days');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'member_range_failed');
    }
    return MemberRangeReport.fromJson(j);
  }

  /// POST /group/list/search-2 — search groups by keyword.
  Future<List<Group>> searchGroups(String query, {int page = 1}) async {
    final r = await _post('/group/list/search-2', {
      'search': query,
      'page': page,
      'p': true,
    });
    _ensureOk(r, 'group/list/search-2');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'group_search_failed');
    }
    final gs = j['gs'] is List ? j['gs'] as List : const [];
    return gs.whereType<Map<String, dynamic>>().map(Group.fromJson).toList();
  }

  /// GET /group/groups/chat-badges — unread group chat counts.
  Future<Map<int, int>> groupChatBadges() async {
    final r = await _get('/group/groups/chat-badges');
    _ensureOk(r, 'group/groups/chat-badges');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'chat_badges_failed');
    }
    final badges = j['badges'] is List ? j['badges'] as List : const [];
    final counts = <int, int>{};
    for (final item in badges.whereType<Map>()) {
      final groupId = intValue(item['groupId']);
      final unread = intValue(item['unreadCount']);
      if (groupId > 0) counts[groupId] = unread;
    }
    return counts;
  }

  /// GET /user/notifications — user notifications list ({s: true, ns: [...]}).
  Future<List<UserNotification>> userNotifications() async {
    final r = await _get('/user/notifications');
    _ensureOk(r, 'user/notifications');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'notifications_failed');
    }
    final ns = j['ns'] is List ? j['ns'] as List : const [];
    return ns
        .whereType<Map>()
        .map((item) => UserNotification.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  /// POST /group/check-password — verify password for a password-protected group.
  Future<void> checkGroupPassword(int groupId, String password) async {
    final r = await _post('/group/check-password', {
      'id': groupId,
      'password': password,
    });
    _ensureOk(r, 'group/check-password');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'invalid_group_password');
    }
  }

  /// GET /group/search-info/v2 — check group join metadata (e.g. ua = usesApplication).
  Future<GroupSearchInfo> groupSearchInfo(int groupId, {DateTime? date}) async {
    final stamp = (date ?? DateTime.now()).toIso8601String();
    final r = await _get(
      '/group/search-info/v2?groupID=$groupId&date=${Uri.encodeQueryComponent(stamp)}',
    );
    _ensureOk(r, 'group/search-info/v2');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'group_search_info_failed');
    }
    return GroupSearchInfo.fromJson(j);
  }

  /// POST /group/join/v2 — join a public, password-protected, or approval-based group.
  Future<Group?> joinGroup(
    int groupId, {
    required String nickname,
    String? password,
    List<Map<String, String>>? groupQaList,
  }) async {
    final r = await _post('/group/join/v2', {
      'id': groupId,
      'release': true,
      'canCam': true,
      'studiconID': null,
      'nickname': nickname,
      'p': true,
      'profileId': 'account',
      if (password != null && password.isNotEmpty) 'password': password,
      if (groupQaList != null && groupQaList.isNotEmpty)
        'groupQaList': groupQaList,
    });
    _ensureOk(r, 'group/join/v2');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'group_join_failed');
    }
    if (j['g'] is Map<String, dynamic>) {
      return Group.fromJson(j['g'] as Map<String, dynamic>);
    }
    return null;
  }

  /// POST /group/make/title/validate — validate group name availability.
  Future<void> validateGroupTitle(String title) async {
    final r = await _post('/group/make/title/validate', {'title': title});
    _ensureOk(r, 'group/make/title/validate');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'group_title_taken');
    }
  }

  /// POST /group/make/v2 — create a new study group.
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
    final r = await _post('/group/make/v2', {
      'title': title,
      'categoryId': categoryId,
      'notice': notice,
      'goalTime': goalTime,
      'password': password,
      'maxMemberCount': maxMemberCount,
      'inviteLink': 'link',
      'new': true,
      'isCam': false,
      'profileId': 'account',
      'questions': useApproval ? questions : const <String>[],
      'nicknameRule': useApproval ? nicknameRule : '',
      'useApproval': useApproval,
    });
    _ensureOk(r, 'group/make/v2');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'group_create_failed');
    }
    if (j['g'] is Map) {
      return Group.fromJson((j['g'] as Map).cast<String, dynamic>());
    }
    throw const YptApiException('group_create_missing_group');
  }

  /// POST /group/leave + POST /chat/group/leave — leave a group and its chat.
  Future<void> leaveGroup(int groupId) async {
    final r = await _post('/group/leave', {'id': groupId});
    _ensureOk(r, 'group/leave');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'group_leave_failed');
    }
    final chatResp = await _post('/chat/group/leave', {'group_id': groupId});
    _ensureOk(chatResp, 'chat/group/leave');
    final chatJson = _decodeObject(chatResp);
    if (chatJson['s'] == false) {
      throw YptApiException(
          chatJson['c']?.toString() ?? 'chat_group_leave_failed');
    }
  }

  /// POST /group/push/shake — nudge a group member.
  Future<void> nudgeMember({
    required int userId,
    required int groupId,
    required String fromNickname,
  }) async {
    final r = await _post('/group/push/shake', {
      'user_id': userId,
      'group_id': groupId,
      'from': fromNickname,
    });
    _ensureOk(r, 'group/push/shake');
    final j = _decodeObject(r);
    if (j['s'] != true) {
      throw YptApiException(j['c']?.toString() ?? 'nudge_failed');
    }
  }

  /// GET /chat/group/messages — group chat history.
  Future<List<GroupMessage>> groupMessages(int groupId) async {
    final cursor = DateTime.now().toUtc().subtract(const Duration(days: 30));
    String two(int n) => n.toString().padLeft(2, '0');
    final cursorIso =
        '${cursor.year}-${two(cursor.month)}-${two(cursor.day)}T${two(cursor.hour)}:${two(cursor.minute)}:${two(cursor.second)}.000Z';
    final r = await _get(
        '/chat/group/messages?group_id=$groupId&from_updated_at=${Uri.encodeQueryComponent(cursorIso)}');
    _ensureOk(r, 'chat/group/messages');
    final j = _decodeObject(r);
    final data =
        j['data'] is Map ? (j['data'] as Map).cast<String, dynamic>() : j;
    final raw =
        data['m'] ?? data['ms'] ?? data['messages'] ?? data['gs'] ?? data['cs'];
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'group_messages_failed');
    }
    final messages = (raw is List ? raw : const [])
        .whereType<Map>()
        .map((item) => GroupMessage.fromJson(item.cast<String, dynamic>()))
        .toList();
    messages.sort((a, b) {
      final aTime = a.sentAt;
      final bTime = b.sentAt;
      if (aTime == null || bTime == null) return 0;
      return aTime.compareTo(bTime);
    });
    return messages;
  }

  /// POST /chat/group/message — send a group chat message.
  Future<void> sendGroupMessage(int groupId, String message,
      {required String nickname,
      required String category,
      Map<String, dynamic>? parent}) async {
    final userId = _jwtUserId;
    if (userId == null || userId <= 0) {
      throw const YptApiException(
          'Could not read the account ID from the login token.');
    }
    final r = await _post('/chat/group/message', {
      'group_id': groupId,
      'nickname': nickname,
      'category': category,
      'userID': userId,
      'message': message,
      'createdAt': null,
      'updatedAt': null,
      if (parent != null) 'parent': parent,
    });
    _ensureOk(r, 'chat/group/message');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'group_message_send_failed');
    }
  }

  /// POST /chat/group/message/update — add or remove a message reaction.
  Future<void> setGroupMessageReaction(
      int groupId, String messageId, String emoji,
      {required bool remove}) async {
    final r = await _post('/chat/group/message/update', {
      'group_id': groupId,
      'action': remove ? 'remove_reaction' : 'add_reaction',
      'message_id': messageId,
      'emoji': emoji,
    });
    _ensureOk(r, 'chat/group/message/update');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(
          j['c']?.toString() ?? 'group_message_reaction_failed');
    }
  }

  Future<void> addGroupMessageReaction(
          int groupId, String messageId, String emoji) =>
      setGroupMessageReaction(groupId, messageId, emoji, remove: false);

  Future<void> removeGroupMessageReaction(
          int groupId, String messageId, String emoji) =>
      setGroupMessageReaction(groupId, messageId, emoji, remove: true);

  /// POST /chat/group/message/update — soft-delete one of the current user's messages.
  Future<void> deleteGroupMessage(int groupId, String messageId) async {
    final r = await _post('/chat/group/message/update', {
      'group_id': groupId,
      'action': 'delete',
      'message_id': messageId,
    });
    _ensureOk(r, 'chat/group/message/update');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(
          j['c']?.toString() ?? 'group_message_delete_failed');
    }
  }

  /// Request signed PUT URLs, upload the selected image, then post its CDN URLs.
  Future<void> sendGroupImageMessage(
    int groupId,
    Uint8List imageBytes, {
    required String contentType,
    required String extension,
    required String nickname,
    required String category,
    required String caption,
    Map<String, dynamic>? parent,
  }) async {
    final userId = _jwtUserId;
    if (userId == null || userId <= 0) {
      throw const YptApiException(
          'Could not read the account ID from the login token.');
    }
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final baseKey = 'chat/groups/$groupId/${timestamp}_0';
    final imageUpload = await _presignChatImage(
      key: '$baseKey.$extension',
      contentType: contentType,
      size: imageBytes.length,
    );
    final thumbUpload = await _presignChatImage(
      key: '${baseKey}_thumb.$extension',
      contentType: contentType,
      size: imageBytes.length,
    );
    await _putPresignedImage(imageUpload, imageBytes);
    await _putPresignedImage(thumbUpload, imageBytes);

    final r = await _post('/chat/group/message', {
      'group_id': groupId,
      'nickname': nickname,
      'category': category,
      'userID': userId,
      'message': caption.isEmpty ? 'Photo' : caption,
      'image': imageUpload.readUrl,
      'thumbnail': thumbUpload.readUrl,
      'createdAt': null,
      'updatedAt': null,
      if (parent != null) 'parent': parent,
    });
    _ensureOk(r, 'chat/group/message');
    final j = _decodeObject(r);
    if (j['s'] == false) {
      throw YptApiException(j['c']?.toString() ?? 'group_image_send_failed');
    }
  }

  Future<_PresignedChatImage> _presignChatImage({
    required String key,
    required String contentType,
    required int size,
  }) async {
    final r = await _post('/file/presigned', {
      'c': false,
      'version': 2,
      'operation': 'upload',
      'method': 'PUT',
      'expires_in': 3600,
      'content_type': contentType,
      'key': key,
      'files': [
        {'key': key, 'content_type': contentType, 'size': size}
      ],
    });
    _ensureOk(r, 'file/presigned');
    final j = _decodeObject(r);
    if (j['s'] != true || j['items'] is! List || (j['items'] as List).isEmpty) {
      throw YptApiException(j['c']?.toString() ?? 'file_presign_failed');
    }
    final item = (j['items'] as List).first;
    if (item is! Map) throw const YptApiException('Invalid presign response.');
    final targets = item['targets'];
    if (targets is! List || targets.isEmpty || targets.first is! Map) {
      throw const YptApiException(
          'Presign response did not include an upload URL.');
    }
    final target = targets.first as Map;
    final url = target['url']?.toString() ?? '';
    final readUrl = item['read_url']?.toString() ?? '';
    if (url.isEmpty || readUrl.isEmpty) {
      throw const YptApiException(
          'Presign response did not include image URLs.');
    }
    final headers = <String, String>{};
    if (target['headers'] is Map) {
      (target['headers'] as Map).forEach((key, value) {
        headers[key.toString()] = value.toString();
      });
    }
    return _PresignedChatImage(url: url, readUrl: readUrl, headers: headers);
  }

  Future<void> _putPresignedImage(
      _PresignedChatImage upload, Uint8List bytes) async {
    final response = await _client
        .put(Uri.parse(upload.url), headers: upload.headers, body: bytes)
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw YptApiException('Image upload HTTP ${response.statusCode}');
    }
  }

  /// POST /study/start — 타이머 시작. 응답에 dayLog 포함.
  Future<DayLog?> studyStart(String subject, {int? taskId}) async {
    final r = await _post('/study/start',
        {'subject': subject, 'deviceModel': deviceModel, 'taskId': taskId});
    _ensureOk(r, 'study/start');
    final j = _decodeObject(r);
    if (j['s'] == true && j['dl'] is Map<String, dynamic>) {
      return DayLog.fromJson(j['dl']);
    }
    throw YptApiException(j['c']?.toString() ?? 'study/start failed');
  }

  /// POST /study/stop — 타이머 정지. startedAt=시작 epoch(ms).
  Future<DayLog?> studyStop(int startedAtMs) async {
    final r = await _post(
        '/study/stop', {'startedAt': startedAtMs, 'deviceModel': deviceModel});
    _ensureOk(r, 'study/stop');
    final j = _decodeObject(r);
    if (j['s'] == true && j['dl'] is Map<String, dynamic>) {
      return DayLog.fromJson(j['dl']);
    }
    throw YptApiException(j['c']?.toString() ?? 'study/stop failed');
  }
}

class _PresignedChatImage {
  final String url;
  final String readUrl;
  final Map<String, String> headers;

  const _PresignedChatImage({
    required this.url,
    required this.readUrl,
    required this.headers,
  });
}

class YptApiException implements Exception {
  final String message;
  const YptApiException(this.message);

  @override
  String toString() => message;
}

/// 로그인 에러코드 → 사람이 읽을 메시지 (RE 스펙 에러카탈로그)
String errorMessage(String code) {
  switch (code) {
    case '113':
      return 'Sign in failed — incorrect email or password.';
    case '112':
      return 'Authentication failed — check your account.';
    case '104':
      return 'Request rejected.';
    case 'alert_server_error_msg':
      return 'A server error occurred.';
    case 'missing_jwt':
      return 'Sign in failed — the server did not return a session token.';
    default:
      if (code.startsWith('http_')) {
        return 'Request failed (HTTP ${code.substring(5)}).';
      }
      return 'Error (code: $code)';
  }
}
