import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app.dart';
import 'base_service.dart';

/// Links this phone to whoever is signed in, so the server can notify them.
class PushService extends BaseService {
  final _messaging = FirebaseMessaging.instance;

  void start() {
    supabase.auth.onAuthStateChange.listen((state) {
      switch (state.event) {
        case AuthChangeEvent.signedIn || AuthChangeEvent.initialSession when state.session != null:
          _quietly(_register);
        case AuthChangeEvent.signedOut:
          // The next person on this phone must not get the previous person's notifications
          _quietly(_messaging.deleteToken);
        default:
      }
    });
    _messaging.onTokenRefresh.listen((token) => _quietly(() => _send(token)));

    // Android shows notifications itself, except while the app is open
    FirebaseMessaging.onMessage.listen((message) {
      final text = message.notification;
      if (text == null) return;
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text('${text.title}\n${text.body}')));
    });
  }

  Future<void> _register() async {
    await _messaging.requestPermission();
    final token = await _messaging.getToken();
    if (token != null) await _send(token);
  }

  Future<void> _send(String token) async {
    if (supabase.auth.currentSession == null) return;
    final response = await http.post(
      Uri.parse('${BaseService.baseUrl}/user/device-token'),
      headers: authHeaders,
      body: jsonEncode({'token': token}),
    );
    if (response.statusCode != 200) throw serverError(response.body);
  }

  /// Notifications are a bonus. Without them the app must still work.
  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }
}
