import 'package:flutter/material.dart';

import '../languages.dart';

/// 代表“自动识别”的特殊值
const autoCode = 'auto';

String languageLabel(String code) =>
    code == autoCode ? '自动识别' : languageByCode(code).nameZh;

/// 弹出语言选择列表（可搜索），返回语言代码；取消返回 null。
Future<String?> showLanguageSheet(
  BuildContext context, {
  required String current,
  bool allowAuto = false,
  String title = '选择语言',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _LanguageSheet(
        current: current, allowAuto: allowAuto, title: title),
  );
}

class _LanguageSheet extends StatefulWidget {
  const _LanguageSheet(
      {required this.current, required this.allowAuto, required this.title});
  final String current;
  final bool allowAuto;
  final String title;

  @override
  State<_LanguageSheet> createState() => _LanguageSheetState();
}

class _LanguageSheetState extends State<_LanguageSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = allLanguages
        .where((l) =>
            q.isEmpty ||
            l.nameZh.contains(_q) ||
            l.nativeName.toLowerCase().contains(q) ||
            l.code == q)
        .toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          Text(widget.title,
              style: Theme.of(context).textTheme.titleMedium),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(
                hintText: '搜索语言',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                if (widget.allowAuto && q.isEmpty)
                  ListTile(
                    leading: const Icon(Icons.auto_awesome),
                    title: const Text('自动识别'),
                    selected: widget.current == autoCode,
                    onTap: () => Navigator.pop(context, autoCode),
                  ),
                for (final l in list)
                  ListTile(
                    dense: true,
                    title: Text(l.nameZh),
                    subtitle: Text(l.nativeName),
                    selected: l.code == widget.current,
                    trailing: l.code == widget.current
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(context, l.code),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 一对语言选择条：[源语言] ⇄ [目标语言]
class LanguageBar extends StatelessWidget {
  const LanguageBar({
    super.key,
    required this.from,
    required this.to,
    required this.onFrom,
    required this.onTo,
    this.onSwap,
  });

  final String from;
  final String to;
  final VoidCallback onFrom;
  final VoidCallback onTo;
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = Theme.of(context).inputDecorationTheme.fillColor;
    Widget btn(String code, VoidCallback onTap) => Expanded(
          child: Material(
            color: fill,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: SizedBox(
                height: 46,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(languageLabel(code),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                    Icon(Icons.expand_more_rounded,
                        size: 18, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        );
    return Row(
      children: [
        btn(from, onFrom),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Material(
            color: scheme.primary.withValues(alpha: 0.12),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onSwap,
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Icon(Icons.swap_horiz_rounded,
                    color: scheme.primary, size: 22),
              ),
            ),
          ),
        ),
        btn(to, onTo),
      ],
    );
  }
}
