import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../languages.dart';
import 'settings.dart';

/// ---- 对外事件 ----
sealed class LiveEvent {}

/// 原文识别结果（done=false 为实时中间结果）
class SourceUpdate extends LiveEvent {
  SourceUpdate(this.itemId, this.text, this.done);
  final String itemId;
  final String text;
  final bool done;
}

/// 译文文本（sourceItemId 为对应原文的 id，可能为空）
class TranslationUpdate extends LiveEvent {
  TranslationUpdate(this.sourceItemId, this.text, this.done);
  final String? sourceItemId;
  final String text;
  final bool done;
}

/// 译文语音片段（PCM 16bit 单声道，采样率见 LiveTranslator.outputSampleRate）
class AudioChunk extends LiveEvent {
  AudioChunk(this.pcm);
  final Uint8List pcm;
}

/// 一句译文语音结束
class AudioDone extends LiveEvent {}

class LiveError extends LiveEvent {
  LiveError(this.message);
  final String message;
}

/// 连接已关闭
class LiveClosed extends LiveEvent {}

class LiveException implements Exception {
  LiveException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 阿里云百炼 qwen3.5-livetranslate-flash-realtime 实时同传客户端。
///
/// 流程：连接 WebSocket → session.update 配置源语言/目标语言 →
/// 持续发送 16kHz PCM 麦克风音频 → 服务端自动断句（server_vad），
/// 返回原文、译文和译文语音。
class LiveTranslator {
  LiveTranslator(this.settings);

  /// 输出语音采样率（PCM 16bit 单声道）
  static const outputSampleRate = 24000;

  /// 输入语音采样率
  static const inputSampleRate = 16000;

  final AppSettings settings;

  WebSocket? _ws;
  final _events = StreamController<LiveEvent>.broadcast();
  Completer<void>? _updated;
  Completer<void>? _finished;
  bool _closing = false;
  int _seq = 0;
  String? _currentSourceItem;

  /// 译文 item id → 原文 item id
  final _assistantToSource = <String, String>{};

  Stream<LiveEvent> get events => _events.stream;
  bool get isOpen => _ws != null;

  /// [speak] 为 false 时只要文字译文，不生成语音（语音输出是主要费用来源）
  Future<void> start({
    required Language from,
    required Language to,
    bool speak = true,
  }) async {
    try {
      _ws = await WebSocket.connect(
        settings.connectUrl,
        headers: {'Authorization': 'Bearer ${settings.apiKey.trim()}'},
      ).timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw LiveException('连接超时，请检查网络');
    } on WebSocketException catch (e) {
      throw LiveException('连接被拒绝：${e.message}\n请检查 API Key 和服务地址是否正确');
    } on SocketException {
      throw LiveException('网络连接失败，请检查网络');
    }

    _closing = false;
    _ws!.listen(
      _onData,
      onDone: _onDone,
      onError: (Object e) => _emit(LiveError('连接出错：$e')),
      cancelOnError: false,
    );

    // 专有词表：我说时用 我→对方，对方说时反过来用 对方→我
    final mine = settings.glossaryMineToOther;
    final phrases = from == settings.myLang
        ? mine
        : {for (final e in mine.entries) e.value: e.key};

    _updated = Completer<void>();
    _send({
      'type': 'session.update',
      'session': {
        // 关闭朗读或仅文字语言：只要文字，不生成语音（省费用）
        'modalities': (speak && to.audio) ? ['text', 'audio'] : ['text'],
        if (settings.voice.trim().isNotEmpty) 'voice': settings.voice.trim(),
        'input_audio_format': 'pcm',
        'sample_rate': inputSampleRate,
        'output_audio_format': 'pcm',
        'input_audio_transcription': {
          'model': 'qwen3-asr-flash-realtime',
          'language': from.code,
        },
        // 服务端自动断句：停顿 0.8 秒认为一句话说完
        'turn_detection': {
          'type': 'server_vad',
          'threshold': 0.2,
          'silence_duration_ms': 800,
        },
        'translation': {
          'language': to.code,
          if (phrases.isNotEmpty) 'corpus': {'phrases': phrases},
        },
      },
    });

    try {
      await _updated!.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      await _forceClose();
      throw LiveException('会话初始化超时');
    } on LiveException {
      await _forceClose();
      rethrow;
    }
  }

  /// 发送一段麦克风 PCM 音频（16kHz/16bit/单声道）
  void appendAudio(Uint8List pcm) {
    if (_ws == null || _closing || pcm.isEmpty) return;
    _send({'type': 'input_audio_buffer.append', 'audio': base64Encode(pcm)});
  }

  /// 结束会话：等服务端把最后一句翻完再断开
  Future<void> stop() async {
    if (_ws == null) return;
    _closing = true;
    _finished = Completer<void>();
    try {
      _send({'type': 'session.finish'});
      await _finished!.future.timeout(const Duration(seconds: 6));
    } catch (_) {
      // 超时就直接断开
    }
    await _forceClose();
  }

  Future<void> dispose() async {
    await _forceClose();
    await _events.close();
  }

  // ---------------- 内部 ----------------

  Future<void> _forceClose() async {
    final ws = _ws;
    _ws = null;
    _closing = true;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }
  }

  void _send(Map<String, dynamic> event) {
    final ws = _ws;
    if (ws == null) return;
    ws.add(jsonEncode({'event_id': 'event_${_seq++}', ...event}));
  }

  void _emit(LiveEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  void _onDone() {
    final ws = _ws;
    final unexpected = !_closing;
    _ws = null;
    if (_updated != null && !_updated!.isCompleted) {
      _updated!.completeError(LiveException(
          '连接被关闭${ws?.closeReason != null ? '：${ws!.closeReason}' : ''}'));
    }
    if (_finished != null && !_finished!.isCompleted) _finished!.complete();
    if (unexpected) {
      final reason = ws?.closeReason;
      _emit(LiveError(
          '连接已断开${reason != null && reason.isNotEmpty ? '：$reason' : ''}'));
    }
    _emit(LiveClosed());
  }

  String _sourceId(Map<String, dynamic> e) {
    final id = e['item_id'] as String?;
    if (id != null) return id;
    return _currentSourceItem ??= 'u${_seq++}';
  }

  String? _sourceFor(Map<String, dynamic> e) {
    final id = e['item_id'] as String?;
    return id == null ? null : _assistantToSource[id];
  }

  void _onData(dynamic raw) {
    if (raw is! String) return;
    final Map<String, dynamic> e;
    try {
      e = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    switch (e['type'] as String? ?? '') {
      case 'session.updated':
        if (_updated != null && !_updated!.isCompleted) _updated!.complete();

      case 'session.finished':
        if (_finished != null && !_finished!.isCompleted) _finished!.complete();

      case 'input_audio_buffer.speech_started':
        _currentSourceItem = e['item_id'] as String? ?? 'u${_seq++}';

      // 原文：text 为已确认部分，stash 为尚未确认的部分
      case 'conversation.item.input_audio_transcription.text':
        _emit(SourceUpdate(
            _sourceId(e), '${e['text'] ?? ''}${e['stash'] ?? ''}', false));

      case 'conversation.item.input_audio_transcription.completed':
        _emit(SourceUpdate(_sourceId(e), '${e['transcript'] ?? ''}', true));

      case 'conversation.item.input_audio_transcription.failed':
        _emit(LiveError('语音识别失败：${e['error']?['message'] ?? '未知错误'}'));

      // 记录译文与原文的对应关系
      case 'conversation.item.created':
        final item = e['item'];
        if (item is Map && item['role'] == 'assistant') {
          final prev = (e['previous_item_id'] ?? item['previous_item_id']);
          final id = item['id'];
          if (prev is String && id is String) _assistantToSource[id] = prev;
        }

      case 'response.audio_transcript.text' || 'response.text.text':
        _emit(TranslationUpdate(
            _sourceFor(e), '${e['text'] ?? ''}${e['stash'] ?? ''}', false));

      case 'response.audio_transcript.done':
        _emit(TranslationUpdate(_sourceFor(e), '${e['transcript'] ?? ''}', true));

      case 'response.text.done':
        _emit(TranslationUpdate(_sourceFor(e), '${e['text'] ?? ''}', true));

      case 'response.audio.delta':
        final d = e['delta'];
        if (d is String && d.isNotEmpty) {
          try {
            _emit(AudioChunk(base64Decode(d)));
          } catch (_) {}
        }

      case 'response.audio.done':
        _emit(AudioDone());

      case 'error':
        final err = e['error'];
        final msg = err is Map ? (err['message'] ?? err['code']) : err;
        final ex = LiveException('服务端错误：${msg ?? '未知错误'}');
        if (_updated != null && !_updated!.isCompleted) {
          _updated!.completeError(ex);
        } else {
          _emit(LiveError(ex.message));
        }
    }
  }
}
