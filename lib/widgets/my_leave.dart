import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/leave_application.dart';
import '../services/audio_service.dart';
import '../theme.dart';
import 'LeaveHistoryList.dart';
import 'mic_recorder_card.dart';

/// Ask for leave, and see what happened to earlier requests. Everyone has this.
class MyLeave extends StatefulWidget {
  const MyLeave({super.key});

  @override
  State<MyLeave> createState() => _MyLeaveState();
}

class _MyLeaveState extends State<MyLeave> {
  final _audioService = AudioService();
  final _history = GlobalKey<LeaveHistoryListState>();
  final _sendTo = reviewerFor(Supabase.instance.client.auth.currentUser?.userMetadata?['title']);

  Future<bool> _submit(String path, String leaveType, DateTimeRange dates, String? speech) async {
    try {
      await _audioService.uploadAudio(path, leaveType: leaveType, dates: dates, speech: speech);
      if (mounted) showMessage(context, 'Request sent to $_sendTo.');
      _history.currentState?.refresh();
      return true;
    } catch (e) {
      if (mounted) showMessage(context, 'Not sent. Your recording is still here.\n$e');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: () async => _history.currentState?.refresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            MicRecorderCard(
              sendTo: _sendTo,
              onPreview: (path, type, dates) => _audioService.preview(path, leaveType: type, dates: dates),
              onSubmit: _submit,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 28, 0, 12),
              child: Text('Your requests', style: Theme.of(context).textTheme.titleLarge),
            ),
            LeaveHistoryList(key: _history),
          ],
        ),
      );
}
