import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../languages.dart';
import '../services/llm_client.dart';
import '../services/providers.dart';
import '../services/settings.dart';
import '../widgets/language_sheet.dart';
import 'providers_page.dart';
import '../theme.dart';
import '../widgets/ui.dart';

/// 拍照翻译：拍菜单、路牌、说明书等，识别图中文字并翻译。
class PhotoPage extends StatefulWidget {
  const PhotoPage({super.key, this.demoImage, this.demoResult});

  /// 仅用于截图 / 宣传素材
  final Uint8List? demoImage;
  final PhotoResult? demoResult;

  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  final _s = AppSettings.instance;
  final _picker = ImagePicker();
  late final _llm = LlmClient(_s);

  late Uint8List? _image = widget.demoImage;
  late PhotoResult? _result = widget.demoResult;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _s.addListener(_onSettings);
  }

  @override
  void dispose() {
    _s.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final x = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      setState(() {
        _image = bytes;
        _result = null;
        _error = null;
      });
      await _translate();
    } catch (e) {
      setState(() => _error = '无法获取图片：$e');
    }
  }

  Future<void> _translate() async {
    final img = _image;
    if (img == null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _llm.translatePhoto(
          jpeg: img, to: languageByCode(_s.photoToCode));
      if (mounted) setState(() => _result = r);
    } on LlmException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '翻译失败：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickTo() async {
    final c = await showLanguageSheet(context,
        current: _s.photoToCode, title: '译成');
    if (c == null) return;
    _s.photoToCode = c;
    await _s.save();
    if (_image != null) await _translate();
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('已复制'), duration: Duration(seconds: 1)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final def = providerById(_s.visionProviderId);
    final ready = _s.isConfigured(def.id);
    final model = _s.visionModelFor(def.id);
    final known = def.model(model);
    final noVision = known != null && !known.vision;
    final toLang = languageByCode(_s.photoToCode);

    return Scaffold(
      appBar: AppBar(
        title: const Text('拍照翻译'),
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
          // ---- 拍照区 ----
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (_image == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                    child: Column(
                      children: [
                        const GradientCircle(
                            icon: Icons.document_scanner_rounded, size: 76),
                        const SizedBox(height: 16),
                        const Text('拍一下，立刻看懂',
                            style: TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text('菜单 · 路牌 · 说明书 · 商品包装 · 文件',
                            style: TextStyle(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  )
                else
                  Stack(
                    children: [
                      Image.memory(_image!,
                          height: 240,
                          width: double.infinity,
                          fit: BoxFit.cover),
                      if (_loading)
                        Positioned.fill(
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.45),
                            alignment: Alignment.center,
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(color: Colors.white),
                                SizedBox(height: 12),
                                Text('正在识别并翻译…',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Column(
                    children: [
                      Material(
                        color: Theme.of(context).inputDecorationTheme.fillColor,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _pickTo,
                          child: SizedBox(
                            height: 46,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('译成  ',
                                    style: TextStyle(
                                        color: scheme.onSurfaceVariant)),
                                Text(toLang.nameZh,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700)),
                                Icon(Icons.expand_more_rounded,
                                    size: 18, color: scheme.onSurfaceVariant),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GradientButton(
                              label: '拍照',
                              icon: Icons.photo_camera_rounded,
                              onPressed: _loading
                                  ? null
                                  : () => _pick(ImageSource.camera),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GradientButton(
                              label: '相册',
                              icon: Icons.photo_library_rounded,
                              gradient: AppColors.otherGradient,
                              onPressed: _loading
                                  ? null
                                  : () => _pick(ImageSource.gallery),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!ready)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('还没设置模型：点右上角选择服务商并填写 API Key（智谱有免费的看图模型）',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error, fontSize: 13)),
            ),
          if (noVision)
            ErrorCard('当前模型 $model 不能看图，请在设置里换一个“可看图”的模型'),
          if (_error != null)
            ErrorCard(_error!, onClose: () => setState(() => _error = null)),
          if (_result != null) ...[
            _ResultCard(
              title: '译文 · ${toLang.nameZh}',
              text: _result!.translation,
              big: true,
              rtl: toLang.rtl,
              onCopy: () => _copy(_result!.translation),
            ),
            if (_result!.original.isNotEmpty)
              _ResultCard(
                title: '原文',
                text: _result!.original,
                onCopy: () => _copy(_result!.original),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Text('模型：$model',
                  style:
                      TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.title,
    required this.text,
    required this.onCopy,
    this.big = false,
    this.rtl = false,
  });

  final String title;
  final String text;
  final VoidCallback onCopy;
  final bool big;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: big
                ? scheme.primary.withValues(alpha: 0.25)
                : scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: big ? scheme.primary : scheme.onSurfaceVariant)),
              const Spacer(),
              IconButton(
                  tooltip: '复制',
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  onPressed: onCopy),
            ],
          ),
          SelectableText(
            text,
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            style: TextStyle(
              fontSize: big ? 18 : 14,
              height: 1.55,
              fontWeight: big ? FontWeight.w600 : FontWeight.normal,
              color: big ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
