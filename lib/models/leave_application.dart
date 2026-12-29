import 'leave_letter.dart';

class LeaveApplication {
  final String id;
  final String type;
  final String status;
  final int level;
  final String blobName;
  final DateTime createdAt;
  final String? name;
  final String? dept;
  final String? title;
  final DateTime? fromDate;
  final DateTime? toDate;
  final String? rejectionReason;

  /// Null when only the voice was sent
  final LeaveLetter? letter;

  LeaveApplication({
    required this.id,
    required this.type,
    required this.status,
    required this.level,
    required this.blobName,
    required this.createdAt,
    this.name,
    this.dept,
    this.title,
    this.fromDate,
    this.toDate,
    this.rejectionReason,
    this.letter,
  });

  factory LeaveApplication.fromJson(Map<String, dynamic> json) {
    // Check if faculty_id is a Map (from a join) or just a List (some join variations)
    final facultyData = json['faculty'];
    Map<String, dynamic>? userData;

    if (facultyData is Map<String, dynamic>) {
      userData = facultyData;
    } else if (facultyData is List && facultyData.isNotEmpty) {
      userData = facultyData.first;
    }

    return LeaveApplication(
      id: json['id'].toString(),
      type: json['leave_type'] ?? 'General',
      status: json['status'] ?? 'Pending',
      level: json['current_level'] ?? 1,
      blobName: json['voice_blob_name'] ?? '',
      createdAt: DateTime.parse(json['created_at']).toLocal(),
      name: userData?['name'],
      dept: userData?['dept'],
      title: userData?['title'],
      fromDate: DateTime.tryParse(json['from_date'] ?? ''),
      toDate: DateTime.tryParse(json['to_date'] ?? ''),
      rejectionReason: json['rejection_reason'],
      letter: json['letter'] == null ? null : LeaveLetter.fromJson(json['letter']),
    );
  }

  /// Null for requests from before dates were recorded.
  String? get dates => fromDate == null || toDate == null ? null : leaveDates(fromDate!, toDate!);

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isRejected => status.toLowerCase() == 'rejected';

  /// What the applicant wants to know: who has it, or how it ended
  String get statusText {
    if (isRejected) return 'Rejected';
    if (!isPending) return 'Approved';
    return level > 1 ? 'Waiting for $levelTitle' : 'Waiting';
  }

  String get levelTitle {
    switch (level) {
      case 2: return 'HOD';
      case 3: return 'Principal';
      case 4: return 'Registrar';
      case 100: return 'Admin';
      default: return 'Faculty';
    }
  }
}

/// "4 Jan – 6 Jan · 3 days"
String leaveDates(DateTime from, DateTime to) {
  // UTC, so a clock change can't turn 3 days into 2
  final days = DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day))
          .inDays + 1;
  return days == 1 ? '${shortDate(from)} · 1 day' : '${shortDate(from)} – ${shortDate(to)} · $days days';
}

/// "4 Jan", or "4 Jan 2025" when it isn't this year or next
String shortDate(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final day = '${d.day} ${months[d.month - 1]}';
  return d.year < DateTime.now().year ? '$day ${d.year}' : day;
}

/// Who a request goes to. The server decides this too; here it is only shown.
String reviewerFor(String? title) =>
    const {'hod': 'Principal', 'principal': 'Registrar', 'registrar': 'Admin'}[title?.trim().toLowerCase()] ?? 'HOD';
