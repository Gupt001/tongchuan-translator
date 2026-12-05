import 'dart:async';
import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// 播放模型返回的译文语音（PCM 16bit 单声道）。
///
/// 每句话的语音片段先攒起来，句子结束时包装成 WAV 播放，按顺序排队。
/// [isPlaying] 在播放期间为 true —— 页面用它暂停麦克风上传，
/// 防止手机外放的译文被麦克风再次收进去。
class PcmPlayer {
  PcmPlayer({required this.sampleRate}) {
    _completeSub = _player.onPlayerComplete.listen((_) => _onClipDone());
  }

  final int sampleRate;
  final isPlaying = ValueNotifier<bool>(false);

  final _player = AudioPlayer();
  final _pending = BytesBuilder(copy: false);
  final _queue = <Uint8List>[];
  late final StreamSubscription<void> _completeSub;
  bool _busy = false;
  int _fileIndex = 0;
  Timer? _tail;

  void addChunk(Uint8List pcm) => _pending.add(pcm);

  /// 一句话的语音收齐了，加入播放队列
  void flush() {
    if (_pending.isEmpty) return;
    _queue.add(_pending.takeBytes());
    _playNext();
  }

  Future<void> stopAll() async {
    _queue.clear();
    _pending.clear();
    _tail?.cancel();
    try {
      await _player.stop();
    } catch (_) {}
    _busy = false;
    isPlaying.value = false;
  }

  Future<void> dispose() async {
    _tail?.cancel();
    await _completeSub.cancel();
    await _player.dispose();
    isPlaying.dispose();
  }

  Future<void> _playNext() async {
    if (_busy || _queue.isEmpty) return;
    _busy = true;
    _tail?.cancel();
    isPlaying.value = true;
    final pcm = _queue.removeAt(0);
    try {
      final file =
          File('${Directory.systemTemp.path}/zt_tts_${_fileIndex++ % 4}.wav');
      await file.writeAsBytes(_toWav(pcm), flush: true);
      await _player.play(DeviceFileSource(file.path));
    } catch (e) {
      debugPrint('播放失败: $e');
      _onClipDone();
    }
  }

  void _onClipDone() {
    _busy = false;
    if (_queue.isNotEmpty) {
      _playNext();
      return;
    }
    // 播完后稍等一下再恢复麦克风，避开扬声器余音
    _tail?.cancel();
    _tail = Timer(const Duration(milliseconds: 400), () {
      if (!_busy) isPlaying.value = false;
    });
  }

  Uint8List _toWav(Uint8List pcm) {
    final h = ByteData(44);
    void tag(int offset, String s) {
      for (var i = 0; i < 4; i++) {
        h.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    const le = Endian.little;
    tag(0, 'RIFF');
    h.setUint32(4, 36 + pcm.length, le);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    h.setUint32(16, 16, le); // fmt chunk 大小
    h.setUint16(20, 1, le); // PCM
    h.setUint16(22, 1, le); // 单声道
    h.setUint32(24, sampleRate, le);
    h.setUint32(28, sampleRate * 2, le); // 字节率
    h.setUint16(32, 2, le); // 块对齐
    h.setUint16(34, 16, le); // 位深
    tag(36, 'data');
    h.setUint32(40, pcm.length, le);
    return (BytesBuilder(copy: false)
          ..add(h.buffer.asUint8List())
          ..add(pcm))
        .takeBytes();
  }
}
