import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

String clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Plays one recording. All of these share a single player, so two recordings
/// can never talk over each other.
class VoicePlayer extends StatefulWidget {
  /// Identifies the recording: its file name or path
  final String id;
  final Future<Source> Function() load;

  /// Just the button, for lists
  final bool compact;

  const VoicePlayer({super.key, required this.id, required this.load, this.compact = false});

  static final _player = AudioPlayer();
  static final _current = ValueNotifier<String?>(null);

  static Future<void> stop() async {
    if (_current.value == null) return;
    _current.value = null;
    await _player.stop();
  }

  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  final _player = VoicePlayer._player;
  final _current = VoicePlayer._current;
  late final List<StreamSubscription> _events;

  bool _loading = false;
  Duration _position = Duration.zero;
  Duration _length = Duration.zero;

  bool get _isMine => _current.value == widget.id;
  bool get _isPlaying => _isMine && _player.state == PlayerState.playing;

  @override
  void initState() {
    super.initState();
    _current.addListener(_onSwitch);
    void whenMine(VoidCallback update) {
      if (mounted && _isMine) setState(update);
    }

    _events = [
      _player.onDurationChanged.listen((d) => whenMine(() => _length = d)),
      _player.onPositionChanged.listen((p) => whenMine(() => _position = p)),
      _player.onPlayerStateChanged.listen((_) => whenMine(() {})),
      _player.onPlayerComplete.listen((_) {
        if (_isMine) _current.value = null;
      }),
    ];
  }

  @override
  void dispose() {
    _current.removeListener(_onSwitch);
    for (final event in _events) {
      event.cancel();
    }
    if (_isMine) {
      // Not VoicePlayer.stop(): the others may not rebuild while this one is being removed
      _player.stop();
      scheduleMicrotask(() {
        if (_isMine) _current.value = null;
      });
    }
    super.dispose();
  }

  void _onSwitch() {
    if (mounted) setState(() => _position = Duration.zero);
  }

  Future<void> _toggle() async {
    if (_isMine && !_loading) return _isPlaying ? _player.pause() : _player.resume();

    _current.value = widget.id;
    setState(() => _loading = true);
    try {
      final source = await widget.load();
      if (_isMine) await _player.play(source);
    } catch (e) {
      if (_isMine) _current.value = null;
      if (mounted) showMessage(context, 'Could not play the recording. $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _length == Duration.zero
        ? 0.0
        : (_position.inMilliseconds / _length.inMilliseconds).clamp(0.0, 1.0);

    final button = SizedBox.square(
      dimension: 48,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IconButton.filledTonal(
            tooltip: _isPlaying ? 'Pause' : 'Play recording',
            style: IconButton.styleFrom(backgroundColor: const Color(0xFFE6EEFE), foregroundColor: Brand.blue),
            onPressed: _loading ? null : _toggle,
            icon: Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 28),
          ),
          if (_loading || (widget.compact && _isMine))
            IgnorePointer(child: CircularProgressIndicator(strokeWidth: 3, value: _loading ? null : progress)),
        ],
      ),
    );
    if (widget.compact) return button;

    return Row(
      children: [
        button,
        Expanded(
          child: Slider(
            value: progress,
            semanticFormatterCallback: (_) => clock(_position),
            onChanged: _isMine && _length > Duration.zero ? (v) => _player.seek(_length * v) : null,
          ),
        ),
        Text(
          _length == Duration.zero ? 'Listen' : clock(_isMine ? _position : _length),
          style: const TextStyle(color: Brand.muted, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
