import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:voiceleave/screens/login_screen.dart';

// Import the new services
import '../services/audio_service.dart';
import '../services/leave_service.dart';

import '../models/leave_application.dart';
import '../widgets/header_card.dart';
import '../widgets/mic_recorder_card.dart';
import '../widgets/LeaveHistoryList.dart';

class AuthorityHome extends StatefulWidget {
  const AuthorityHome({super.key});

  @override
  State<AuthorityHome> createState() => _AuthorityHomeState();
}

class _AuthorityHomeState extends State<AuthorityHome> {
  // Initialize new services
  final AudioService _audioService = AudioService();
  final LeaveService _leaveService = LeaveService();

  final user = Supabase.instance.client.auth.currentUser;
  late final metadata = user?.userMetadata ?? {};
  late final name = metadata['name'] ?? 'Faculty';
  late final title = metadata['title'] ?? '';
  late final dept = metadata['dept'] ?? '';

  bool _uploading = false;
  final Set<String> _processedIds = {};

  late final authLevel = {
    'Faculty': 1,
    'Associate Prof': 1,
    'Assistant Prof': 1,
    'HOD': 2,
    'Principal': 3,
    'Registrar': 4,
    'Admin': 100
  }[metadata['title']] ?? (metadata['role'] == 'admin' ? 100 : 1);


  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _playingId;
  Duration? _currentDuration;
  Duration? _currentPosition;
  late final RealtimeChannel _channel;
  
  final GlobalKey<LeaveHistoryListState> _historyKey = GlobalKey();

  late Future<List<LeaveApplication>> _pendingFuture;
  late Future<List<Map<String, dynamic>>> _historyFuture;

  @override
  void initState() {
    super.initState();
    _refreshData();

    _audioPlayer.onDurationChanged.listen((d) {
      if (mounted) setState(() => _currentDuration = d);
    });
    _audioPlayer.onPositionChanged.listen((p) {
      if (mounted) setState(() => _currentPosition = p);
    });
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingId = null);
    });

    _channel = Supabase.instance.client
        .channel('authority_leave_applications')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'leave_applications',
            callback: (payload) {
              if (mounted) _refreshData();
            })
        .subscribe();
  }

  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_channel);
    _audioPlayer.dispose();
    super.dispose();
  }

  void _refreshData() {
    setState(() {
      _pendingFuture = _leaveService.fetchApplicationsForAuthority(authLevel);
      // ignore(): a tab that isn't open yet has nobody listening for the error.
      // The tab still shows it once opened.
      _pendingFuture.ignore();
      _historyFuture = _leaveService.fetchAuthorityHistory()..ignore();
    });
  }

  Future<bool> _handleVoiceSubmit(String path, String leaveType, DateTimeRange dates) async {
    setState(() => _uploading = true);
    try {
      await _audioService.uploadAudio(path, leaveType: leaveType, dates: dates);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$leaveType Leave Request Sent!')),
        );
        _historyKey.currentState?.refresh();
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Not sent: $e\nYour recording is still here.')),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _handleReject(LeaveApplication app) async {
    var reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text("Reject ${app.name ?? 'this'}'s request?"),
          content: TextField(
            autofocus: true,
            maxLength: 500,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Reason', helperText: 'The applicant will see this'),
            onChanged: (text) => setDialogState(() => reason = text.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              onPressed: reason.isEmpty ? null : () => Navigator.pop(context, true),
              child: const Text('Reject request'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) await _handleDecision(app, false, reason);
  }

  Future<void> _handleDecision(LeaveApplication app, bool isGranted, [String? reason]) async {
    setState(() => _processedIds.add(app.id));

    try {
      await _leaveService.decide(app.id, approve: isGranted, reason: reason);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isGranted ? "Application Granted" : "Application Rejected")),
        );
      }
    } catch (e) {
      _processedIds.remove(app.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Action failed: $e")));
      }
    }
    if (mounted) _refreshData();
  }

  Future<void> _playVoice(LeaveApplication app) async {
    if (_playingId == app.id) {
      await _audioPlayer.stop();
      setState(() {
        _playingId = null;
        _currentDuration = null;
        _currentPosition = null;
      });
      return;
    }

    setState(() {
      _playingId = app.id;
      _currentDuration = null;
      _currentPosition = null;
    });
    try {
      final url = await _audioService.getFreshSasUrl(app.blobName);
      await _audioPlayer.play(UrlSource(url));
    } catch (e) {
      if (!mounted) return;
      setState(() => _playingId = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not play the recording: $e')));
    }
  }

  Future<void> _handleLogout(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await Supabase.instance.client.auth.signOut();
      if (context.mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen()),
              (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F7FB),
        body: NestedScrollView(
          headerSliverBuilder: (BuildContext context, bool innerBoxIsScrolled) {
            return [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    HeaderCard(
                      name: name,
                      title: title,
                      department: dept,
                      onLogout: () => _handleLogout(context),
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: MicRecorderCard(
                        isUploading: _uploading,
                        onSubmit: _handleVoiceSubmit,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverAppBarDelegate(
                  TabBar(
                    labelColor: Colors.indigo,
                    unselectedLabelColor: Colors.grey,
                    indicatorColor: Colors.indigo,
                    indicatorWeight: 3,
                    indicatorSize: TabBarIndicatorSize.tab,
                    isScrollable: true,
                    dividerColor: const Color(0xFFF6F7FB),
                    tabs: [
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [Icon(Icons.person_rounded), SizedBox(width: 8), Text("My Leaves")],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [Icon(Icons.pending_actions_rounded), SizedBox(width: 8), Text("Review Pending")],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [Icon(Icons.history_rounded), SizedBox(width: 8), Text("Decision History")],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ];
          },
          body: TabBarView(
            children: [
              SingleChildScrollView(child: LeaveHistoryList(key: _historyKey)),
              RefreshIndicator(onRefresh: () async => _refreshData(), child: _buildPendingList()),
              RefreshIndicator(onRefresh: () async => _refreshData(), child: _buildHistoryList()),
            ],
          ),
        ),
      ),
    );
  }

  // A list, not a Center: pull-to-refresh only works on something that scrolls
  Widget _emptyList(String text) => ListView(
        padding: const EdgeInsets.all(40),
        children: [Text(text, textAlign: TextAlign.center)],
      );

  Widget _buildPendingList() {
    return FutureBuilder<List<LeaveApplication>>(
      future: _pendingFuture,
      builder: (context, snapshot) {
        // Keep showing the old list while a refresh is running
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _emptyList("Could not load applications. Pull down to try again.");
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _emptyList("No pending applications");
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 10),
          itemCount: snapshot.data!.length,
          itemBuilder: (context, index) {
            final app = snapshot.data![index];
            return _ApprovalCard(
              app: app,
              isProcessed: _processedIds.contains(app.id),
              isPlaying: _playingId == app.id,
              currentDuration: _playingId == app.id ? _currentDuration : null,
              currentPosition: _playingId == app.id ? _currentPosition : null,
              onPlay: () => _playVoice(app),
              onGrant: () => _handleDecision(app, true),
              onReject: () => _handleReject(app),
            );
          },
        );
      },
    );
  }

  Widget _buildHistoryList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _historyFuture,
      builder: (context, snapshot) {
        // Keep showing the old list while a refresh is running
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _emptyList("Could not load your history. Pull down to try again.");
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _emptyList("No decision history found");
        }
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 10),
          itemCount: snapshot.data!.length,
          itemBuilder: (context, index) => _HistoryCard(data: snapshot.data![index]),
        );
      },
    );
  }
}

// --- SUB-WIDGETS (Unchanged structure, updated logic) ---

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverAppBarDelegate(this._tabBar);
  final TabBar _tabBar;
  @override double get minExtent => _tabBar.preferredSize.height;
  @override double get maxExtent => _tabBar.preferredSize.height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(color: const Color(0xFFF6F7FB), child: _tabBar);
  }
  @override bool shouldRebuild(_SliverAppBarDelegate oldDelegate) => false;
}

class _ApprovalCard extends StatelessWidget {
  final LeaveApplication app;
  final bool isPlaying;
  final bool isProcessed;
  final Duration? currentDuration;
  final Duration? currentPosition;
  final VoidCallback onPlay;
  final VoidCallback onGrant;
  final VoidCallback onReject;

  const _ApprovalCard({
    required this.app,
    required this.isPlaying,
    required this.isProcessed,
    this.currentDuration,
    this.currentPosition,
    required this.onPlay,
    required this.onGrant,
    required this.onReject,
  });

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    return "${twoDigits(d.inMinutes.remainder(60))}:${twoDigits(d.inSeconds.remainder(60))}";
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(app.name ?? "Unknown Applicant", style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("${app.title ?? ''} • ${app.dept ?? ''}"),
                  if (isPlaying && currentDuration != null && currentPosition != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        "${_formatDuration(currentPosition!)} / ${_formatDuration(currentDuration!)}",
                        style: const TextStyle(fontSize: 12, color: Colors.indigo, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              trailing: IconButton(
                icon: Icon(isPlaying ? Icons.stop_circle : Icons.play_circle_fill, size: 44, color: Colors.indigo),
                onPressed: onPlay,
              ),
            ),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${app.type} Leave\n${app.dates ?? 'Dates not given'}',
                    style: const TextStyle(fontWeight: FontWeight.w500, height: 1.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            isProcessed
                ? const Text("Processed", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic))
                : Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text("Reject"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onGrant,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text("Grant"),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final Map<String, dynamic> data;
  const _HistoryCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final app = LeaveApplication.fromJson(data['leave_applications']);
    final String decision = data['decision'] ?? 'processed';
    final DateTime date = DateTime.parse(data['decision_at']).toLocal();

    bool isGranted = decision.toLowerCase() == 'granted' || decision.toLowerCase() == 'approved';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: Icon(
          isGranted ? Icons.check_circle_rounded : Icons.cancel_rounded,
          color: isGranted ? Colors.green : Colors.red,
          size: 30,
        ),
        title: Text(app.name ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          '${app.type} Leave${app.dates == null ? '' : ' • ${app.dates}'}',
          'Decided ${date.day}/${date.month} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
          if (app.rejectionReason != null) 'Reason: ${app.rejectionReason}',
        ].join('\n')),
        trailing: Text(
          decision.toUpperCase(),
          style: TextStyle(
            color: isGranted ? Colors.green.shade700 : Colors.red.shade700,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}