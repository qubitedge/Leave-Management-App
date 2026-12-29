// Opens the real screens against a mocked Supabase and backend. Never touches live data.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:voiceleave/app.dart';

class _MemoryStorage extends GotrueAsyncStorage {
  final _values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => _values[key];
  @override
  Future<void> setItem({required String key, required String value}) async => _values[key] = value;
  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var profile = <String, dynamic>{};
  var broken = false;
  var failDecisions = false;
  final phonesTried = <String>[];
  final decisions = <Map<String, dynamic>>[];

  const faculty = {'name': 'Farid', 'title': 'Faculty', 'dept': 'CSE'};
  const pending = {
    'id': 1, 'faculty_id': 'f', 'leave_type': 'Medical', 'status': 'pending',
    'current_level': 2, 'voice_blob_name': 'a.m4a', 'created_at': '2026-01-01T10:00:00Z', 'faculty': faculty,
    'from_date': '2027-01-04', 'to_date': '2027-01-06',
    'letter': {
      'place': 'Vizianagaram', 'date': '1 January 2026', 'to': ['The Head of the Department, CSE', 'JNTU-GV, Vizianagaram'],
      'subject': 'Request for medical leave', 'paragraphs': ['I request medical leave.', 'My mother is not well.'],
      'name': 'Farid', 'designation': 'Faculty, CSE',
    },
  };

  Future<http.Response> respond(http.Request request) async {
    http.Response json(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json', 'x-supabase-api-version': '2024-01-01'}, request: request);
    final path = request.url.path;

    if (path.endsWith('/token')) {
      final phone = jsonDecode(request.body)['phone'] as String;
      phonesTried.add(phone);
      // This account was saved without +91
      if (phone != '+9876543210') return json({'code': 'invalid_credentials', 'message': 'Invalid login credentials'}, 400);
      return json({
        'access_token': 't', 'token_type': 'bearer', 'expires_in': 3600, 'refresh_token': 'r',
        'user': {'id': 'me', 'aud': 'a', 'created_at': '2026-01-01T00:00:00Z', 'app_metadata': {}, 'user_metadata': profile},
      });
    }
    if (path.endsWith('/logout')) return http.Response('', 204, request: request);
    if (broken) return json({'message': 'boom'}, 500);
    if (path.endsWith('/decision')) {
      if (failDecisions) return json({'message': 'No internet'}, 500);
      decisions.add(jsonDecode(request.body));
      return json({'message': 'ok'});
    }
    if (path.endsWith('/admin/users')) {
      return json([
        {'uid': 'f', ...faculty, 'phone': '+919000000001'},
        {'uid': 'h', 'name': 'Hema', 'title': 'HOD', 'dept': 'ECE', 'phone': '+919000000002'},
      ]);
    }
    if (path.endsWith('/leave_applications')) return json([pending]);
    if (path.endsWith('/leave_approvals')) {
      return json([
        {'id': 1, 'decision': 'rejected', 'decision_at': '2026-01-01T10:00:00Z',
          'leave_applications': {...pending, 'letter': null, 'status': 'rejected', 'leave_type': 'Vacation', 'rejection_reason': 'Exam week'}},
      ]);
    }
    return json({'message': 'unhandled $path'}, 404);
  }

  setUpAll(() async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final silent = MockStreamHandler.inline(onListen: (_, _) {});
    messenger.setMockStreamHandler(const EventChannel('xyz.luan/audioplayers.global/events'), silent);
    for (final name in ['com.llfbandit.record/messages', 'xyz.luan/audioplayers.global']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        messenger.setMockStreamHandler(EventChannel('xyz.luan/audioplayers/events/$id'), silent);
      }
      return null;
    });
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'x',
      httpClient: MockClient(respond),
      authOptions: FlutterAuthClientOptions(
        localStorage: const EmptyLocalStorage(),
        pkceAsyncStorage: _MemoryStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
  });

  setUp(() async {
    broken = false;
    failDecisions = false;
    phonesTried.clear();
    decisions.clear();
    await Supabase.instance.client.auth.signOut();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> signIn(WidgetTester tester, Map<String, dynamic> as, {Size size = const Size(800, 1600), String phone = '98765 43210'}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    profile = as;
    await tester.pumpWidget(const VoiceLeave());
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).first, phone);
    await tester.enterText(find.byType(TextFormField).last, 'secret1');
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  // The admin's own requests use the http package directly
  Future<void> mocked(Future<void> Function() body) => http.runWithClient(body, () => MockClient(respond));

  const hod = {'role': 'authority', 'title': 'HOD', 'dept': 'CSE', 'name': 'Hema'};
  const admin = {'role': 'admin', 'title': 'Admin', 'dept': 'Administration', 'name': 'Asha'};

  testWidgets('HOD signs in with 10 digits, lands on the requests, and needs a reason to reject', (tester) async {
    await signIn(tester, hod);
    expect(phonesTried, ['+919876543210', '+9876543210']);
    expect(find.text('1 request to review'), findsOneWidget);
    expect(find.text('Farid'), findsOneWidget);
    expect(find.text('4 Jan – 6 Jan · 3 days'), findsOneWidget);

    await tester.tap(find.text('Reject'));
    await settle(tester);
    VoidCallback? reject() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Reject')).onPressed;
    expect(reject(), isNull);
    await tester.enterText(find.byType(TextField).last, 'Exam week');
    await settle(tester);
    expect(reject(), isNotNull);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    await tester.tap(find.text('Decided'));
    await settle(tester);
    expect(find.textContaining('Vacation leave'), findsOneWidget);
    expect(find.textContaining('Exam week'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the head reads the letter instead of listening; voice-only requests have no eye', (tester) async {
    await signIn(tester, hod);
    await tester.tap(find.byTooltip('Read letter').hitTestable());
    await settle(tester);
    expect(find.text('My mother is not well.'), findsOneWidget);
    expect(find.text('Send to HOD'), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);

    await tester.tap(find.text('Decided'));
    await settle(tester);
    expect(find.byTooltip('Read letter').hitTestable(), findsNothing);
    await close(tester);
  });

  testWidgets('approving asks first, then hides the request; a failure brings it back', (tester) => mocked(() async {
        await signIn(tester, hod);
        Future<void> approve(String answer) async {
          await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
          await settle(tester);
          await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text(answer)));
          await settle(tester);
        }

        await approve('Cancel');
        expect(decisions, isEmpty);

        failDecisions = true;
        await approve('Approve');
        expect(find.text('Farid'), findsOneWidget);
        expect(find.textContaining('Not saved.'), findsOneWidget);

        failDecisions = false;
        await approve('Approve');
        expect(decisions, hasLength(1));
        expect(find.text('Nothing to review'), findsOneWidget);
        await close(tester);
      }));

  testWidgets('a failed load says so instead of claiming there are no leaves', (tester) async {
    broken = true;
    await signIn(tester, {'role': 'faculty', 'title': 'Faculty', 'dept': 'CSE', 'name': 'Farid'});
    expect(find.text('Could not load your requests.'), findsOneWidget);
    expect(find.text('No requests yet'), findsNothing);
    await close(tester);
  });

  testWidgets('admin sees an error instead of an endless spinner, and can open the review screen', (tester) => mocked(() async {
        broken = true;
        await signIn(tester, admin);
        expect(find.text('Could not load the data.'), findsOneWidget);

        broken = false;
        await tester.tap(find.text('Review requests'));
        await settle(tester);
        expect(find.text('To review'), findsOneWidget);
        await close(tester);
      }));

  testWidgets('admin finds a person by name or department', (tester) => mocked(() async {
        await signIn(tester, admin);
        await tester.tap(find.text('Staff').last);
        await settle(tester);
        expect(find.text('Farid'), findsOneWidget);
        await tester.enterText(find.byType(TextField).first, 'ece hema');
        await settle(tester);
        expect(find.text('Hema'), findsOneWidget);
        expect(find.text('Farid'), findsNothing);
        await close(tester);
      }));

  // Anything that doesn't fit fails the test by itself
  testWidgets('every screen fits a small phone with large text', (tester) => mocked(() async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        const small = Size(320, 568);
        for (final (person, tabs) in [
          ({'role': 'faculty', 'title': 'Faculty', 'dept': 'CSE', 'name': 'Venkata Satyanarayana Murthy'}, <String>[]),
          (hod, ['My leave', 'Decided']),
          (admin, ['Staff', 'Add staff']),
        ]) {
          await signIn(tester, person, size: small);
          for (final tab in tabs) {
            await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
            await settle(tester);
          }
          await close(tester);
          await Supabase.instance.client.auth.signOut();
        }
      }));

  testWidgets('a wrong password is explained on the page', (tester) async {
    await signIn(tester, hod, phone: '90000 00000');
    expect(find.text("That phone number and password don't match."), findsOneWidget);
    await close(tester);
  });

  testWidgets('an account without a role gets an explanation', (tester) async {
    await signIn(tester, {});
    expect(find.textContaining('not set up yet'), findsOneWidget);
    await close(tester);
  });
}
