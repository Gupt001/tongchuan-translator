import 'package:flutter/material.dart';

import '../services/settings.dart';
import 'language_page.dart';

/// 可选朗读音色（qwen3.5-livetranslate 支持的预置音色，都能说全部 29 种语音语言）
const _voices = <String, String>{
  '': '默认（Tina 甜甜）',
  'Serena': 'Serena 苏瑶（女）',
  'Cindy': 'Cindy 林欣宜（女，台湾口音）',
  'Maia': 'Maia 四月（女）',
  'Mia': 'Mia 舒然（女，温柔）',
  'Chloe': 'Chloe 思怡（女）',
  'Jennifer': 'Jennifer 詹妮弗（女）',
  'Ethan': 'Ethan 晨煦（男）',
  'Raymond': 'Raymond 林川野（男）',
  'Evan': 'Evan 江晨（男）',
  'Ryan': 'Ryan 甜茶（男）',
  'Aiden': 'Aiden 艾登（男）',
};

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.settings});

  final AppSettings settings;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _keyCtrl = TextEditingController(text: widget.settings.apiKey);
  late final _urlCtrl = TextEditingController(text: widget.settings.wsUrl);
  late String _voice =
      _voices.containsKey(widget.settings.voice) ? widget.settings.voice : '';
  late final _glossaryCtrl =
      TextEditingController(text: widget.settings.glossary);
  bool _showKey = false;

  @override
  void dispose() {
    _keyCtrl.dispose();
    _urlCtrl.dispose();
    _glossaryCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = widget.settings
      ..apiKey = _keyCtrl.text.trim()
      ..wsUrl = _urlCtrl.text.trim().isEmpty
          ? AppSettings.defaultWsUrl
          : _urlCtrl.text.trim()
      ..voice = _voice
      ..glossary = _glossaryCtrl.text.trim();
    await s.save();
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _openLanguages() async {
    widget.settings.glossary = _glossaryCtrl.text; // 先记下当前语言对的词表
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LanguagePage(settings: widget.settings)),
    );
    if (!mounted) return;
    setState(() => _glossaryCtrl.text = widget.settings.glossary);
  }

  @override
  Widget build(BuildContext context) {
    final mine = widget.settings.myLang;
    final other = widget.settings.otherLang;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: const Text('同传设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.translate),
              title: const Text('翻译语言'),
              subtitle: Text('我说 ${mine.nameZh}  ⇄  对方说 ${other.nameZh}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openLanguages,
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _keyCtrl,
            obscureText: !_showKey,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: '阿里云百炼 API Key',
              hintText: 'sk-...',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            '在 https://bailian.console.aliyun.com/ 登录后，进入“API Key”页面创建（选北京地域）。',
            style: TextStyle(fontSize: 13, color: muted),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _glossaryCtrl,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: '专有词表（${mine.nameZh} ⇄ ${other.nameZh}，可选）',
              hintText: '每行一条：${mine.nameZh}=${other.nameZh}\n例如：曼谷=กรุงเทพฯ',
              border: const OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '人名、地名、公司名、行业术语写在这里，翻译时会固定使用这里的译法，两个方向都生效。每组语言各自保存一份词表。',
            style: TextStyle(fontSize: 13, color: muted),
          ),
          const SizedBox(height: 24),
          DropdownButtonFormField<String>(
            initialValue: _voice,
            decoration: const InputDecoration(
              labelText: '朗读音色',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final e in _voices.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _voice = v ?? ''),
          ),
          const SizedBox(height: 24),
          ExpansionTile(
            title: const Text('高级'),
            tilePadding: EdgeInsets.zero,
            children: [
              TextField(
                controller: _urlCtrl,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: '实时接口地址',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '默认：${AppSettings.defaultWsUrl}\n'
                '模型：${AppSettings.model}\n'
                '如果百炼控制台给出了带业务空间 ID 的地址，请填在这里。',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 8),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('保存')),
          const SizedBox(height: 16),
          Text(
            '提示：API Key 只保存在本机。正式对外发布前，建议改为通过自己的服务器中转，避免 Key 被提取。',
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ],
      ),
    );
  }
}
