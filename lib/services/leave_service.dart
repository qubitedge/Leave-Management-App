import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/leave_application.dart';
import 'base_service.dart';

class LeaveService extends BaseService {

  // Faculty: Fetch my own applications
  Future<List<LeaveApplication>> fetchMyApplications() async {
    final List<dynamic> response = await supabase
        .from('leave_applications')
        .select()
        .eq('faculty_id', userId)
        .order('created_at', ascending: false);

    return response.map((json) => LeaveApplication.fromJson(json)).toList();
  }

  // Delete personal pending application
  Future<void> deleteApplication(String applicationId) async {
    final response = await http.delete(
      Uri.parse('${BaseService.baseUrl}/user/leaves/$applicationId'),
      headers: authHeaders,
    );
    if (response.statusCode != 200) throw serverError(response.body);
  }

  // Authority: Fetch applications to review
  Future<List<LeaveApplication>> fetchApplicationsForAuthority(int authLevel) async {
    final metadata = supabase.auth.currentUser?.userMetadata ?? {};
    final String authDept = metadata['dept'] ?? '';

    var query = supabase.from('leave_applications').select('''
        *,
        faculty:users!inner (name, dept, title)
      ''').eq('current_level', authLevel).eq('status', 'pending');

    if (authLevel == 2) {
      query = query.eq('faculty.dept', authDept);
    }

    final List<dynamic> response = await query.order('created_at', ascending: true);
    return response.map((json) => LeaveApplication.fromJson(json)).toList();
  }

  /// Approve, or reject with a [reason] that the applicant will see.
  Future<void> decide(String applicationId, {required bool approve, String? reason}) async {
    final response = await http.post(
      Uri.parse('${BaseService.baseUrl}/user/leaves/$applicationId/decision'),
      headers: authHeaders,
      body: jsonEncode({'approve': approve, 'reason': reason}),
    );
    if (response.statusCode != 200) throw serverError(response.body);
  }

  // Authority: Fetch history
  Future<List<Map<String, dynamic>>> fetchAuthorityHistory() async {
    final response = await supabase
        .from('leave_approvals')
        .select('''
          id, decision, decision_at,
          leave_applications!inner (
            *,
            faculty:users!inner (name, title, dept)
          )
        ''')
        .eq('decision_by', userId)
        .order('decision_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }
}