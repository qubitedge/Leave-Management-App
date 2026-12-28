import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/leave_application.dart';
import '../services/audio_service.dart';
import '../services/leave_service.dart';

class LeaveHistoryList extends StatefulWidget {
  const LeaveHistoryList({super.key});

  @override
  State<LeaveHistoryList> createState() => LeaveHistoryListState();
}

// Renamed to public (removed underscore) so FacultyHome can use it with GlobalKey
class LeaveHistoryListState extends State<LeaveHistoryList> {
  final AudioPlayer _listAudioPlayer = AudioPlayer();
  final AudioService _audioService = AudioService();
  final LeaveService _leaveService = LeaveService();

  String? _currentlyPlayingId;
  bool _isLoadingAudio = false;
  Duration? _currentDuration;
  Duration? _currentPosition;

  // Store the future in a variable to allow refreshing
  late Future<List<LeaveApplication>> _applicationsFuture;
  late final RealtimeChannel _channel;

  @override
  void initState() {
    super.initState();
    _applicationsFuture = _leaveService.fetchMyApplications();

    _listAudioPlayer.onDurationChanged.listen((d) {
      if (mounted) setState(() => _currentDuration = d);
    });
    _listAudioPlayer.onPositionChanged.listen((p) {
      if (mounted) setState(() => _currentPosition = p);
    });
    _listAudioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _currentlyPlayingId = null);
    });

    _channel = Supabase.instance.client
        .channel('faculty_leave_applications')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'leave_applications',
            callback: (payload) {
              if (mounted) refresh();
            })
        .subscribe();
  }

  /// Public method to refresh the list from outside (e.g., from FacultyHome)
  void refresh() {
    setState(() {
      _applicationsFuture = _leaveService.fetchMyApplications();
    });
  }

  Future<void> _playApplicationAudio(LeaveApplication app) async {
    try {
      if (_currentlyPlayingId == app.id) {
        await _listAudioPlayer.stop();
        setState(() => _currentlyPlayingId = null);
        return;
      }

      setState(() {
        _isLoadingAudio = true;
        _currentlyPlayingId = app.id;
        _currentDuration = null;
        _currentPosition = null;
      });

      // Use new AudioService to get SAS URL
      final url = await _audioService.getFreshSasUrl(app.blobName);

      await _listAudioPlayer.play(UrlSource(url));

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Could not play the recording: $e")),
        );
        setState(() => _currentlyPlayingId = null);
      }
    } finally {
      if (mounted) setState(() => _isLoadingAudio = false);
    }
  }

  Future<void> _handleDelete(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Request'),
        content: const Text('Are you sure you want to delete this pending request?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _leaveService.deleteApplication(id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Application Deleted")));
          refresh();
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to delete: $e")));
      }
    }
  }

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    return "${twoDigits(d.inMinutes.remainder(60))}:${twoDigits(d.inSeconds.remainder(60))}";
  }

  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_channel);
    _listAudioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<LeaveApplication>>(
      future: _applicationsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(40.0),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(40.0),
            child: Column(
              children: [
                const Text("Could not load your applications."),
                TextButton(onPressed: refresh, child: const Text("Try again")),
              ],
            ),
          );
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(40.0),
            child: Center(child: Text("No leave applications found")),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: snapshot.data!.length,
          itemBuilder: (context, index) {
            final app = snapshot.data![index];
            final isPlaying = _currentlyPlayingId == app.id;

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: _getStatusColor(app.status).withOpacity(0.1),
                  child: Icon(Icons.record_voice_over, color: _getStatusColor(app.status)),
                ),
                title: Text("${app.type} Leave", style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (app.dates != null) Text(app.dates!),
                    Text("Current Level: ${app.levelTitle}"),
                    Text(
                      "${app.createdAt.day}/${app.createdAt.month}/${app.createdAt.year} • ${app.status.toUpperCase()}",
                      style: TextStyle(
                        fontSize: 12,
                        color: _getStatusColor(app.status),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (app.rejectionReason != null)
                      Text("Reason: ${app.rejectionReason}", style: TextStyle(color: Colors.red.shade700)),
                    if (isPlaying && _currentDuration != null && _currentPosition != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          "${_formatDuration(_currentPosition!)} / ${_formatDuration(_currentDuration!)}",
                          style: const TextStyle(fontSize: 12, color: Colors.indigo, fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (app.status.toLowerCase() == 'pending')
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        onPressed: () => _handleDelete(app.id),
                      ),
                    IconButton(
                  icon: _isLoadingAudio && isPlaying
                      ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                      : Icon(
                    isPlaying ? Icons.stop_circle : Icons.play_circle_fill,
                    size: 36,
                    color: Colors.indigo,
                  ),
                  onPressed: () => _playApplicationAudio(app),
                ),
              ],
            ),
              ),
            );
          },
        );
      },
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'pending':
        return Colors.orange;
      default:
        return Colors.blueGrey;
    }
  }
}