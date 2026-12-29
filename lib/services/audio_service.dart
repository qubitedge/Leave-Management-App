import 'dart:convert';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../models/leave_letter.dart';
import 'base_service.dart';

class AudioService extends BaseService {
  /// The letter for this recording. Nothing is sent to the reviewer yet.
  Future<LetterPreview> preview(String audioPath, {required String leaveType, required DateTimeRange dates}) async {
    final (status, body) = await _post('/user/leaves/preview', audioPath, leaveType, dates);
    if (status != 200) throw serverError(body);
    final json = jsonDecode(body);
    return (speech: json['speech'] as String, letter: LeaveLetter.fromJson(json['letter']));
  }

  /// [speech] is the text from [preview]. Without it only the voice is sent.
  Future<void> uploadAudio(
    String audioPath, {
    required String leaveType,
    required DateTimeRange dates,
    String? speech,
  }) async {
    // The server saves the request and tells the reviewer
    final (status, body) = await _post('/user/leaves', audioPath, leaveType, dates, speech);
    if (status != 201) throw serverError(body);
  }

  Future<(int, String)> _post(String path, String audioPath, String leaveType, DateTimeRange dates, [String? speech]) async {
    final request = http.MultipartRequest('POST', Uri.parse('${BaseService.baseUrl}$path'));

    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    request.fields['leave_type'] = leaveType;
    request.fields['from_date'] = day(dates.start);
    request.fields['to_date'] = day(dates.end);
    if (speech != null) request.fields['speech'] = speech;
    request.headers.addAll({'Authorization': 'Bearer ${supabase.auth.currentSession?.accessToken}'});

    request.files.add(
      await http.MultipartFile.fromPath(
        'audio',
        audioPath,
        contentType: MediaType('audio', 'm4a'),
      ),
    );

    final response = await request.send();
    return (response.statusCode, await response.stream.bytesToString());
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