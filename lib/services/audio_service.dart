import 'dart:convert';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'base_service.dart';

class AudioService extends BaseService {
  Future<void> uploadAudio(String audioPath, {required String leaveType, required DateTimeRange dates}) async {
    final request = http.MultipartRequest('POST', Uri.parse('${BaseService.baseUrl}/user/leaves'));

    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    request.fields['leave_type'] = leaveType;
    request.fields['from_date'] = day(dates.start);
    request.fields['to_date'] = day(dates.end);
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

    // The server saves the request and tells the reviewer
    if (response.statusCode != 201) throw serverError(responseBody);
  }

  Future<String> getFreshSasUrl(String blobName) async {
    final response = await http.post(
      Uri.parse('${BaseService.baseUrl}/user/get-sas-url'),
      headers: authHeaders,
      body: jsonEncode({'blobName': blobName}),
    );

    if (response.statusCode == 200) return jsonDecode(response.body)['sasUrl'];
    throw serverError(response.body);
  }
}