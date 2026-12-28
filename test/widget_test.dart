import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voiceleave/models/leave_application.dart';
import 'package:voiceleave/services/auth_service.dart';
import 'package:voiceleave/widgets/mic_recorder_card.dart';

void main() {
  test('a bare 10-digit number is tried with +91 first', () {
    expect(AuthService.phoneCandidates('98765 43210'), ['+919876543210', '+9876543210']);
    expect(AuthService.phoneCandidates('+91 98765-43210'), ['+919876543210']);
    expect(AuthService.phoneCandidates('919876543210'), ['+919876543210']);
  });

  test('application dates are shown in local time', () {
    final app = LeaveApplication.fromJson({'id': 1, 'created_at': '2026-01-01T20:00:00+00:00'});
    expect(app.createdAt.isUtc, isFalse);
    expect(app.createdAt.toUtc(), DateTime.utc(2026, 1, 1, 20));
  });

  test('leave dates read naturally', () {
    String? dates(String? from, String? to) =>
        LeaveApplication.fromJson({'id': 1, 'created_at': '2026-01-01T00:00:00Z', 'from_date': from, 'to_date': to}).dates;
    expect(dates('2027-01-04', '2027-01-06'), '4 Jan – 6 Jan · 3 days');
    expect(dates('2027-02-28', '2027-02-28'), '28 Feb · 1 day');
    expect(dates(null, null), isNull);
  });

  testWidgets('the recording survives a failed upload and clears after a good one', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final recorderCalls = <String>[];
    messenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'), (call) async {
      recorderCalls.add(call.method);
      return switch (call.method) { 'hasPermission' => true, 'stop' => '/tmp/voice.m4a', _ => null };
    });
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => '/tmp');
    final silent = MockStreamHandler.inline(onListen: (_, _) {});
    messenger.setMockStreamHandler(const EventChannel('xyz.luan/audioplayers.global/events'), silent);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        messenger.setMockStreamHandler(EventChannel('xyz.luan/audioplayers/events/$id'), silent);
      }
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global'), (_) async => null);

    var succeed = false;
    var sends = 0;
    String? sentType;
    DateTimeRange? sentDates;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: MicRecorderCard(sendTo: 'HOD', onSubmit: (_, type, dates) async {
        sends++;
        sentType = type;
        sentDates = dates;
        return succeed;
      }))),
    ));

    Future<void> settle() async {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 500));
    }

    VoidCallback? send() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Send to HOD')).onPressed;

    await tester.tap(find.byTooltip('Start recording'));
    await settle();
    // An impatient double tap must not lose the recording
    final stop = tester.widget<IconButton>(find.byType(IconButton)).onPressed!;
    stop();
    stop();
    await settle();
    expect(recorderCalls.where((c) => c == 'stop'), hasLength(1));
    expect(find.text('Your recording'), findsOneWidget);

    // Recording again replaces the recording, so it asks first
    await tester.tap(find.text('Record again'));
    await settle();
    await tester.tap(find.text('Cancel'));
    await settle();
    expect(recorderCalls.where((c) => c == 'start'), hasLength(1));

    // Nothing can be sent without a type and dates
    expect(send(), isNull);
    await tester.tap(find.text('Medical'));
    await settle();
    expect(send(), isNull);

    await tester.tap(find.text('Choose dates'));
    await settle();
    await settle();
    // One day of leave: the same day twice
    final today = find.text('${DateTime.now().day}').first;
    await tester.tap(today);
    await tester.pump();
    await tester.tap(today);
    await tester.pump();
    await tester.tap(find.text('Done'));
    await settle();
    await settle();

    await tester.tap(find.text('Send to HOD'));
    await settle();
    expect(sends, 1);
    expect(sentType, 'Medical');
    expect(sentDates!.start, sentDates!.end);
    expect(find.text('Your recording'), findsOneWidget, reason: 'upload failed, keep the recording');

    // Type and dates are kept too: trying again is one tap
    succeed = true;
    await tester.tap(find.text('Send to HOD'));
    await settle();
    expect(sends, 2);
    expect(find.text('Your recording'), findsNothing);
    expect(find.byTooltip('Start recording'), findsOneWidget);
  });
}
