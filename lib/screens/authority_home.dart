import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/leave_application.dart';
import '../services/audio_service.dart';
import '../services/leave_service.dart';
import '../theme.dart';
import '../widgets/header_card.dart';
import '../widgets/leave_status.dart';
import '../widgets/letter_view.dart';
import '../widgets/my_leave.dart';
import '../widgets/voice_player.dart';

/// For HODs, the Principal, the Registrar and admins. Opens on the requests waiting for them.
class AuthorityHome extends StatefulWidget {
  const AuthorityHome({super.key});

  @override
  State<AuthorityHome> createState() => _AuthorityHomeState();
}

class _AuthorityHomeState extends State<AuthorityHome> {
  final AudioService _audioService = AudioService();
  final LeaveService _leaveService = LeaveService();

  final _metadata = Supabase.instance.client.auth.currentUser?.userMetadata ?? {};
  late final _reviewLevel = {
    'Faculty': 1,
    'Associate Prof': 1,
    'Assistant Prof': 1,
    'HOD': 2,
    'Principal': 3,
    'Registrar': 4,
    'Admin': 100
  }[_metadata['title']] ?? (_metadata['role'] == 'admin' ? 100 : 1);

  int _tab = 0;

  /// Decided here a moment ago. Hidden straight away instead of after the next reload.
  final Set<String> _decidedIds = {};

  late final RealtimeChannel _channel;
  late Future<List<LeaveApplication>> _pendingFuture;
  late Future<List<Map<String, dynamic>>> _decidedFuture;

  @override
  void initState() {
    super.initState();
    _refresh();
    _channel = Supabase.instance.client
        .channel('authority_leave_applications')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'leave_applications',
            callback: (_) => _refresh())
        .subscribe();
  }

  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_channel);
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _pendingFuture = _leaveService.fetchApplicationsForAuthority(_reviewLevel)..ignore();
      _decidedFuture = _leaveService.fetchAuthorityHistory()..ignore();
    });
  }

  Future<void> _approve(LeaveApplication app) async {
    final sure = await confirm(
      context,
      title: "Approve ${app.name ?? 'this person'}'s leave?",
      text: '${app.type} leave, ${app.dates ?? 'dates not given'}. You cannot undo this.',
      action: 'Approve',
    );
    if (sure) await _decide(app, true);
  }

  Future<void> _reject(LeaveApplication app) async {
    var reason = '';
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text("Reject ${app.name ?? 'this person'}'s leave?"),
          content: TextField(
            autofocus: true,
            maxLength: 500,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Reason', helperText: '${app.name ?? 'The applicant'} will see this'),
            onChanged: (text) => setDialogState(() => reason = text.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.rose),
              onPressed: reason.isEmpty ? null : () => Navigator.pop(context, true),
              child: const Text('Reject'),
            ),
          ],
        ),
      ),
    );
    if (sure == true) await _decide(app, false, reason);
  }

  Future<void> _decide(LeaveApplication app, bool approve, [String? reason]) async {
    setState(() => _decidedIds.add(app.id));
    try {
      await _leaveService.decide(app.id, approve: approve, reason: reason);
      if (mounted) {
        showMessage(context, "${app.name ?? 'The applicant'}'s leave was ${approve ? 'approved' : 'rejected'}.");
      }
    } catch (e) {
      _decidedIds.remove(app.id);
      if (mounted) showMessage(context, 'Not saved. $e');
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<LeaveApplication>>(
        future: _pendingFuture,
        builder: (context, snapshot) {
          final waiting = snapshot.data?.where((app) => !_decidedIds.contains(app.id)).toList();
          final count = waiting?.length ?? 0;
          return Scaffold(
            appBar: HeaderCard.me(),
            // Keeps every tab alive: switching must not throw away a recording
            body: IndexedStack(
              index: _tab,
              children: [
                _buildToReview(waiting, snapshot.hasError),
                const MyLeave(),
                _buildDecided(),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (tab) {
                VoicePlayer.stop();
                setState(() => _tab = tab);
              },
              destinations: [
                NavigationDestination(
                  icon: Badge.count(
                    count: count,
                    isLabelVisible: count > 0,
                    backgroundColor: Brand.rose,
                    child: const Icon(Icons.inbox_rounded),
                  ),
                  label: 'To review',
                ),
                const NavigationDestination(icon: Icon(Icons.mic_rounded), label: 'My leave'),
                const NavigationDestination(icon: Icon(Icons.fact_check_rounded), label: 'Decided'),
              ],
            ),
          );
        },
      );

  // Always a list: pull-to-refresh only works on something that scrolls
  Widget _page(String heading, List<Widget> children) => RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(heading, style: Theme.of(context).textTheme.titleLarge),
            ),
            ...children,
          ],
        ),
      );

  static const _loading = Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));

  Widget _buildToReview(List<LeaveApplication>? waiting, bool failed) {
    if (failed) {
      return _page('To review', [
        Panel(child: Notice('Could not load the requests.', 'Check your internet connection.', onAction: _refresh)),
      ]);
    }
    if (waiting == null) return _page('To review', const [_loading]);
    if (waiting.isEmpty) {
      return _page('To review', const [
        Panel(child: Notice('Nothing to review', 'New requests appear here by themselves.')),
      ]);
    }
    return _page(waiting.length == 1 ? '1 request to review' : '${waiting.length} requests to review', [
      for (final app in waiting)
        Padding(
          key: ValueKey(app.id),
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildRequest(app),
        ),
    ]);
  }

  Widget _buildRequest(LeaveApplication app) {
    final text = Theme.of(context).textTheme;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(app.name ?? 'Unknown applicant', style: text.titleLarge!.copyWith(fontSize: 18)),
          Text(
            [app.title, app.dept].whereType<String>().join(', '),
            style: const TextStyle(color: Brand.muted),
          ),
          const SizedBox(height: 12),
          Text('${app.type} leave', style: text.titleMedium),
          Text(app.dates ?? 'Dates not given', style: text.bodyLarge),
          Text('Sent ${shortDate(app.createdAt)}', style: const TextStyle(color: Brand.muted)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: VoicePlayer(
                  id: app.blobName,
                  load: () async => UrlSource(await _audioService.getFreshSasUrl(app.blobName)),
                ),
              ),
              if (app.letter != null) ...[const SizedBox(width: 8), LetterButton(app.letter!)],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Brand.rose),
                  onPressed: () => _reject(app),
                  child: const Text('Reject'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: FilledButton(onPressed: () => _approve(app), child: const Text('Approve'))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDecided() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _decidedFuture,
        builder: (context, snapshot) {
          final decisions = snapshot.data;
          return _page('Decided by you', [
            if (snapshot.hasError)
              Panel(child: Notice('Could not load your decisions.', 'Check your internet connection.', onAction: _refresh))
            else if (decisions == null)
              _loading
            else if (decisions.isEmpty)
              const Panel(child: Notice('No decisions yet', 'Requests you approve or reject are listed here.'))
            else
              Panel(
                child: Column(
                  children: [
                    for (final (i, decision) in decisions.indexed) ...[
                      if (i > 0) const Divider(),
                      _buildDecision(decision),
                    ],
                  ],
                ),
              ),
          ]);
        },
      );

  Widget _buildDecision(Map<String, dynamic> decision) {
    final app = LeaveApplication.fromJson(decision['leave_applications']);
    final decidedAt = DateTime.parse(decision['decision_at']).toLocal();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(app.name ?? 'Unknown applicant', style: Theme.of(context).textTheme.titleMedium),
          Text(
            ['${app.type} leave', ?app.dates].join(', '),
            style: const TextStyle(color: Brand.muted),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: LeaveStatus(app)),
              Text(shortDate(decidedAt), style: const TextStyle(color: Brand.muted)),
              if (app.letter != null) ...[const SizedBox(width: 8), LetterButton(app.letter!)],
            ],
          ),
          if (app.isRejected && app.rejectionReason != null) RejectionReason(app.rejectionReason!),
        ],
      ),
    );
  }
}
