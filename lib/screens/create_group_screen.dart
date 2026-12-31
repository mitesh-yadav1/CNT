import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_text.dart';
import '../main.dart' show kBrand, kCard;
import '../models.dart';

class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _titleController = TextEditingController();
  final _noticeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nicknameRuleController = TextEditingController();
  final List<TextEditingController> _questionControllers = [];

  List<CategoryOption> _categories = CategoryOption.verifiedTurkeyDefaults;
  late int _categoryId;
  int _goalTime = 5;
  int _maxMemberCount = 50;
  bool _useApproval = false;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final user = context.read<AppState>().user;
    _categoryId = (user?.categoryId ?? 0) > 0 ? user!.categoryId : 194;
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    final app = context.read<AppState>();
    final cid = (app.user?.countryId ?? 0) > 0 ? app.user!.countryId : 22;
    try {
      final fetched = await app.fetchSignupCategories(cid);
      if (!mounted || fetched.isEmpty) return;
      setState(() {
        _categories = fetched;
        if (!_categories.any((c) => c.id == _categoryId)) {
          _categoryId = _categories.first.id;
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noticeController.dispose();
    _passwordController.dispose();
    _nicknameRuleController.dispose();
    for (final c in _questionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addQuestion() {
    if (_questionControllers.length >= 5) return;
    setState(() {
      _questionControllers.add(TextEditingController());
    });
  }

  void _removeQuestion(int index) {
    final controller = _questionControllers.removeAt(index);
    controller.dispose();
    setState(() {});
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final app = context.read<AppState>();
    String text(String key) => AppText.text(app.languageCode, key);
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _errorText = text('group_title_empty'));
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await app.createGroup(
        title: title,
        categoryId: _categoryId,
        notice: _noticeController.text,
        goalTime: _goalTime,
        password: _passwordController.text,
        maxMemberCount: _maxMemberCount,
        useApproval: _useApproval,
        questions: _questionControllers.map((c) => c.text).toList(),
        nicknameRule: _nicknameRuleController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      final msg = raw.contains('group_title_taken')
          ? text('group_title_taken')
          : '${text('could_not_create_group')}: ${AppText.formatError(app.languageCode, e)}';
      setState(() {
        _errorText = msg;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().languageCode;
    String text(String key) => AppText.text(language, key);
    final selectedCatId = _categories.any((c) => c.id == _categoryId)
        ? _categoryId
        : _categories.first.id;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(text('create_group')),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _titleController,
                  enabled: !_submitting,
                  decoration: InputDecoration(
                    labelText: text('group_title_label'),
                    hintText: text('group_title_hint'),
                    prefixIcon: const Icon(Icons.groups_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  initialValue: selectedCatId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: text('select_category'),
                    prefixIcon: const Icon(Icons.category_outlined),
                  ),
                  items: [
                    for (final c in _categories)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(c.title, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (v) {
                          if (v != null) setState(() => _categoryId = v);
                        },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _noticeController,
                  enabled: !_submitting,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: text('group_notice_label'),
                    hintText: text('group_notice_hint'),
                    alignLabelWithHint: true,
                    prefixIcon: const Icon(Icons.notes_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _goalTime,
                        decoration: InputDecoration(
                          labelText: text('group_goal_hours'),
                        ),
                        items: [
                          for (var h = 0; h <= 16; h++)
                            DropdownMenuItem(
                              value: h,
                              child: Text('$h ${text('hours_unit')}'),
                            ),
                        ],
                        onChanged: _submitting
                            ? null
                            : (v) {
                                if (v != null) setState(() => _goalTime = v);
                              },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _maxMemberCount,
                        decoration: InputDecoration(
                          labelText: text('group_max_members'),
                        ),
                        items: const [2, 5, 10, 15, 20, 30, 40, 50]
                            .map((n) =>
                                DropdownMenuItem(value: n, child: Text('$n')))
                            .toList(),
                        onChanged: _submitting
                            ? null
                            : (v) {
                                if (v != null) {
                                  setState(() => _maxMemberCount = v);
                                }
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _passwordController,
                  enabled: !_submitting,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: text('group_password_optional'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Material(
                  color: kCard,
                  borderRadius: BorderRadius.circular(12),
                  child: SwitchListTile.adaptive(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    title: Text(text('group_requires_approval_toggle'),
                        style: const TextStyle(fontSize: 14)),
                    value: _useApproval,
                    onChanged: _submitting
                        ? null
                        : (v) => setState(() => _useApproval = v),
                  ),
                ),
                if (_useApproval) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nicknameRuleController,
                    enabled: !_submitting,
                    decoration: InputDecoration(
                      labelText: text('nickname_rule_label'),
                      prefixIcon: const Icon(Icons.badge_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          text('group_questions_label'),
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton.icon(
                        onPressed:
                            _submitting || _questionControllers.length >= 5
                                ? null
                                : _addQuestion,
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(text('add_question')),
                      ),
                    ],
                  ),
                  for (var i = 0; i < _questionControllers.length; i++) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _questionControllers[i],
                            enabled: !_submitting,
                            decoration: InputDecoration(
                              hintText: text('question_hint'),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: text('delete'),
                          onPressed:
                              _submitting ? null : () => _removeQuestion(i),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                      ],
                    ),
                  ],
                ],
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorText!,
                    style:
                        const TextStyle(color: Colors.redAccent, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _submitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: kBrand,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          text('create_group'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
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
