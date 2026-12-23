import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import '../config/constants.dart';

class AudioService {
  AudioRecorder? _recorderInstance;
  AudioPlayer? _playerInstance;
  FlutterTts? _ttsInstance;

  AudioRecorder get _recorder => _recorderInstance ??= AudioRecorder();
  AudioPlayer get _player => _playerInstance ??= AudioPlayer();
  FlutterTts get _tts => _ttsInstance ??= FlutterTts();

  StreamSubscription<Amplitude>? _amplitudeSub;
  StreamController<double>? _amplitudeController;
  StreamSubscription<void>? _playerCompleteSub;
  StreamSubscription<PlayerState>? _playerStateSub;
  Completer<void>? _playbackCompleter;
  Completer<void>? _ttsCompleter;
  bool _ttsInitialized = false;
  bool _isRecording = false;

  bool get isRecording => _isRecording;

  // ── Initialization ──────────────────────────────────────────────────────

  Future<void> initTts({String language = 'hi-IN'}) async {
    try {
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(0.50);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
      if (!_ttsInitialized) {
        _ttsInitialized = true;
        _tts.setCompletionHandler(() {
          if (_ttsCompleter != null && !_ttsCompleter!.isCompleted) {
            _ttsCompleter!.complete();
          }
        });
        _tts.setCancelHandler(() {
          if (_ttsCompleter != null && !_ttsCompleter!.isCompleted) {
            _ttsCompleter!.complete();
          }
        });
        _tts.setErrorHandler((_) {
          if (_ttsCompleter != null && !_ttsCompleter!.isCompleted) {
            _ttsCompleter!.complete();
          }
        });
      }
    } catch (e) {
      debugPrint('[AudioService] TTS init error: $e');
    }
  }

  // ── Recording ───────────────────────────────────────────────────────────

  /// Check microphone permission.
  Future<bool> hasPermission() => _recorder.hasPermission();

  /// Start recording. Returns amplitude stream (dBFS).
  Future<Stream<double>> startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) throw Exception('Microphone permission denied');

    String? path;
    if (!kIsWeb) {
      final tempDir = await getTemporaryDirectory();
      path =
          '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.wav';
    }

    await _recorder.start(
      RecordConfig(
        encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.wav,
        sampleRate: AppConstants.audioSampleRate,
        numChannels: 1,
      ),
      path: path ?? '',
    );

    _isRecording = true;

    // Stream amplitude in dBFS every 80ms
    await _amplitudeSub?.cancel();
    await _amplitudeController?.close();
    final controller = StreamController<double>.broadcast();
    _amplitudeController = controller;
    _amplitudeSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 80))
        .listen((amp) {
          if (!controller.isClosed) controller.add(amp.current);
        });

    return controller.stream;
  }

  /// Stop recording. Returns path to the audio file.
  Future<String?> stopRecording() async {
    _isRecording = false;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;
    await _amplitudeController?.close();
    _amplitudeController = null;
    final path = await _recorder.stop();
    return path;
  }

  // ── Playback ─────────────────────────────────────────────────────────────

  Future<void> playFile(String path) async {
    await stopPlayback();
    final source =
        (kIsWeb ||
            path.startsWith('http') ||
            path.startsWith('blob:') ||
            path.startsWith('data:'))
        ? UrlSource(path)
        : DeviceFileSource(path);

    final completer = Completer<void>();
    _playbackCompleter = completer;

    _playerCompleteSub = _player.onPlayerComplete.listen((_) {
      if (!completer.isCompleted) completer.complete();
    });
    _playerStateSub = _player.onPlayerStateChanged.listen((state) {
      if (state == PlayerState.stopped ||
          state == PlayerState.completed ||
          state == PlayerState.disposed) {
        if (!completer.isCompleted) completer.complete();
      }
    });

    try {
      await _player.play(source);
      await completer.future;
    } finally {
      await _playerCompleteSub?.cancel();
      _playerCompleteSub = null;
      await _playerStateSub?.cancel();
      _playerStateSub = null;
      if (identical(_playbackCompleter, completer)) {
        _playbackCompleter = null;
      }
    }
  }

  Future<void> stopPlayback() async {
    await _player.stop();
    if (_playbackCompleter != null && !_playbackCompleter!.isCompleted) {
      _playbackCompleter!.complete();
    }
  }

  // ── TTS Readback ─────────────────────────────────────────────────────────

  Future<void> stopTts() async {
    await _tts.stop();
    if (_ttsCompleter != null && !_ttsCompleter!.isCompleted) {
      _ttsCompleter!.complete();
    }
  }

  Future<void> stopAllAudio() async {
    try {
      await stopPlayback();
    } catch (_) {}
    try {
      await stopTts();
    } catch (_) {}
  }

  /// Speak text in any specified BCP-47 locale using Android/device TTS
  Future<void> speakText(
    String text, {
    String locale = 'hi-IN',
  }) async {
    try {
      await _speakAndWait(text, locale: locale);
    } catch (e) {
      debugPrint('[AudioService] TTS speak error: $e');
    }
  }

  Future<void> _speakAndWait(
    String text, {
    String locale = 'hi-IN',
  }) async {
    await stopTts();
    await initTts(language: locale);
    final completer = Completer<void>();
    _ttsCompleter = completer;
    try {
      final result = await _tts.speak(text);
      if (result is int && result == 0 && !completer.isCompleted) {
        completer.complete();
      }
      await completer.future;
    } finally {
      if (identical(_ttsCompleter, completer)) {
        _ttsCompleter = null;
      }
    }
  }

  // ── Disposal ─────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    await _amplitudeSub?.cancel();
    await _amplitudeController?.close();
    await _playerCompleteSub?.cancel();
    await _playerStateSub?.cancel();
    if (_playbackCompleter != null && !_playbackCompleter!.isCompleted) {
      _playbackCompleter!.complete();
    }
    if (_ttsCompleter != null && !_ttsCompleter!.isCompleted) {
      _ttsCompleter!.complete();
    }
    await _recorderInstance?.dispose();
    await _playerInstance?.dispose();
    await _ttsInstance?.stop();
  }
}
