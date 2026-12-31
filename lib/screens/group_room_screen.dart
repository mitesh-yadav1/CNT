import 'package:flutter/material.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../main.dart' show kBrand, kCard;
import '../theme.dart';
import 'timer_view.dart' show fmtMs;
import 'group_chat_screen.dart';
import 'group_password_dialog.dart';
import 'member_detail_screen.dart';

class GroupRoomScreen extends StatefulWidget {
  final Group group;
  final bool joined;
  const GroupRoomScreen({super.key, required this.group, required this.joined});
  @override
  State<GroupRoomScreen> createState() => _GroupRoomScreenState();
}

class _GroupRoomScreenState extends State<GroupRoomScreen> {
  late Future<List<GroupMember>> _future;
  Timer? _liveTicker;
  bool _joining = false;
  bool _leaving = false;
  int? _nudgingUserId;

  @override
  void initState() {
    super.initState();
    final st = context.read<AppState>();
    final isJoined =
        widget.joined || st.joinedGroups.any((g) => g.id == widget.group.id);
    _future = st.fetchMembers(widget.group.id, isLooking: !isJoined);
    _liveTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _liveTicker?.cancel();
    super.dispose();
  }

  void _reload() {
    final st = context.read<AppState>();
    final isJoined =
        widget.joined || st.joinedGroups.any((g) => g.id == widget.group.id);
    setState(() {
      _future = st.fetchMembers(widget.group.id, isLooking: !isJoined);
    });
  }

  Future<void> _join() async {
    if (_joining) return;
    final app = context.read<AppState>();
    try {
      final outcome = await joinGroupWithFlow(context, widget.group,
          onBusy: (busy) {
        if (mounted) setState(() => _joining = busy);
      });
      if (!mounted) return;
      if (outcome == GroupJoinOutcome.joined) _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${AppText.text(app.languageCode, 'could_not_join_group')}: ${AppText.formatError(app.languageCode, error)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    final app = context.read<AppState>();
    String text(String key) => AppText.text(app.languageCode, key);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(text('leave_group')),
        content: Text(text('leave_group_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(text('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(text('leave_group')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _leaving = true);
    try {
      await app.leaveGroup(widget.group.id);
      if (!mounted) return;
      Navigator.of(context).maybePop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${text('could_not_leave_group')}: $error')),
      );
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  Future<void> _nudge(GroupMember member) async {
    if (_nudgingUserId != null) return;
    final app = context.read<AppState>();
    String text(String key) => AppText.text(app.languageCode, key);
    setState(() => _nudgingUserId = member.userId);
    try {
      await app.nudgeGroupMember(widget.group.id, member.userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${text('nudge_sent')}: ${member.nickname}')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${text('could_not_nudge')}: $error')),
      );
    } finally {
      if (mounted) setState(() => _nudgingUserId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final st = context.watch<AppState>();
    final language = st.languageCode;
    String text(String key) => AppText.text(language, key);
    final isJoined = st.joinedGroups.any((group) => group.id == g.id);
    final hasUnread = isJoined && st.unreadCountForGroup(g.id) > 0;
    final countText = g.joinedCount != null
        ? '${g.joinedCount}/${g.memberCount}'
        : '${g.memberCount}';
    return Scaffold(
      backgroundColor: YptColors.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(g.title),
        actions: [
          if (isJoined) ...[
            IconButton(
              tooltip: text('group_chat'),
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.chat_bubble_outline),
                  if (hasUnread)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => GroupChatScreen(group: widget.group),
              )),
            ),
            IconButton(
              tooltip: text('leave_group'),
              icon: _leaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.exit_to_app),
              onPressed: _leaving ? null : _leave,
            ),
          ],
          IconButton(
            tooltip: text('refresh'),
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      body: YptConstrainedBody(
        maxWidth: 640,
        child: Column(
        children: [
          // 그룹 헤더
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: kCard, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                      color: kBrand.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14)),
                  child:
                      const Icon(Icons.groups_rounded, color: kBrand, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.title,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      if (g.slogan.isNotEmpty)
                        Text(g.slogan,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.grey[400], fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(
                          '${g.category} · $countText ${text('members')} · ${text('owner')} ${g.owner}',
                          style:
                              TextStyle(color: Colors.grey[500], fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (isJoined)
                  Chip(
                    avatar: const Icon(Icons.check_circle, size: 16, color: kBrand),
                    label: Text(text('joined_badge'),
                        style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  )
                else if (st.isGroupPendingApproval(g.id))
                  Chip(
                    avatar: Icon(Icons.hourglass_top,
                        size: 16, color: Colors.amber[300]),
                    label: Text(text('pending_approval_badge'),
                        style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  )
                else
                  FilledButton(
                    onPressed: _joining ? null : _join,
                    style: FilledButton.styleFrom(backgroundColor: kBrand),
                    child: _joining
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(text('join')),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Text(text('members'),
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: FutureBuilder<List<GroupMember>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                              '${text('could_not_load_members')}: ${AppText.formatError(language, snap.error!)}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.redAccent)),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh),
                            label: Text(text('retry')),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final members = [
                  ...snap.data!
                ]..sort((a, b) => b.currentStudyMs.compareTo(a.currentStudyMs));
                if (members.isEmpty) {
                  return Center(
                      child: Text(text('no_members'),
                          style: TextStyle(color: Colors.grey[600])));
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: members.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final m = members[i];
                    final canNudge = isJoined &&
                        m.userId > 0 &&
                        m.userId != st.currentUserId;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              MemberDetailScreen(group: g, member: m),
                        ),
                      ),
                      leading: Stack(
                        children: [
                          CircleAvatar(
                            backgroundColor: kBrand.withValues(alpha: 0.2),
                            child: Text(
                                m.nickname.isNotEmpty
                                    ? m.nickname.characters.first
                                    : '?',
                                style: const TextStyle(color: kBrand)),
                          ),
                          if (m.studying)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: YptColors.studyingGreen,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: YptColors.bg, width: 2),
                                ),
                              ),
                            ),
                        ],
                      ),
                      title: Text(m.nickname,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(m.category,
                          style:
                              TextStyle(color: Colors.grey[600], fontSize: 12)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(fmtMs(m.currentStudyMs),
                              style: const TextStyle(
                                  color: Colors.grey,
                                  fontFeatures: [FontFeature.tabularFigures()])),
                          if (canNudge)
                            PopupMenuButton<String>(
                              tooltip: text('nudge'),
                              enabled: _nudgingUserId == null,
                              onSelected: (value) {
                                if (value == 'details') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          MemberDetailScreen(group: g, member: m),
                                    ),
                                  );
                                } else if (value == 'nudge') {
                                  _nudge(m);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'details',
                                  child: Text(text('member_stats_title')),
                                ),
                                PopupMenuItem(
                                  value: 'nudge',
                                  child: Text(text('nudge')),
                                ),
                              ],
                            )
                          else ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right,
                                size: 18, color: Colors.grey),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}
