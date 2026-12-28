import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

abstract class BaseService {
  final SupabaseClient supabase = Supabase.instance.client;

  // Toggle between Local and Production
  static const bool useProduction = true; 

  static const String localUrl = 'http://192.168.29.231:5000';
  static const String productionUrl = 'https://leave-management-backend-i4nj.onrender.com';

  static String get baseUrl => useProduction ? productionUrl : localUrl;
  String get userId => supabase.auth.currentUser?.id ?? '';

  /// The server answers every failure as {"error": "..."}.
  String serverError(String body) {
    try {
      return jsonDecode(body)['error'] as String;
    } catch (_) {
      return 'The server did not respond. Please try again.';
    }
  }

  Map<String, String> get authHeaders {
    final token = supabase.auth.currentSession?.accessToken;
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }
}