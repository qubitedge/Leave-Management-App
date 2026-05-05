import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'base_service.dart';

class AudioService extends BaseService {
  Future<void> uploadAudio(String audioPath, {required String leaveType}) async {
    final request = http.MultipartRequest('POST', Uri.parse('${BaseService.baseUrl}/user/apply-leave'));

    request.fields['leave_type'] = leaveType;
    request.headers.addAll({'Authorization': 'Bearer ${supabase.auth.currentSession?.accessToken}'});

    request.files.add(
      await http.MultipartFile.fromPath(
        'audio',
        audioPath,
        contentType: MediaType('audio', 'm4a'),
      ),
    );

    final response = await request.send();
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode != 200) throw Exception('Upload failed: $responseBody');

    final jsonResponse = jsonDecode(responseBody);
    final String blobName = jsonResponse['fileName'];

    // Determine Applicant's starting level based on their Title
    final userMetadata = supabase.auth.currentUser?.userMetadata ?? {};
    final String applicantTitle = userMetadata['title'] ?? 'Faculty';
    
    final String title = (userMetadata['title'] ?? 'Faculty').toString().trim().toLowerCase();
    
    int startingLevel;
    if (title == 'hod') {
      startingLevel = 3; // Route to Principal
    } else if (title == 'principal') {
      startingLevel = 4; // Route to Registrar
    } else if (title == 'registrar') {
      startingLevel = 100; // Route to Admin
    } else {
      startingLevel = 2; // Default Route to HOD
    }

    // Insert the leave application directly into Supabase
    await supabase.from('leave_applications').insert({
      'faculty_id': userId,
      'leave_type': leaveType,
      'current_level': startingLevel,
      'voice_blob_name': blobName,
      'status': 'pending',
    });
  }

  Future<String> getFreshSasUrl(String blobName) async {
    final response = await http.post(
      Uri.parse('${BaseService.baseUrl}/user/get-sas-url'),
      headers: authHeaders,
      body: jsonEncode({'blobName': blobName}),
    );

    if (response.statusCode == 200) return jsonDecode(response.body)['sasUrl'];
    throw Exception('Failed to get audio URL');
  }
}