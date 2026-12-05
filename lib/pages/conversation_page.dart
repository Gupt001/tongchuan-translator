import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../languages.dart';
import '../models.dart';
import '../services/live_translator.dart';
import '../services/pcm_player.dart';
import '../services/settings.dart';
import 'language_page.dart';
import 'settings_page.dart';
import '../theme.dart';
import '../widgets/ui.dart';

/// 主界面：面对面对话翻译。
/// 下方两个按钮：左边“我说”（我的语言），右边“对方说”（对方的语言）。
/// 点一下开始收音，说完停顿一下自动翻译并朗读；再点一下停止。
class ConversationPage extends StatefulWidget {
  const ConversationPage({super.key, this.demoItems, this.demoActive});

  /// 仅用于截图 / 宣传素材：预置的对话内容和“正在收听”的语言
  final List<Utterance>? demoItems;
  final Language? demoActive;

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  final _recorder = AudioRecorder();
  final _player = PcmPlayer(sampleRate: LiveTranslator.outputSampleRate);
  final _scroll = ScrollController();

  AppSettings? _settings;
  LiveTranslator? _translator;
  StreamSubscription<LiveEvent>? _eventSub;
  StreamSubscription<Uint8List>? _micSub;

  /// 正在收听的语言（null 表示未开始）
  Language? _active;
  bool _busy = false;
  String? _error;

  /// 多久没人说话就自动暂停（省费用）
  static const _idleLimit = Duration(seconds: 60);
  Timer? _idleTimer;
  DateTime _lastSpeech = DateTime.now();

  bool get _speak => _settings?.speakAloud ?? true;

  final _items = <Utterance>[];
  final _byId = <String, Utterance>{};
  int _localId = 0;

  @override
  void initState() {
    super.initState();
    _player.isPlaying.addListener(_onPlayingChanged);
    if (widget.demoItems != null) _items.addAll(widget.demoItems!);
    _active = widget.demoActive;
    _init();
  }

  /// 首次打开：先选语言
  Future<void> _init() async {
    final s = AppSettings.instance;
    setState(() => _settings = s);
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    if (!s.languagesChosen) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LanguagePage(settings: s, firstRun: true),
        ),
      );
      if (!mounted) return;
      setState(() {});
    }
  }

  Future<void> _askForKey() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('需要阿里云百炼 API Key'),
        content: const Text('实时语音同传使用阿里云百炼的同传大模型。\n'
            '请先到“同传设置”里填写 API Key（怎么获取见“我的 → 使用说明”）。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('去填写')),
        ],
      ),
    );
    if (go == true) await _openSettings();
  }

  @override
  void dispose() {
    _player.isPlaying.removeListener(_onPlayingChanged);
    _idleTimer?.cancel();
    _micSub?.cancel();
    _eventSub?.cancel();
    _translator?.dispose();
    _recorder.dispose();
    _player.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onPlayingChanged() {
    if (mounted) setState(() {});
  }

  // ---------------- 会话控制 ----------------

  Future<void> _toggle(Language from, Language to) async {
    if (_busy) return;
    _busy = true;
    try {
      if (_active == from) {
        await _stop();
      } else {
        if (_active != null) await _stop();
        await _start(from, to);
      }
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _start(Language from, Language to) async {
    final s = _settings;
    if (s == null || s.apiKey.isEmpty) {
      await _askForKey();
      return;
    }
    if (!await _recorder.hasPermission()) {
      setState(() => _error = '需要麦克风权限，请在系统设置里允许');
      return;
    }

    setState(() => _error = null);
    final t = LiveTranslator(s);
    final sub = t.events.listen((e) => _onEvent(e, from, to));
    try {
      await t.start(from: from, to: to, speak: _speak);
      final stream = await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: LiveTranslator.inputSampleRate,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
      ));
      // 译文播放时不上传麦克风，避免把喇叭里的声音再翻译一遍
      _micSub = stream.listen((chunk) {
        if (!_player.isPlaying.value) t.appendAudio(chunk);
      });
      _translator = t;
      _eventSub = sub;
      _lastSpeech = DateTime.now();
      _idleTimer?.cancel();
      _idleTimer = Timer.periodic(const Duration(seconds: 5), (_) => _checkIdle());
      setState(() => _active = from);
    } catch (e) {
      await sub.cancel();
      await t.dispose();
      setState(() => _error = e is LiveException ? e.message : '启动失败：$e');
    }
  }

  /// 长时间没人说话：自动暂停收音，避免把环境噪音当成说话计费
  void _checkIdle() {
    if (_active == null || _busy || _player.isPlaying.value) return;
    if (DateTime.now().difference(_lastSpeech) < _idleLimit) return;
    _busy = true;
    _stop().whenComplete(() => _busy = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('60 秒没人说话，已自动暂停以节省费用。点按钮继续'),
      ));
    }
  }

  /// 切换朗读：关闭后服务端只返回文字，不生成语音，费用更低
  Future<void> _toggleSpeak() async {
    final s = _settings;
    if (s == null || _busy) return;
    s.speakAloud = !s.speakAloud;
    await s.save();
    if (!s.speakAloud) await _player.stopAll();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(s.speakAloud ? '已开启朗读' : '已关闭朗读：只显示文字，费用更低'),
      duration: const Duration(seconds: 2),
    ));
    // 正在收音时，用新设置重新连接
    final from = _active;
    final mine = s.myLang, other = s.otherLang;
    if (from != null) {
      _busy = true;
      try {
        await _stop();
        await _start(from, from == mine ? other : mine);
      } finally {
        _busy = false;
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _stop() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    final t = _translator;
    final sub = _eventSub;
    _translator = null;
    _eventSub = null;

    await _micSub?.cancel();
    _micSub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    if (mounted) setState(() => _active = null);

    if (t != null) {
      await t.stop(); // 等最后一句翻完
      await sub?.cancel();
      await t.dispose();
    }
  }

  // ---------------- 事件处理 ----------------

  Utterance _newUtterance(String id, Language from, Language to) {
    final u = Utterance(id: id, from: from, to: to);
    _items.add(u);
    _byId[id] = u;
    return u;
  }

  void _onEvent(LiveEvent e, Language from, Language to) {
    if (!mounted) return;
    switch (e) {
      case SourceUpdate ev:
        _lastSpeech = DateTime.now();
        final u = _byId[ev.itemId] ?? _newUtterance(ev.itemId, from, to);
        if (ev.text.isNotEmpty) u.source = ev.text;
        if (ev.done) u.sourceDone = true;

      case TranslationUpdate ev:
        final u = (ev.sourceItemId != null ? _byId[ev.sourceItemId] : null) ??
            _items
                .where((x) => x.from == from && !x.translationDone)
                .firstOrNull ??
            _newUtterance('t${_localId++}', from, to);
        if (ev.text.isNotEmpty) u.translation = ev.text;
        if (ev.done) u.translationDone = true;

      case AudioChunk ev:
        if (_speak) _player.addChunk(ev.pcm);

      case AudioDone _:
        _player.flush();

      case LiveError ev:
        _error = ev.message;

      case LiveClosed _:
        // 连接意外断开时，同步停掉录音
        if (_active != null && _translator != null && !_translator!.isOpen) {
          unawaited(_stop());
        }
    }
    setState(() {});
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _openSettings() async {
    final s = _settings ?? AppSettings.instance;
    if (_active != null) await _stop();
    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SettingsPage(settings: s)),
    );
    if (mounted) setState(() => _settings = s);
  }

  Future<void> _openLanguages() async {
    final s = _settings;
    if (s == null) return;
    if (_active != null) await _stop();
    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => LanguagePage(settings: s)),
    );
    if (mounted) setState(() {});
  }

  void _clear() {
    setState(() {
      _items.clear();
      _byId.clear();
      _error = null;
    });
  }


  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    final mine = s?.myLang;
    final other = s?.otherLang;

    return Scaffold(
      appBar: AppBar(
        title: const Text('同传对话'),
        actions: [
          IconButton(
            tooltip: _speak ? '关闭朗读' : '开启朗读',
            icon: Icon(_speak ? Icons.volume_up_rounded : Icons.volume_off_rounded),
            onPressed: _toggleSpeak,
          ),
          IconButton(
            tooltip: '清空',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _items.isEmpty ? null : _clear,
          ),
          IconButton(
            tooltip: '同传设置',
            icon: const Icon(Icons.tune_rounded),
            onPressed: _openSettings,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (mine != null && other != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: _PairBar(
                  mine: mine, other: other, speak: _speak, onTap: _openLanguages),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ErrorCard(_error!,
                  onClose: () => setState(() => _error = null)),
            ),
          Expanded(
            child: _items.isEmpty
                ? _EmptyHint(mine: mine, other: other)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: _items.length,
                    itemBuilder: (_, i) =>
                        _Bubble(item: _items[i], mine: _items[i].from == mine),
                  ),
          ),
          if (mine != null && other != null)
            _ControlPanel(
              mine: mine,
              other: other,
              active: _active,
              playing: _player.isPlaying.value,
              onMine: () => _toggle(mine, other),
              onOther: () => _toggle(other, mine),
            ),
        ],
      ),
    );
  }
}

/// 顶部语言对：中文 ⇄ 泰语
class _PairBar extends StatelessWidget {
  const _PairBar({
    required this.mine,
    required this.other,
    required this.speak,
    required this.onTap,
  });

  final Language mine;
  final Language other;
  final bool speak;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget lang(Language l, Gradient g) => Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: g),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(l.nameZh,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );
    return Material(
      color: scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            children: [
              lang(mine, AppColors.mineGradient),
              Icon(Icons.sync_alt_rounded, color: scheme.primary, size: 20),
              lang(other, AppColors.otherGradient),
              Icon(Icons.expand_more_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.mine, required this.other});
  final Language? mine;
  final Language? other;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final notes = <String>[
      for (final l in [mine, other])
        if (l != null && !l.audio) '译成${l.nameZh}时只显示文字，不朗读',
    ];
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text('$n',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
            ],
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: [
        const Center(child: GradientCircle(icon: Icons.forum_rounded, size: 88)),
        const SizedBox(height: 20),
        const Text('面对面实时翻译',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('说一句，翻一句，自动朗读给对方听',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              children: [
                step(1, '点下方你的按钮，开始说话'),
                step(2, '说完停顿一下，自动翻译并朗读'),
                step(3, '对方点右边按钮回答；再点一次停止'),
              ],
            ),
          ),
        ),
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('ℹ️ $n',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          ),
      ],
    );
  }
}

/// 底部控制区：两个圆形麦克风按钮
class _ControlPanel extends StatelessWidget {
  const _ControlPanel({
    required this.mine,
    required this.other,
    required this.active,
    required this.playing,
    required this.onMine,
    required this.onOther,
  });

  final Language mine;
  final Language other;
  final Language? active;
  final bool playing;
  final VoidCallback onMine;
  final VoidCallback onOther;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final String status;
    if (playing) {
      status = '🔊 正在朗读译文…';
    } else if (active != null) {
      status = '正在听${active!.nameZh}… 说完停顿一下';
    } else {
      status = '点按钮开始说话';
    }
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              status,
              key: ValueKey(status),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active != null || playing
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _MicButton(
                lang: mine,
                caption: '我说',
                gradient: AppColors.mineGradient,
                active: active == mine,
                onTap: onMine,
              ),
              _MicButton(
                lang: other,
                caption: '对方说',
                gradient: AppColors.otherGradient,
                active: active == other,
                onTap: onOther,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MicButton extends StatefulWidget {
  const _MicButton({
    required this.lang,
    required this.caption,
    required this.gradient,
    required this.active,
    required this.onTap,
  });

  final Language lang;
  final String caption;
  final Gradient gradient;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<_MicButton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _MicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.active) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = widget.active ? AppColors.liveGradient : widget.gradient;
    const size = 80.0;
    Widget ring(double t) => Container(
          width: size + 40 * t,
          height: size + 40 * t,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.danger.withValues(alpha: 0.28 * (1 - t)),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 124,
          height: 124,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (widget.active)
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, __) => Stack(
                    alignment: Alignment.center,
                    children: [
                      ring(_pulse.value),
                      ring((_pulse.value + 0.5) % 1),
                    ],
                  ),
                ),
              GestureDetector(
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: g,
                    boxShadow: [
                      BoxShadow(
                        color: g.colors.first.withValues(alpha: 0.4),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(
                    widget.active ? Icons.stop_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                ),
              ),
            ],
          ),
        ),
        Text(
          widget.active ? '点击停止' : widget.lang.nativeName,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text('${widget.caption} · ${widget.lang.nameZh}',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ],
    );
  }
}

/// 一句话的气泡：我说的在右（紫色渐变），对方说的在左（白色卡片）。
class _Bubble extends StatelessWidget {
  const _Bubble({required this.item, required this.mine});
  final Utterance item;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = mine ? Colors.white : scheme.onSurface;
    final sub = mine
        ? Colors.white.withValues(alpha: 0.75)
        : scheme.onSurfaceVariant;
    const r = Radius.circular(22);
    const tail = Radius.circular(6);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () {
          if (item.translation.isEmpty) return;
          Clipboard.setData(ClipboardData(text: item.translation));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('译文已复制'), duration: Duration(seconds: 1)),
          );
        },
        child: Container(
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.84),
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(
            gradient: mine ? AppColors.mineGradient : null,
            color: mine ? null : scheme.surfaceContainerLowest,
            border: mine
                ? null
                : Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
            borderRadius: BorderRadius.only(
              topLeft: r,
              topRight: r,
              bottomLeft: mine ? r : tail,
              bottomRight: mine ? tail : r,
            ),
            boxShadow: [
              BoxShadow(
                color: (mine ? AppColors.brand : Colors.black)
                    .withValues(alpha: mine ? 0.22 : 0.04),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${item.from.nameZh} → ${item.to.nameZh}',
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600, color: sub)),
              const SizedBox(height: 4),
              Text(
                item.source.isEmpty ? '…' : item.source,
                textDirection:
                    item.from.rtl ? TextDirection.rtl : TextDirection.ltr,
                style: TextStyle(
                  color: item.sourceDone ? sub : sub.withValues(alpha: 0.6),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.translation.isEmpty ? '翻译中…' : item.translation,
                textDirection:
                    item.to.rtl ? TextDirection.rtl : TextDirection.ltr,
                style: TextStyle(
                  color: item.translationDone ? fg : fg.withValues(alpha: 0.7),
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
