import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/leave_application.dart';
import '../services/audio_service.dart';
import '../services/leave_service.dart';
import '../theme.dart';
import 'leave_status.dart';
import 'letter_view.dart';
import 'voice_player.dart';

class LeaveHistoryList extends StatefulWidget {
  const LeaveHistoryList({super.key});

  @override
  State<LeaveHistoryList> createState() => LeaveHistoryListState();
}

class LeaveHistoryListState extends State<LeaveHistoryList> {
  final AudioService _audioService = AudioService();
  final LeaveService _leaveService = LeaveService();

  late Future<List<LeaveApplication>> _applicationsFuture;
  late final RealtimeChannel _channel;

  @override
  void initState() {
    super.initState();
    _applicationsFuture = _leaveService.fetchMyApplications();
    _channel = Supabase.instance.client
        .channel('faculty_leave_applications')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'leave_applications',
            callback: (_) => refresh())
        .subscribe();
  }

  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_channel);
    super.dispose();
  }

  void refresh() {
    if (!mounted) return;
    setState(() => _applicationsFuture = _leaveService.fetchMyApplications());
  }

  Future<void> _delete(LeaveApplication app) async {
    final sure = await confirm(
      context,
      title: 'Delete this request?',
      text: 'Your ${app.type.toLowerCase()} leave request is withdrawn and its recording can no longer be played.',
      action: 'Delete',
      danger: true,
    );
    if (!sure) return;
    try {
      await _leaveService.deleteApplication(app.id);
      if (mounted) showMessage(context, 'Request deleted.');
    } catch (e) {
      if (mounted) showMessage(context, 'Not deleted. $e');
    }
    refresh();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<LeaveApplication>>(
        future: _applicationsFuture,
        builder: (context, snapshot) {
          final apps = snapshot.data;
          if (snapshot.hasError) {
            return Panel(
              child: Notice(
                'Could not load your requests.',
                'Check your internet connection.',
                onAction: refresh,
              ),
            );
          }
          if (apps == null) {
            return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
          }
          if (apps.isEmpty) {
            return const Panel(
              child: Notice('No requests yet', 'Tap the microphone above to send your first one.'),
            );
          }
          return Panel(
            child: Column(
              children: [
                for (final (i, app) in apps.indexed) ...[
                  if (i > 0) const Divider(),
                  _buildRow(context, app),
                ],
              ],
            ),
          );
        },
      );

  Widget _buildRow(BuildContext context, LeaveApplication app) => Padding(
        key: ValueKey(app.id),
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${app.type} leave', style: Theme.of(context).textTheme.titleMedium),
                  Text(app.dates ?? 'Sent ${shortDate(app.createdAt)}', style: const TextStyle(color: Brand.muted)),
                  const SizedBox(height: 6),
                  LeaveStatus(app),
                  if (app.isRejected && app.rejectionReason != null) RejectionReason(app.rejectionReason!),
                ],
              ),
            ),
            if (app.isPending)
              IconButton(
                tooltip: 'Delete request',
                icon: const Icon(Icons.delete_outline_rounded, color: Brand.muted),
                onPressed: () => _delete(app),
              ),
            if (app.letter != null) LetterButton(app.letter!),
            const SizedBox(width: 4),
            VoicePlayer(
              compact: true,
              id: app.blobName,
              load: () async => UrlSource(await _audioService.getFreshSasUrl(app.blobName)),
            ),
          ],
        ),
      );
}
