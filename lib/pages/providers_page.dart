import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/llm_client.dart';
import '../services/providers.dart';
import '../services/settings.dart';
import '../widgets/ui.dart';

/// 服务商列表：选择打字翻译 / 拍照翻译分别用哪家，点进去填 Key 和模型。
class ProvidersPage extends StatefulWidget {
  const ProvidersPage({super.key});

  @override
  State<ProvidersPage> createState() => _ProvidersPageState();
}

class _ProvidersPageState extends State<ProvidersPage> {
  final _s = AppSettings.instance;

  Future<void> _edit(ProviderDef p) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => ProviderEditPage(def: p)));
    if (mounted) setState(() {});
  }

  static const _avatarColors = [
    Color(0xFF5B5BF6), Color(0xFF0EA5A4), Color(0xFFF97316), Color(0xFF8B5CF6),
    Color(0xFF06B6D4), Color(0xFFEC4899), Color(0xFF22C55E), Color(0xFFEAB308),
    Color(0xFF3B82F6), Color(0xFF64748B),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('模型与 API Key')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_rounded, color: scheme.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '选一家或多家服务商，填入你自己的 API Key。'
                    '“打字”“拍照”标签表示该功能正在用哪一家。'
                    '不知道选哪家？看“我的 → 费用对比”。',
                    style: TextStyle(
                        color: scheme.onSurface, fontSize: 13, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          for (final (i, p) in providerDefs.indexed)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _edit(p),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _avatarColors[i % _avatarColors.length]
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(p.name.characters.first,
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color:
                                    _avatarColors[i % _avatarColors.length])),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              runSpacing: 4,
                              children: [
                                Text(p.name,
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700)),
                                if (p.realtimeVoice)
                                  const Pill('同传', Colors.purple),
                                if (p.overseas)
                                  const Pill('需海外网络', Colors.orange),
                                if (p.models.any((m) => m.free))
                                  const Pill('有免费模型', Colors.green),
                              ],
                            ),
                            if (p.summary.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(p.summary,
                                    style: TextStyle(
                                        fontSize: 12,
                                        height: 1.4,
                                        color: scheme.onSurfaceVariant)),
                              ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  _s.isConfigured(p.id)
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 15,
                                  color: _s.isConfigured(p.id)
                                      ? Colors.green
                                      : scheme.outline,
                                ),
                                const SizedBox(width: 4),
                                Text(_s.isConfigured(p.id) ? '已配置' : '未配置',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: _s.isConfigured(p.id)
                                            ? Colors.green
                                            : scheme.onSurfaceVariant)),
                                if (_s.textProviderId == p.id)
                                  const Pill('打字', Colors.blue),
                                if (_s.visionProviderId == p.id)
                                  const Pill('拍照', Colors.teal),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          color: scheme.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 单个服务商的设置：Key、模型、获取方法、测试
class ProviderEditPage extends StatefulWidget {
  const ProviderEditPage({super.key, required this.def});
  final ProviderDef def;

  @override
  State<ProviderEditPage> createState() => _ProviderEditPageState();
}

class _ProviderEditPageState extends State<ProviderEditPage> {
  final _s = AppSettings.instance;
  late final ProviderConfig _c = _s.config(widget.def.id);
  late final _key = TextEditingController(text: _c.apiKey);
  late final _base = TextEditingController(text: _c.baseUrl);
  late final _textModel =
      TextEditingController(text: _s.textModelFor(widget.def.id));
  late final _visionModel =
      TextEditingController(text: _s.visionModelFor(widget.def.id));
  late bool _useText = _s.textProviderId == widget.def.id;
  late bool _useVision = _s.visionProviderId == widget.def.id;
  bool _showKey = false;
  bool _testing = false;
  String? _testMsg;
  bool _testOk = false;

  ProviderDef get d => widget.def;

  @override
  void dispose() {
    _key.dispose();
    _base.dispose();
    _textModel.dispose();
    _visionModel.dispose();
    super.dispose();
  }

  void _apply() {
    _c.apiKey = _key.text.trim();
    _c.baseUrl = _base.text.trim();
    final t = _textModel.text.trim();
    final v = _visionModel.text.trim();
    _c.textModel = t == d.defaultText ? '' : t;
    _c.visionModel = v == (d.defaultVision ?? '') ? '' : v;
    if (_useText) _s.textProviderId = d.id;
    if (_useVision) _s.visionProviderId = d.id;
  }

  Future<void> _save() async {
    _apply();
    await _s.save();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _test() async {
    _apply();
    setState(() {
      _testing = true;
      _testMsg = null;
    });
    try {
      final r = await LlmClient(_s).test(d.id, _s.textModelFor(d.id));
      setState(() {
        _testOk = true;
        _testMsg = '连接成功 ✅ 模型回复：$r';
      });
    } on LlmException catch (e) {
      setState(() {
        _testOk = false;
        _testMsg = e.message;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Widget _modelField(TextEditingController ctrl, String label,
      {bool vision = false}) {
    final options = d.models.where((m) => !vision || m.vision).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            suffixIcon: options.isEmpty
                ? null
                : PopupMenuButton<String>(
                    icon: const Icon(Icons.arrow_drop_down),
                    onSelected: (v) => setState(() => ctrl.text = v),
                    itemBuilder: (_) => [
                      for (final m in options)
                        PopupMenuItem(
                          value: m.id,
                          child: Text(
                              '${m.label}\n${_priceText(m)}',
                              style: const TextStyle(fontSize: 13)),
                        ),
                    ],
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        Builder(builder: (context) {
          final m = d.model(ctrl.text.trim());
          return Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              m == null ? '自定义模型名' : '${m.label} · ${_priceText(m)}',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          );
        }),
      ],
    );
  }

  static String _priceText(ModelOption m) {
    if (m.free) return '免费';
    if (m.priceIn == null) return m.note.isEmpty ? '价格见官网' : m.note;
    return '输入 ${m.priceIn!.toStringAsFixed(2)} / 输出 ${m.priceOut!.toStringAsFixed(2)} 元每百万Token'
        '${m.note.isEmpty ? '' : '（${m.note}）'}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(d.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (d.summary.isNotEmpty)
            Text(d.summary, style: TextStyle(color: scheme.onSurfaceVariant)),
          if (d.freeQuota.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('🎁 ${d.freeQuota}',
                  style: const TextStyle(fontSize: 13)),
            ),
          const SizedBox(height: 16),
          // ---- 获取方法 ----
          Card(
            color: scheme.surfaceContainerHighest,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('怎么获取 API Key',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  for (var i = 0; i < d.steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('${i + 1}. ${d.steps[i]}',
                          style: const TextStyle(fontSize: 13, height: 1.4)),
                    ),
                  if (d.keyUrl.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(d.keyUrl,
                              style: TextStyle(
                                  fontSize: 12, color: scheme.primary)),
                        ),
                        TextButton(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: d.keyUrl));
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('网址已复制，请粘贴到浏览器打开')));
                          },
                          child: const Text('复制网址'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (d.id == 'custom') ...[
            TextField(
              controller: _base,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: '接口地址',
                hintText: 'https://example.com/v1',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _key,
            obscureText: !_showKey,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'API Key',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _modelField(_textModel, '文字翻译模型'),
          const SizedBox(height: 16),
          _modelField(_visionModel, '拍照翻译模型（需能看图）', vision: true),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('打字翻译使用这家'),
            value: _useText,
            onChanged: (v) => setState(() => _useText = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('拍照翻译使用这家'),
            value: _useVision,
            onChanged: (v) => setState(() => _useVision = v),
          ),
          if (d.realtimeVoice)
            Text('同传对话也使用这个 Key（实时语音同传只有阿里云百炼支持）',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.network_check),
                  label: const Text('测试连接'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(onPressed: _save, child: const Text('保存')),
              ),
            ],
          ),
          if (_testMsg != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_testMsg!,
                  style: TextStyle(
                      color: _testOk ? Colors.green.shade700 : scheme.error)),
            ),
        ],
      ),
    );
  }
}
