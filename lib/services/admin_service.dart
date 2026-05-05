// services/admin_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_service.dart';

class AdminService extends BaseService {
  Future<void> createUser({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String title,
    required String department,
  }) async {
    // 1. Determine Role
    final String role = (title == 'Faculty' || title == 'Associate Prof' || title == 'Assistant Prof')
        ? 'faculty'
        : (title == 'Admin')
        ? 'admin'
        : 'authority';

    // 2. Determine Level
    final int level = {
      'Faculty': 1,
      'Associate Prof': 1,
      'Assistant Prof': 1,
      'HOD': 2,
      'Principal': 3,
      'Registrar': 4,
      'Admin': 100
    }[title] ?? 1;

    // 3. API Call
    final response = await http.post(
      Uri.parse('${BaseService.baseUrl}/admin/create-user'),
      headers: authHeaders,
      body: jsonEncode({
        'name': name,
        'email': email,
        'password': password,
        'role': role,
        'department': department,
        'title': title,
        'phone': phone,
        'level': level,
      }),
    );

    if (response.statusCode != 201) {
      throw Exception(response.body);
    }
  }

  Future<List<Map<String, dynamic>>> fetchUsers() async {
    final response = await http.get(
      Uri.parse('${BaseService.baseUrl}/admin/users'),
      headers: authHeaders,
    );
    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(jsonDecode(response.body));
    }
    throw Exception('Failed to fetch users');
  }

  Future<void> updateUser(String uid, Map<String, dynamic> data) async {
    final response = await http.put(
      Uri.parse('${BaseService.baseUrl}/admin/users/$uid'),
      headers: authHeaders,
      body: jsonEncode(data),
    );
    if (response.statusCode != 200) {
      throw Exception('Update failed: ${response.body}');
    }
  }

  Future<void> deleteUser(String uid) async {
    final response = await http.delete(
      Uri.parse('${BaseService.baseUrl}/admin/users/$uid'),
      headers: authHeaders,
    );
    if (response.statusCode != 200) {
      throw Exception('Delete failed');
    }
  }

  // --- Analytics ---
  Future<List<Map<String, dynamic>>> fetchAllApplications() async {
    final response = await supabase
        .from('leave_applications')
        .select('*, faculty:users!inner(name, title, dept)')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> fetchAllApprovals() async {
    final response = await supabase
        .from('leave_approvals')
        .select('*, leave_applications!inner(leave_type, faculty:users!inner(name, title))')
        .order('decision_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }
}