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
  final phonesTried = <String>[];

  const faculty = {'name': 'Farid', 'title': 'Faculty', 'dept': 'CSE'};
  const pending = {
    'id': 1, 'faculty_id': 'f', 'leave_type': 'Medical', 'status': 'pending',
    'current_level': 2, 'voice_blob_name': 'a.m4a', 'created_at': '2026-01-01T10:00:00Z', 'faculty': faculty,
    'from_date': '2027-01-04', 'to_date': '2027-01-06',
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
    if (path.endsWith('/leave_applications')) return json([pending]);
    if (path.endsWith('/leave_approvals')) {
      return json([
        {'id': 1, 'decision': 'granted', 'decision_at': '2026-01-01T10:00:00Z',
          'leave_applications': {...pending, 'leave_type': 'Vacation', 'rejection_reason': 'Exam week'}},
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
    phonesTried.clear();
    await Supabase.instance.client.auth.signOut();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> signIn(WidgetTester tester, Map<String, dynamic> as) async {
    tester.view.physicalSize = const Size(1600, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    profile = as;
    await tester.pumpWidget(const VoiceLeave());
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).first, '98765 43210');
    await tester.enterText(find.byType(TextFormField).last, 'secret1');
    await tester.tap(find.text('Login'));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  testWidgets('HOD signs in with 10 digits and sees the real leave type in the history', (tester) async {
    await signIn(tester, {'role': 'authority', 'title': 'HOD', 'dept': 'CSE', 'name': 'Hema'});
    expect(phonesTried, ['+919876543210', '+9876543210']);

    await tester.tap(find.text('Review Pending'));
    await settle(tester);
    expect(find.text('Farid'), findsOneWidget);
    expect(find.textContaining('4 Jan – 6 Jan · 3 days'), findsOneWidget);

    // Rejecting is only possible with a reason
    await tester.tap(find.text('Reject'));
    await settle(tester);
    TextButton confirm() => tester.widget(find.widgetWithText(TextButton, 'Reject request'));
    expect(confirm().onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'Exam week');
    await settle(tester);
    expect(confirm().onPressed, isNotNull);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    await tester.tap(find.text('Decision History'));
    await settle(tester);
    expect(find.textContaining('Vacation Leave'), findsOneWidget);
    expect(find.textContaining('Reason: Exam week'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a failed load says so instead of claiming there are no leaves', (tester) async {
    broken = true;
    await signIn(tester, {'role': 'faculty', 'title': 'Faculty', 'dept': 'CSE', 'name': 'Farid'});
    expect(find.text('Could not load your applications.'), findsOneWidget);
    expect(find.text('No leave applications found'), findsNothing);
    await close(tester);
  });

  testWidgets('admin sees an error instead of an endless spinner, and can open the review screen', (tester) async {
    broken = true;
    await signIn(tester, {'role': 'admin', 'title': 'Admin', 'dept': 'Administration', 'name': 'Asha'});
    expect(find.text('Could not load the data.'), findsOneWidget);

    broken = false;
    await tester.tap(find.text('Review requests'));
    await settle(tester);
    expect(find.text('Review Pending'), findsOneWidget);
    await close(tester);
  });

  testWidgets('an account without a role gets an explanation', (tester) async {
    await signIn(tester, {});
    expect(find.textContaining('not set up yet'), findsOneWidget);
    await close(tester);
  });
}
