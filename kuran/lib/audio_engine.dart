import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// Android'in kendi oynatıcısıyla çalışan, ekran kapalıyken de devam eden ses motoru.
/// Okuma (ayetten ayete) ve hafızlık (tekrar, tur, bekleme) için aynı sırayı kullanır.
class AudioEngine {
  AudioEngine(this.emit) {
    player.playingStream.listen((playing) {
      if (items.isNotEmpty && !_done && !inTts) _emit(playing ? 'playing' : 'paused');
    });
    _initTts();
  }

  final FlutterTts tts = FlutterTts();
  bool mealOn = false;
  String voice = '';
  String voiceLocale = 'tr-TR';
  double rate = 0.45;
  double pitch = 0.85;
  bool inTts = false;
  bool _paused = false;
  Completer<void>? _ttsDone;
  Completer<void>? _resume;

  Future<void> _initTts() async {
    void done() {
      final c = _ttsDone;
      if (c != null && !c.isCompleted) c.complete();
    }
    tts.setCompletionHandler(done);
    tts.setCancelHandler(done);
    tts.setErrorHandler((_) => done());
    try {
      await tts.awaitSpeakCompletion(false);
      await tts.setLanguage('tr-TR');
    } catch (_) {}
  }

  Future<void> _applyTts() async {
    try {
      await tts.setLanguage(voiceLocale.isEmpty ? 'tr-TR' : voiceLocale);
      if (voice.isNotEmpty) {
        await tts.setVoice({'name': voice, 'locale': voiceLocale.isEmpty ? 'tr-TR' : voiceLocale});
      }
      await tts.setSpeechRate(rate);
      await tts.setPitch(pitch);
    } catch (_) {}
  }

  /// Telefondaki Türkçe sesleri listeler.
  Future<List<Map<String, String>>> voices() async {
    try {
      final list = await tts.getVoices;
      final out = <Map<String, String>>[];
      for (final v in (list as List)) {
        final m = Map<String, dynamic>.from(v as Map);
        final loc = '${m['locale'] ?? ''}';
        if (loc.toLowerCase().startsWith('tr')) {
          out.add({'name': '${m['name'] ?? ''}', 'locale': loc});
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  /// Ayar ekranındaki "Dene" düğmesi için.
  Future<void> test(Map<String, dynamic> m) async {
    _readTts(m);
    await _applyTts();
    await tts.stop();
    await tts.speak('${m['text'] ?? 'Rahmân ve Rahîm olan Allah\'ın adıyla.'}');
  }

  void _readTts(Map<String, dynamic> t) {
    voice = '${t['voice'] ?? ''}';
    voiceLocale = '${t['locale'] ?? 'tr-TR'}';
    rate = (t['rate'] as num?)?.toDouble() ?? 0.45;
    pitch = (t['pitch'] as num?)?.toDouble() ?? 0.85;
  }

  Future<void> _speak(String text, int my) async {
    if (text.trim().isEmpty) return;
    while (my == _token) {
      inTts = true;
      _emit(_paused ? 'paused' : 'playing');
      if (!_paused) {
        final c = Completer<void>();
        _ttsDone = c;
        _wait = c;
        try {
          await tts.speak(text);
        } catch (_) {
          if (!c.isCompleted) c.complete();
        }
        await c.future;
      }
      if (my != _token) break;
      if (_paused) {
        final r = Completer<void>();
        _resume = r;
        _wait = r;
        await r.future;
        continue;
      }
      break;
    }
    inTts = false;
  }

  final void Function(Map<String, dynamic>) emit;
  final AudioPlayer player = AudioPlayer();

  List<Map<String, dynamic>> items = [];
  int per = 1;
  int rounds = 1;
  int k = 0;
  int rep = 0;
  int round = 0;
  String gap = '0';
  double spd = 1;
  bool inGap = false;
  bool _done = false;
  int _token = 0;
  Completer<void>? _wait;

  void _emit(String state) =>
      emit({'state': state, 'k': k, 'rep': rep, 'round': round, 'gap': inGap, 'tts': inTts});

  Future<void> command(Map<String, dynamic> m) async {
    final cmd = m['cmd'];
    if (cmd == 'start') {
      items = ((m['items'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (items.isEmpty) return;
      per = (m['per'] as num?)?.toInt() ?? 1;
      if (per < 1) per = 1;
      rounds = (m['rounds'] as num?)?.toInt() ?? 1;
      gap = '${m['gap'] ?? '0'}';
      spd = (m['spd'] as num?)?.toDouble() ?? 1;
      final t = m['tts'];
      if (t is Map) {
        final tm = Map<String, dynamic>.from(t);
        mealOn = tm['on'] == true;
        _readTts(tm);
        await _applyTts();
      } else {
        mealOn = false;
      }
      _paused = false;
      k = ((m['k'] as num?)?.toInt() ?? 0).clamp(0, items.length - 1);
      rep = 0;
      round = 0;
      _restart();
    } else if (cmd == 'pause') {
      _paused = true;
      if (inTts) {
        await tts.stop();
        _emit('paused');
      }
      await player.pause();
    } else if (cmd == 'resume') {
      _paused = false;
      final r = _resume;
      if (r != null && !r.isCompleted) r.complete();
      if (items.isNotEmpty && !inTts) player.play();
      if (inTts) _emit('playing');
    } else if (cmd == 'stop') {
      _token++;
      _cancelWait();
      if (inTts) await tts.stop();
      inTts = false;
      items = [];
      inGap = false;
      await player.stop();
    } else if (cmd == 'next') {
      if (items.isEmpty) return;
      rep = 0;
      k = (k + 1) % items.length;
      _restart();
    } else if (cmd == 'prev') {
      if (items.isEmpty) return;
      rep = 0;
      k = k > 0 ? k - 1 : 0;
      _restart();
    } else if (cmd == 'jump') {
      if (items.isEmpty) return;
      rep = 0;
      k = ((m['k'] as num?)?.toInt() ?? 0).clamp(0, items.length - 1);
      _restart();
    }
  }

  void _restart() {
    _token++;
    _cancelWait();
    if (inTts) tts.stop();
    inTts = false;
    _paused = false;
    _done = false;
    inGap = false;
    _run(_token);
  }

  void _cancelWait() {
    final w = _wait;
    if (w != null && !w.isCompleted) w.complete();
  }

  Future<void> _waitEnd() async {
    final c = Completer<void>();
    _wait = c;
    final sub = player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed && !c.isCompleted) c.complete();
    });
    await c.future;
    await sub.cancel();
  }

  Future<void> _run(int my) async {
    while (my == _token) {
      final it = items[k];
      final title = (it['title'] as String?) ?? '';
      final sub = (it['sub'] as String?) ?? '';
      inGap = false;
      try {
        await player.setSpeed(spd);
        await player.setAudioSource(AudioSource.uri(
          Uri.parse(it['url'] as String),
          tag: MediaItem(id: 'a${it['i']}-$round-$rep', title: title, album: sub, artist: sub),
        ));
      } catch (e) {
        if (my == _token) emit({'state': 'error', 'k': k, 'rep': rep, 'round': round, 'gap': false});
        return;
      }
      if (my != _token) return;
      _emit('playing');
      player.play();
      await _waitEnd();
      if (my != _token) return;

      final durMs = player.duration?.inMilliseconds ?? 5000;
      var g = gap == 'echo'
          ? Duration(milliseconds: (durMs / spd).round() + 700)
          : Duration(seconds: int.tryParse(gap) ?? 0);
      if (g > const Duration(seconds: 175)) g = const Duration(seconds: 175);
      if (g > Duration.zero) {
        inGap = true;
        try {
          await player.setSpeed(1);
          await player.setAudioSource(ClippingAudioSource(
            child: AudioSource.asset('assets/silence.wav'),
            start: Duration.zero,
            end: g,
            tag: MediaItem(
              id: 'g$k-$round-$rep',
              title: gap == 'echo' ? 'Sıra sende: ezberden oku' : 'Kısa ara',
              album: title,
              artist: sub,
            ),
          ));
          if (my != _token) return;
          _emit('playing');
          player.play();
          await _waitEnd();
        } catch (_) {
          await Future<void>.delayed(g);
        }
        if (my != _token) return;
        inGap = false;
      }

      if (mealOn && rep >= per - 1) {
        await _speak('${it['meal'] ?? ''}', my);
        if (my != _token) return;
      }
      rep++;
      if (rep < per) continue;
      rep = 0;
      k++;
      if (k >= items.length) {
        k = 0;
        round++;
        if (rounds > 0 && round >= rounds) {
          _done = true;
          k = items.length - 1;
          rep = per - 1;
          round = rounds - 1;
          emit({'state': 'done', 'k': k, 'rep': rep, 'round': round, 'gap': false});
          await player.stop();
          return;
        }
      }
    }
  }
}
