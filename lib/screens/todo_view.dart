import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';

/// Matches YPT Android's To-Do tab (`Screenshot_20261231-210239.YPT.png`).
/// Items persist locally in SharedPreferences per account.
class TodoView extends StatefulWidget {
  const TodoView({super.key});

  @override
  State<TodoView> createState() => _TodoViewState();
}

class _TodoViewState extends State<TodoView> {
  String _filter = 'all'; // 'all' | 'overdue' | 'no_date' | 'today'
  bool _byCategory = true;

  Future<void> _showAddTodoDialog(BuildContext context) async {
    final app = context.read<AppState>();
    String text(String key) => AppText.text(app.languageCode, key);
    final titleCtrl = TextEditingController();
    final subjectTitles =
        app.user?.subjects.map((s) => s.title).toList() ?? const <String>[];
    final catCtrl = TextEditingController(
      text: subjectTitles.isNotEmpty ? subjectTitles.first : '',
    );
    DateTime? dueDate = DateTime.now();

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: YptColors.card,
          title: Text(text('add_todo'),
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: text('todo_title_hint'),
                  fillColor: YptColors.cardAlt,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: catCtrl,
                decoration: InputDecoration(
                  hintText: text('todo_category_hint'),
                  fillColor: YptColors.cardAlt,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: YptPillButton(
                      backgroundColor: YptColors.cardAlt,
                      borderRadius: 12,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: dueDate ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setModalState(() => dueDate = picked);
                        }
                      },
                      child: Row(
                        children: [
                          const Icon(Icons.event_outlined,
                              size: 16, color: YptColors.orange),
                          const SizedBox(width: 8),
                          Text(
                            dueDate != null
                                ? fmtYptShortDate(dueDate!)
                                : text('no_date'),
                            style: const TextStyle(
                              color: YptColors.textPrimary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (dueDate != null) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: text('clear_date'),
                      icon: const Icon(Icons.close,
                          size: 18, color: YptColors.textSecondary),
                      onPressed: () => setModalState(() => dueDate = null),
                    ),
                  ],
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(text('cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: YptColors.orange),
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                app.addTodo(
                  title: titleCtrl.text,
                  category: catCtrl.text,
                  dueDate: dueDate,
                );
                Navigator.pop(dialogCtx);
              },
              child: Text(text('done'),
                  style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    catCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final overdueItems = st.todos.where((t) => t.isOverdue(now)).toList();
    final noDateItems =
        st.todos.where((t) => !t.done && t.dueDate == null).toList();

    final visible = st.todos.where((t) {
      if (_filter == 'overdue') return t.isOverdue(now);
      if (_filter == 'no_date') return t.dueDate == null;
      if (_filter == 'today') {
        if (t.dueDate == null) return false;
        final d = t.dueDate!;
        return d.year == today.year &&
            d.month == today.month &&
            d.day == today.day;
      }
      return true;
    }).toList();

    return SafeArea(
      bottom: false,
      child: YptConstrainedBody(
        maxWidth: 580,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header row: `Thu, 12/31` + `[filter] All` + `By category v`
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 16, 14),
              child: Row(
                children: [
                  Text(
                    fmtYptShortDate(now),
                    style: const TextStyle(
                      color: YptColors.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  YptPillButton(
                    backgroundColor: const Color(0xFF1D1D1D),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    onTap: () {
                      setState(() {
                        _filter = _filter == 'all' ? 'today' : 'all';
                      });
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.filter_list,
                            size: 15, color: YptColors.textPrimary),
                        const SizedBox(width: 5),
                        Text(
                          _filter == 'all'
                              ? text('all')
                              : _filter == 'overdue'
                                  ? text('overdue')
                                  : _filter == 'no_date'
                                      ? text('no_date')
                                      : text('today_label'),
                          style: const TextStyle(
                            color: YptColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  YptPillButton(
                    backgroundColor: const Color(0xFF1D1D1D),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    onTap: () => setState(() => _byCategory = !_byCategory),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _byCategory ? text('by_category') : text('all'),
                          style: const TextStyle(
                            color: YptColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(Icons.keyboard_arrow_down,
                            size: 16, color: YptColors.textSecondary),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Side-by-side summary pills (`Overdue` & `No date`)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Material(
                      color: YptColors.overdueBg,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _filter =
                            _filter == 'overdue' ? 'all' : 'overdue'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          child: Row(
                            children: [
                              const Icon(Icons.event_busy_outlined,
                                  size: 19, color: YptColors.overdueAccent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  text('overdue'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: YptColors.textPrimary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Text(
                                '${overdueItems.length}',
                                style: const TextStyle(
                                  color: YptColors.overdueAccent,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(Icons.chevron_right,
                                  size: 16, color: YptColors.overdueAccent),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Material(
                      color: YptColors.noDateBg,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _filter =
                            _filter == 'no_date' ? 'all' : 'no_date'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          child: Row(
                            children: [
                              const Icon(Icons.inbox_outlined,
                                  size: 19, color: YptColors.textSecondary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  text('no_date'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: YptColors.textPrimary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (noDateItems.isNotEmpty)
                                Text(
                                  '${noDateItems.length}',
                                  style: const TextStyle(
                                    color: YptColors.textSecondary,
                                    fontSize: 14,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              const Icon(Icons.chevron_right,
                                  size: 16, color: YptColors.textSecondary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Body: empty tap hint or todo list
            Expanded(
              child: visible.isEmpty
                  ? InkWell(
                      onTap: () => _showAddTodoDialog(context),
                      child: Align(
                        alignment: const Alignment(0, -0.78),
                        child: Text(
                          text('no_todos_hint'),
                          style: const TextStyle(
                            color: YptColors.textMuted,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                      children: [
                        ..._buildTodoRows(st, visible),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: YptPillButton(
                            onTap: () => _showAddTodoDialog(context),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add,
                                    size: 16, color: YptColors.orange),
                                const SizedBox(width: 6),
                                Text(
                                  text('add_todo'),
                                  style: const TextStyle(
                                    color: YptColors.orange,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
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

  List<Widget> _buildTodoRows(AppState st, List<TodoItem> items) {
    if (!_byCategory) {
      return [for (final t in items) _TodoRow(item: t)];
    }
    final grouped = <String, List<TodoItem>>{};
    for (final item in items) {
      final key = item.category.trim().isEmpty ? 'General' : item.category.trim();
      grouped.putIfAbsent(key, () => []).add(item);
    }
    final widgets = <Widget>[];
    grouped.forEach((cat, list) {
      widgets.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
        child: Text(
          cat,
          style: const TextStyle(
            color: YptColors.orange,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ));
      for (final item in list) {
        widgets.add(_TodoRow(item: item));
      }
    });
    return widgets;
  }
}

class _TodoRow extends StatelessWidget {
  final TodoItem item;
  const _TodoRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final st = context.read<AppState>();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: YptColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => st.toggleTodo(item.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  item.done
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  color: item.done
                      ? YptColors.orange
                      : YptColors.textSecondary,
                  size: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          color: item.done
                              ? YptColors.textMuted
                              : YptColors.textPrimary,
                          decoration:
                              item.done ? TextDecoration.lineThrough : null,
                          fontSize: 14.5,
                        ),
                      ),
                      if (item.dueDate != null)
                        Text(
                          fmtYptShortDate(item.dueDate!),
                          style: TextStyle(
                            color: item.isOverdue()
                                ? YptColors.overdueAccent
                                : YptColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close,
                      size: 16, color: YptColors.textMuted),
                  onPressed: () => st.deleteTodo(item.id),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
