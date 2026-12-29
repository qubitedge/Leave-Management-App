import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../models/leave_application.dart';
import '../models/leave_letter.dart';
import '../theme.dart';
import 'letter_view.dart';
import 'voice_player.dart';

/// Record, choose the type and dates, read the letter, then send. One step after another, in one place.
class MicRecorderCard extends StatefulWidget {
  /// The speech service refuses more than 30 seconds, so recordings stop just before
  static const limit = Duration(seconds: 29);

  /// Turns the recording into a letter, without sending anything
  final Future<LetterPreview> Function(String path, String leaveType, DateTimeRange dates) onPreview;

  /// Returns true once the request is safely sent. The recording is kept until then.
  /// Without [speech] only the voice is sent.
  final Future<bool> Function(String path, String leaveType, DateTimeRange dates, String? speech) onSubmit;

  /// Who the request goes to, such as "HOD"
  final String sendTo;

  const MicRecorderCard({super.key, required this.onPreview, required this.onSubmit, required this.sendTo});

  @override
  State<MicRecorderCard> createState() => _MicRecorderCardState();
}

class _MicRecorderCardState extends State<MicRecorderCard> {
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _ticker;

  /// How loud the voice was, 0 to 1, ten times a second
  final List<double> _loudness = [];

  String? _path;
  String? _type;
  DateTimeRange? _dates;

  /// Belongs to exactly this recording, type and dates. Changing any of them drops it.
  LetterPreview? _preview;
  String? _previewError;

  bool _busy = false;

  bool get _isRecording => _ticker != null;
  Duration get _left => MicRecorderCard.limit - _tick * (_ticker?.tick ?? 0);

  static const _tick = Duration(milliseconds: 100);

  @override
  void dispose() {
    _ticker?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Allow microphone access to record your request.'),
          action: SnackBarAction(label: 'Settings', onPressed: openAppSettings),
        ),
      );
      return;
    }
    await VoicePlayer.stop();
    final dir = await getTemporaryDirectory();
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
    );
    if (!mounted) return;
    _loudness.clear();
    _ticker?.cancel();
    setState(() {
      _path = null;
      _dropPreview();
      _ticker = Timer.periodic(_tick, (_) => _left > Duration.zero ? _measure() : _stop());
    });
  }

  Future<void> _measure() async {
    final decibels = (await _recorder.getAmplitude()).current;
    if (!mounted || !_isRecording) return;
    // Speech is roughly -45 to 0 dB
    setState(() => _loudness.add(((decibels + 45) / 45).clamp(0.0, 1.0)));
  }

  Future<void> _stop() async {
    // A second tap would get no file back and lose the recording
    if (_ticker?.isActive != true) return;
    _ticker!.cancel();
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() {
      _ticker = null;
      _path = path;
    });
  }

  Future<void> _recordAgain() async {
    final sure = await confirm(
      context,
      title: 'Record again?',
      text: 'Your new recording replaces this one.',
      action: 'Record again',
    );
    if (sure) await _start();
  }

  Future<void> _chooseDates() async {
    final now = DateTime.now();
    final dates = await showDateRangePicker(
      context: context,
      initialDateRange: _dates,
      // Sick leave is often filed afterwards
      firstDate: DateUtils.dateOnly(now.subtract(const Duration(days: 60))),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'For one day, tap it twice',
      saveText: 'Done',
    );
    if (dates == null || !mounted) return;
    setState(() {
      _dates = dates;
      _dropPreview();
    });
  }

  void _dropPreview() => _preview = _previewError = null;

  void _clear() {
    _path = _type = _dates = null;
    _dropPreview();
  }

  Future<void> _readLetter() async {
    await VoicePlayer.stop();
    if (_preview == null) {
      setState(() {
        _busy = true;
        _previewError = null;
      });
      try {
        _preview = await widget.onPreview(_path!, _type!, _dates!);
      } catch (e) {
        _previewError = e is String ? e : 'Check your internet connection.';
      }
      if (!mounted) return;
      setState(() => _busy = false);
    }
    final preview = _preview;
    if (preview == null || !mounted) return;

    final choice = await reviewLetter(context, preview.letter, sendTo: widget.sendTo);
    if (!mounted) return;
    switch (choice) {
      case LetterChoice.send:
        await _send(preview.speech);
      case LetterChoice.recordAgain:
        await _recordAgain();
      case LetterChoice.delete:
        await _delete();
      case null:
    }
  }

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      title: 'Delete this recording?',
      text: 'Nothing is sent to the ${widget.sendTo}.',
      action: 'Delete',
      danger: true,
    );
    if (sure && mounted) setState(_clear);
  }

  Future<void> _send(String? speech) async {
    setState(() => _busy = true);
    await VoicePlayer.stop();
    final sent = await widget.onSubmit(_path!, _type!, _dates!, speech);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (sent) _clear();
    });
  }

  @override
  Widget build(BuildContext context) => _path == null ? _buildRecorder(context) : _buildDetails(context);

  Widget _buildRecorder(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      decoration: BoxDecoration(color: Brand.seal, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Request leave', style: text.titleLarge!.copyWith(color: Colors.white)),
          const SizedBox(height: 4),
          const Text(
            'Say why you need leave, in Telugu or English. It becomes a letter that you read before sending.',
            style: TextStyle(color: Color(0xFFD6DFFA)),
          ),
          const SizedBox(height: 20),
          ExcludeSemantics(
            child: SizedBox(height: 56, child: CustomPaint(painter: _VoiceWave(_loudness, _loudness.length))),
          ),
          const SizedBox(height: 20),
          Center(
            child: IconButton.filled(
              tooltip: _isRecording ? 'Stop recording' : 'Start recording',
              onPressed: _isRecording ? _stop : _start,
              iconSize: 44,
              style: IconButton.styleFrom(
                fixedSize: const Size(96, 96),
                backgroundColor: _isRecording ? Brand.rose : Colors.white,
                foregroundColor: _isRecording ? Colors.white : Brand.seal,
              ),
              icon: Icon(_isRecording ? Icons.stop_rounded : Icons.mic_rounded),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isRecording ? '${clock(_left)} left  Tap to finish' : 'Tap to record',
            textAlign: TextAlign.center,
            style: text.titleMedium!.copyWith(
              color: Colors.white,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetails(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final path = _path!;
    final ready = _type != null && _dates != null;
    final dates = _dates == null ? null : leaveDates(_dates!.start, _dates!.end);

    return Panel(
      padding: const EdgeInsets.all(20),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Your recording', style: text.titleMedium)),
                TextButton(onPressed: _recordAgain, child: const Text('Record again')),
              ],
            ),
            VoicePlayer(id: path, load: () async => DeviceFileSource(path)),
            const SizedBox(height: 20),
            Text('Type of leave', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final type in const ['Casual', 'Medical', 'Vacation'])
                  ChoiceChip(
                    label: Text(type),
                    selected: _type == type,
                    onSelected: (_) => setState(() {
                      _type = type;
                      _dropPreview();
                    }),
                    showCheckmark: false,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    selectedColor: Brand.blue,
                    labelStyle: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontWeight: FontWeight.w600,
                      color: _type == type ? Colors.white : Brand.ink,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Dates', style: text.titleMedium),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _chooseDates,
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: dates == null ? Brand.blue : Brand.ink,
              ),
              icon: const Icon(Icons.calendar_today_rounded, size: 20),
              label: Text(dates ?? 'Choose dates'),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: ready ? _readLetter : null,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white, semanticsLabel: 'Please wait'),
                    )
                  : const Text('Preview letter'),
            ),
            if (_previewError != null) ...[
              const SizedBox(height: 12),
              Text(_previewError!, textAlign: TextAlign.center, style: const TextStyle(color: Brand.rose)),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => _send(null), child: const Text('Send voice only')),
            ],
            if (!ready)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Choose the type and dates to see your letter.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Brand.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Draws the person's own voice as it is recorded, newest on the right.
/// A flat line while speaking means the microphone can't hear them.
class _VoiceWave extends CustomPainter {
  final List<double> loudness;

  /// The list is changed in place, so its length tells whether to draw again
  final int count;
  _VoiceWave(this.loudness, this.count);

  @override
  void paint(Canvas canvas, Size size) {
    const step = 7.0;
    final paint = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final bars = size.width ~/ step;
    for (var i = 0; i < bars; i++) {
      final at = count - 1 - i;
      final level = at < 0 ? 0.0 : loudness[at];
      paint.color = at < 0 ? const Color(0x55FFFFFF) : Colors.white;
      final x = size.width - step / 2 - i * step;
      final half = max(0.5, level * (size.height - 4) / 2);
      canvas.drawLine(Offset(x, size.height / 2 - half), Offset(x, size.height / 2 + half), paint);
    }
  }

  @override
  bool shouldRepaint(_VoiceWave old) => old.count != count;
}
