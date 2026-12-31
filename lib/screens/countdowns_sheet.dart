import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../models.dart';
import '../theme.dart';

Future<void> showCountdownsSheet(BuildContext context) async {
  final app = context.read<AppState>();
  await app.ensureLocalExtrasLoaded();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0F0F0F),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => const _CountdownsSheet(),
  );
}

class _CountdownsSheet extends StatelessWidget {
  const _CountdownsSheet();

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final items = st.countdowns;

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (context, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Row(
                children: [
                  Material(
                    color: YptColors.pill,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(Icons.close,
                            size: 20, color: YptColors.textPrimary),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      text('countdowns'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: YptColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: Row(
                      children: [
                        Text(
                          text('active_label'),
                          style: const TextStyle(
                            color: YptColors.textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${items.length}',
                          style: const TextStyle(
                            color: YptColors.textSecondary,
                            fontSize: 14,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1A),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        if (items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
                            child: Text(
                              text('no_countdowns'),
                              style: const TextStyle(
                                color: YptColors.textSecondary,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        for (var i = 0; i < items.length; i++) ...[
                          _CountdownRow(item: items[i]),
                          const Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: Color(0xFF282828),
                          ),
                        ],
                        InkWell(
                          onTap: () => _openEditor(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 16),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: const BoxDecoration(
                                    color: YptColors.orange,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.add,
                                    color: Color(0xFF111111),
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Text(
                                  text('add_countdown'),
                                  style: const TextStyle(
                                    color: YptColors.orange,
                                    fontSize: 16,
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
          ],
        ),
      ),
    );
  }

  static Future<void> _openEditor(BuildContext context,
      {CountdownItem? existing}) async {
    final app = context.read<AppState>();
    String text(String key) => AppText.text(app.languageCode, key);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    var selectedDate =
        existing?.targetDate ?? DateTime.now().add(const Duration(days: 20));
    var isMain = existing?.isMain ?? app.countdowns.isEmpty;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: YptColors.card,
          title: Text(
            existing == null ? text('add_countdown') : existing.title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: text('countdown_title'),
                  fillColor: YptColors.cardAlt,
                ),
              ),
              const SizedBox(height: 12),
              YptPillButton(
                backgroundColor: YptColors.cardAlt,
                borderRadius: 12,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => selectedDate = picked);
                },
                child: Row(
                  children: [
                    const Icon(Icons.event_outlined,
                        size: 18, color: YptColors.orange),
                    const SizedBox(width: 10),
                    Text(
                      fmtYptFullDate(selectedDate),
                      style: const TextStyle(color: YptColors.textPrimary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(text('set_as_main'),
                    style: const TextStyle(fontSize: 14)),
                value: isMain,
                onChanged: (v) => setState(() => isMain = v),
              ),
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                style:
                    TextButton.styleFrom(foregroundColor: YptColors.overdueAccent),
                onPressed: () {
                  app.deleteCountdown(existing.id);
                  Navigator.pop(dialogCtx);
                },
                child: Text(text('delete')),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(text('cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: YptColors.orange),
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                app.addOrUpdateCountdown(
                  id: existing?.id,
                  title: titleCtrl.text,
                  targetDate: selectedDate,
                  isMain: isMain,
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
  }
}

class _CountdownRow extends StatelessWidget {
  final CountdownItem item;
  const _CountdownRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    String text(String key) => AppText.text(st.languageCode, key);
    final diff = item.daysRemaining();
    final rightLabel = diff == 0
        ? 'D-Day'
        : diff > 0
            ? text('in_days').replaceAll('{n}', '$diff')
            : text('days_ago').replaceAll('{n}', '${-diff}');

    return InkWell(
      onTap: () => _CountdownsSheet._openEditor(context, existing: item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: YptColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (item.isMain) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: YptColors.orangeTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            text('main_badge'),
                            style: const TextStyle(
                              color: YptColors.orange,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    fmtYptFullDate(item.targetDate),
                    style: const TextStyle(
                      color: YptColors.textSecondary,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              rightLabel,
              style: const TextStyle(
                color: YptColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right,
                size: 18, color: YptColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
