import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voiceleave/models/leave_application.dart';
import 'package:voiceleave/models/leave_letter.dart';
import 'package:voiceleave/services/auth_service.dart';
import 'package:voiceleave/theme.dart';
import 'package:voiceleave/widgets/mic_recorder_card.dart';

void main() {
  // The test font is far wider than ours, so layouts would be judged on the wrong letters
  setUpAll(() async {
    for (final (family, files) in [
      ('PlusJakartaSans', ['PlusJakartaSans-Regular', 'PlusJakartaSans-SemiBold', 'PlusJakartaSans-Bold']),
      ('GreatVibes', ['GreatVibes-Regular']),
    ]) {
      final loader = FontLoader(family);
      for (final file in files) {
        loader.addFont(rootBundle.load('assets/fonts/$file.ttf'));
      }
      await loader.load();
    }
  });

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

  final recorderCalls = <String>[];
  final sent = <({String type, DateTimeRange dates, String? speech})>[];
  final previews = <String>[];
  var succeed = false;
  Object? previewError;

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  Future<void> openCard(WidgetTester tester) async {
    recorderCalls.clear();
    sent.clear();
    previews.clear();
    succeed = false;
    previewError = null;
    final messenger = tester.binding.defaultBinaryMessenger;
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

    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: MicRecorderCard(
            sendTo: 'HOD',
            onPreview: (_, type, dates) async {
              previews.add(type);
              if (previewError != null) throw previewError!;
              return (
                speech: 'My mother is not well.',
                letter: LeaveLetter.fromJson({
                  'place': 'Vizianagaram',
                  'date': '29 December 2026',
                  'to': ['The Head of the Department, CSE', 'JNTU-GV, Vizianagaram'],
                  'subject': 'Request for ${type.toLowerCase()} leave on 4 January 2027',
                  'paragraphs': ['I request leave.', 'My mother is not well.', 'Kindly grant me leave for this period.'],
                  'name': 'Venkata Satyanarayana Murthy',
                  'designation': 'Faculty, CSE',
                }),
              );
            },
            onSubmit: (_, type, dates, speech) async {
              sent.add((type: type, dates: dates, speech: speech));
              return succeed;
            },
          ),
        ),
      ),
    ));
  }

  Future<void> record(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Start recording'));
    await settle(tester);
    await tester.tap(find.byTooltip('Stop recording'));
    await settle(tester);
  }

  /// One day of leave: the same day twice
  Future<void> chooseToday(WidgetTester tester) async {
    await tap(tester, 'Choose dates');
    final today = find.text('${DateTime.now().day}').first;
    await tester.tap(today);
    await tester.pump();
    await tester.tap(today);
    await tester.pump();
    await tap(tester, 'Done');
  }

  VoidCallback? previewButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Preview letter')).onPressed;

  testWidgets('the letter is read before sending, and survives a failed upload', (tester) async {
    await openCard(tester);
    await tester.tap(find.byTooltip('Start recording'));
    await settle(tester);
    // An impatient double tap must not lose the recording
    final stop = tester.widget<IconButton>(find.byType(IconButton)).onPressed!;
    stop();
    stop();
    await settle(tester);
    expect(recorderCalls.where((c) => c == 'stop'), hasLength(1));
    expect(find.text('Your recording'), findsOneWidget);

    // Recording again replaces the recording, so it asks first
    await tap(tester, 'Record again');
    await tap(tester, 'Cancel');
    expect(recorderCalls.where((c) => c == 'start'), hasLength(1));

    // No letter without a type and dates
    expect(previewButton(tester), isNull);
    await tap(tester, 'Medical');
    expect(previewButton(tester), isNull);
    await chooseToday(tester);

    await tap(tester, 'Preview letter');
    expect(find.text('Subject: Request for medical leave on 4 January 2027'), findsOneWidget);
    expect(find.text('My mother is not well.'), findsOneWidget);
    expect(find.textContaining('29 December 2026'), findsOneWidget);
    final signature = tester.widget<Text>(find.text('Venkata Satyanarayana Murthy'));
    expect(signature.style!.fontFamily, 'GreatVibes');
    expect(sent, isEmpty, reason: 'reading the letter sends nothing');

    await tap(tester, 'Send to HOD');
    expect(sent.single.type, 'Medical');
    expect(sent.single.dates.start, sent.single.dates.end);
    expect(sent.single.speech, 'My mother is not well.');
    expect(find.text('Your recording'), findsOneWidget, reason: 'upload failed, keep the recording');

    // The same letter is still there: it is not written twice
    succeed = true;
    await tap(tester, 'Preview letter');
    expect(previews, hasLength(1));
    await tap(tester, 'Send to HOD');
    expect(sent, hasLength(2));
    expect(find.text('Your recording'), findsNothing);
    expect(find.byTooltip('Start recording'), findsOneWidget);
  });

  testWidgets('changing the type writes a new letter; delete and record again ask first', (tester) async {
    await openCard(tester);
    await record(tester);
    await tap(tester, 'Medical');
    await chooseToday(tester);
    await tap(tester, 'Preview letter');
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(find.text('Your recording'), findsOneWidget);

    await tap(tester, 'Casual');
    await tap(tester, 'Preview letter');
    expect(previews, ['Medical', 'Casual']);
    expect(find.text('Subject: Request for casual leave on 4 January 2027'), findsOneWidget);

    await tap(tester, 'Record again');
    expect(find.text('Record again?'), findsOneWidget);
    await tap(tester, 'Cancel');

    await tap(tester, 'Preview letter');
    await tap(tester, 'Delete');
    expect(find.text('Delete this recording?'), findsOneWidget);
    await tap(tester, 'Delete');
    expect(find.byTooltip('Start recording'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('without a letter the voice can still be sent', (tester) async {
    await openCard(tester);
    await record(tester);
    await tap(tester, 'Medical');
    await chooseToday(tester);
    expect(find.text('Send voice only'), findsNothing);

    previewError = "We couldn't hear any words. Please record again.";
    await tap(tester, 'Preview letter');
    expect(find.text("We couldn't hear any words. Please record again."), findsOneWidget);

    succeed = true;
    await tap(tester, 'Send voice only');
    expect(sent.single.speech, isNull);
    expect(find.byTooltip('Start recording'), findsOneWidget);
  });

  testWidgets('recording stops by itself before 30 seconds and is kept', (tester) async {
    await openCard(tester);
    await tester.tap(find.byTooltip('Start recording'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 27500));
    expect(find.textContaining('0:00 left'), findsOneWidget);
    expect(recorderCalls, isNot(contains('stop')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(recorderCalls.where((c) => c == 'stop'), hasLength(1));
    expect(find.text('Your recording'), findsOneWidget);
  });

  // Anything that doesn't fit fails the test by itself
  testWidgets('the letter fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openCard(tester);
    await tester.ensureVisible(find.byTooltip('Start recording'));
    await record(tester);
    await tap(tester, 'Medical');
    await tester.ensureVisible(find.text('Choose dates'));
    await chooseToday(tester);
    // Only now: Flutter's own date picker does not fit at this size
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await settle(tester);
    await tester.ensureVisible(find.text('Preview letter'));
    await tap(tester, 'Preview letter');
    expect(find.text('Send to HOD').hitTestable(), findsOneWidget);
    expect(find.text('Delete').hitTestable(), findsOneWidget);
  });
}
