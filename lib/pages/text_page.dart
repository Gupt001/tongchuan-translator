import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../languages.dart';
import '../services/llm_client.dart';
import '../services/providers.dart';
import '../services/settings.dart';
import '../widgets/language_sheet.dart';
import 'providers_page.dart';
import '../theme.dart';
import '../widgets/ui.dart';

/// 打字翻译：输入文字，用所选大模型翻译。
class TextPage extends StatefulWidget {
  const TextPage({super.key});

  @override
  State<TextPage> createState() => _TextPageState();
}

class _TextPageState extends State<TextPage> {
  final _s = AppSettings.instance;
  final _input = TextEditingController();
  final _tts = FlutterTts();
  late final _llm = LlmClient(_s);

  String _result = '';
  String? _error;
  bool _loading = false;
  List<Map<String, String>> _history = [];

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _s.addListener(_onSettings);
    _loadHistory();
  }

  @override
  void dispose() {
    _s.removeListener(_onSettings);
    _input.dispose();
    _tts.stop();
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  Future<void> _loadHistory() async {
    final p = await SharedPreferences.getInstance();
    final list = p.getStringList('textHistory') ?? [];
    setState(() {
      _history = [
        for (final s in list)
          try_(() => Map<String, String>.from(jsonDecode(s) as Map)),
      ].whereType<Map<String, String>>().toList();
    });
  }

  static T? try_<T>(T Function() f) {
    try {
      return f();
    } catch (_) {
      return null;
    }
  }

  Future<void> _addHistory(String src, String dst) async {
    _history.insert(0, {'src': src, 'dst': dst, 'to': _s.textToCode});
    if (_history.length > 50) _history = _history.sublist(0, 50);
    final p = await SharedPreferences.getInstance();
    await p.setStringList(
        'textHistory', [for (final h in _history) jsonEncode(h)]);
  }

  Future<void> _translate() async {
    final text = _input.text.trim();
    if (text.isEmpty || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _llm.translateText(
        text: text,
        from: _s.textFromCode == autoCode
            ? null
            : languageByCode(_s.textFromCode),
        to: languageByCode(_s.textToCode),
      );
      if (!mounted) return;
      setState(() => _result = r);
      await _addHistory(text, r);
    } on LlmException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '翻译失败：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickFrom() async {
    final c = await showLanguageSheet(context,
        current: _s.textFromCode, allowAuto: true, title: '原文语言');
    if (c == null) return;
    _s.textFromCode = c;
    if (c == _s.textToCode) _s.textToCode = c == 'zh' ? 'en' : 'zh';
    await _s.save();
  }

  Future<void> _pickTo() async {
    final c = await showLanguageSheet(context,
        current: _s.textToCode, title: '译成');
    if (c == null) return;
    _s.textToCode = c;
    if (c == _s.textFromCode) _s.textFromCode = autoCode;
    await _s.save();
  }

  Future<void> _swap() async {
    if (_s.textFromCode == autoCode) {
      // 自动识别时：把目标语言换成中文/对方语言
      _s.textFromCode = _s.textToCode;
      _s.textToCode = _s.textToCode == 'zh' ? 'th' : 'zh';
    } else {
      final t = _s.textFromCode;
      _s.textFromCode = _s.textToCode;
      _s.textToCode = t;
    }
    if (_result.isNotEmpty) {
      _input.text = _result;
      _result = '';
    }
    await _s.save();
  }

  Future<void> _speak(String text, String langCode) async {
    try {
      await _tts.setLanguage(langCode == 'zh' ? 'zh-CN' : langCode);
      await _tts.speak(text);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('手机没有该语言的朗读引擎，可在系统设置里安装语音包')));
      }
    }
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('已复制'), duration: Duration(seconds: 1)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final def = providerById(_s.textProviderId);
    final model = _s.textModelFor(def.id);
    final ready = _s.isConfigured(def.id);
    final toLang = languageByCode(_s.textToCode);

    return Scaffold(
      appBar: AppBar(
        title: const Text('打字翻译'),
        actions: [
          ModelChip(
            ready: ready,
            name: def.name.split('（').first,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ProvidersPage())),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          // ---- 输入卡片 ----
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LanguageBar(
                    from: _s.textFromCode,
                    to: _s.textToCode,
                    onFrom: _pickFrom,
                    onTo: _pickTo,
                    onSwap: _swap,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _input,
                    minLines: 5,
                    maxLines: 12,
                    maxLength: 5000,
                    style: const TextStyle(fontSize: 18, height: 1.5),
                    decoration: const InputDecoration(
                      hintText: '输入或粘贴要翻译的文字',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      counterText: '',
                      contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    ),
                  ),
                  Row(
                    children: [
                      if (_input.text.isEmpty)
                        TextButton.icon(
                          onPressed: () async {
                            final d = await Clipboard.getData('text/plain');
                            if (d?.text != null) _input.text = d!.text!;
                          },
                          icon: const Icon(Icons.content_paste_rounded, size: 18),
                          label: const Text('粘贴'),
                        )
                      else
                        TextButton.icon(
                          onPressed: () => setState(() {
                            _input.clear();
                            _result = '';
                            _error = null;
                          }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                          label: const Text('清空'),
                        ),
                      const Spacer(),
                      Text('${_input.text.length} / 5000',
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant)),
                      const SizedBox(width: 4),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: _loading ? '翻译中…' : '翻译',
            icon: Icons.translate_rounded,
            loading: _loading,
            onPressed: _input.text.trim().isEmpty ? null : _translate,
          ),
          if (!ready)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('还没设置模型：点右上角选择服务商并填写 API Key（智谱有免费模型）',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error, fontSize: 13)),
            ),
          if (_error != null)
            ErrorCard(_error!, onClose: () => setState(() => _error = null)),
          // ---- 结果卡片 ----
          if (_result.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brand.withValues(alpha: 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(toLang.nameZh,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary)),
                  const SizedBox(height: 6),
                  SelectableText(
                    _result,
                    textDirection:
                        toLang.rtl ? TextDirection.rtl : TextDirection.ltr,
                    style: const TextStyle(
                        fontSize: 20, height: 1.5, fontWeight: FontWeight.w600),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(model,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11, color: scheme.onSurfaceVariant)),
                      ),
                      IconButton(
                        tooltip: '朗读',
                        icon: const Icon(Icons.volume_up_rounded),
                        onPressed: () => _speak(_result, _s.textToCode),
                      ),
                      IconButton(
                        tooltip: '复制',
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () => _copy(_result),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          // ---- 翻译记录 ----
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                const SizedBox(width: 4),
                Text('翻译记录',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant)),
                const Spacer(),
                TextButton(
                  onPressed: () async {
                    setState(() => _history = []);
                    final p = await SharedPreferences.getInstance();
                    await p.remove('textHistory');
                  },
                  child: const Text('清空'),
                ),
              ],
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (i, h) in _history.take(20).indexed) ...[
                    if (i > 0) const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      title: Text(h['src'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13, color: scheme.onSurfaceVariant)),
                      subtitle: Text(h['dst'] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600)),
                      onTap: () => setState(() {
                        _input.text = h['src'] ?? '';
                        _result = h['dst'] ?? '';
                      }),
                      onLongPress: () => _copy(h['dst'] ?? ''),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
