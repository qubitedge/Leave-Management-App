import 'package:supabase_flutter/supabase_flutter.dart';

abstract class BaseService {
  final SupabaseClient supabase = Supabase.instance.client;

  // Toggle between Local and Production
  static const bool useProduction = true; 

  static const String localUrl = 'http://192.168.29.231:5000';
  static const String productionUrl = 'https://leave-management-backend-i4nj.onrender.com';

  static String get baseUrl => useProduction ? productionUrl : localUrl;
  String get userId => supabase.auth.currentUser?.id ?? '';

  Map<String, String> get authHeaders {
    final token = supabase.auth.currentSession?.accessToken;
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }
}