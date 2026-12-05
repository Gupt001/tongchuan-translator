import 'package:flutter/material.dart';

import '../languages.dart';
import '../services/settings.dart';
import '../theme.dart';
import '../widgets/ui.dart';

/// 语言选择页：选“我说的语言”和“对方说的语言”。
/// 第一次打开 App 时作为首页出现；之后可从对话页顶部或设置里进入修改。
/// 选择会保存，下次打开直接进入对话。
class LanguagePage extends StatefulWidget {
  const LanguagePage({super.key, required this.settings, this.firstRun = false});

  final AppSettings settings;
  final bool firstRun;

  @override
  State<LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends State<LanguagePage> {
  late Language _mine = widget.settings.myLang;
  late Language _other = widget.settings.otherLang;

  /// 当前正在选的是哪一边：true=我说，false=对方说
  bool _editingMine = false;
  String _query = '';

  void _pick(Language l) {
    setState(() {
      if (_editingMine) {
        if (l == _other) _other = _mine; // 选到对方的语言就互换
        _mine = l;
        _editingMine = false; // 选完自动跳到“对方说”
      } else {
        if (l == _mine) _mine = _other;
        _other = l;
      }
    });
  }

  void _swap() => setState(() {
        final t = _mine;
        _mine = _other;
        _other = t;
      });

  Future<void> _confirm() async {
    final s = widget.settings
      ..myLangCode = _mine.code
      ..otherLangCode = _other.code
      ..languagesChosen = true;
    await s.save();
    if (mounted) Navigator.pop(context, true);
  }

  bool _matches(Language l) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return l.nameZh.contains(_query) ||
        l.nativeName.toLowerCase().contains(q) ||
        l.code.toLowerCase() == q;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final voice = allLanguages.where((l) => l.audio && _matches(l)).toList();
    final textOnly = allLanguages.where((l) => !l.audio && _matches(l)).toList();
    final selected = _editingMine ? _mine : _other;

    return PopScope(
      canPop: !widget.firstRun,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('选择翻译语言'),
          automaticallyImplyLeading: !widget.firstRun,
        ),
        body: SafeArea(
          child: Column(
            children: [
              // ---- 顶部：两种语言 ----
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: _SlotCard(
                        title: '我说',
                        lang: _mine,
                        active: _editingMine,
                        gradient: AppColors.mineGradient,
                        onTap: () => setState(() => _editingMine = true),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Material(
                        color: scheme.surfaceContainerLowest,
                        shape: const CircleBorder(),
                        elevation: 2,
                        shadowColor: Colors.black26,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _swap,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Icon(Icons.swap_horiz_rounded,
                                color: scheme.primary),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _SlotCard(
                        title: '对方说',
                        lang: _other,
                        active: !_editingMine,
                        gradient: AppColors.otherGradient,
                        onTap: () => setState(() => _editingMine = false),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: '搜索语言，例如 日语 / English',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Text(
                  '正在选择：${_editingMine ? '我说的语言' : '对方说的语言'}（点上方卡片切换）',
                  style: TextStyle(
                      fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              // ---- 语言列表 ----
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    if (voice.isNotEmpty)
                      _Header('支持语音朗读（${voice.length}）'),
                    for (final l in voice)
                      _LangTile(
                        lang: l,
                        selected: l == selected,
                        onTap: () => _pick(l),
                      ),
                    if (textOnly.isNotEmpty)
                      _Header('仅文字翻译，译成这些语言时不朗读（${textOnly.length}）'),
                    for (final l in textOnly)
                      _LangTile(
                        lang: l,
                        selected: l == selected,
                        onTap: () => _pick(l),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: GradientButton(
                  label: '开始对话：${_mine.nameZh} ⇄ ${_other.nameZh}',
                  icon: Icons.mic_rounded,
                  onPressed: _confirm,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlotCard extends StatelessWidget {
  const _SlotCard({
    required this.title,
    required this.lang,
    required this.active,
    required this.gradient,
    required this.onTap,
  });

  final String title;
  final Language lang;
  final bool active;
  final LinearGradient gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = active ? Colors.white : scheme.onSurface;
    final sub = active ? Colors.white70 : scheme.onSurfaceVariant;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: active ? gradient : null,
          color: active ? null : scheme.surfaceContainerLowest,
          border: Border.all(
              color: active
                  ? Colors.transparent
                  : scheme.outlineVariant.withValues(alpha: 0.5)),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: gradient.colors.first.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Text(title, style: TextStyle(fontSize: 12, color: sub)),
            const SizedBox(height: 4),
            Text(
              lang.nameZh,
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w800, color: fg),
            ),
            Text(lang.nativeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: sub)),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _LangTile extends StatelessWidget {
  const _LangTile({
    required this.lang,
    required this.selected,
    required this.onTap,
  });

  final Language lang;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          dense: true,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(lang.nameZh,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? scheme.primary : scheme.onSurface)),
          subtitle: Text(lang.nativeName),
          trailing: selected
              ? Icon(Icons.check_circle_rounded, color: scheme.primary)
              : null,
          onTap: onTap,
        ),
      ),
    );
  }
}
