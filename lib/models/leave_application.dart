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
    );
  }

  /// "4 Jan – 6 Jan · 3 days". Null for requests from before dates were recorded.
  String? get dates {
    final from = fromDate, to = toDate;
    if (from == null || to == null) return null;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String show(DateTime d) => '${d.day} ${months[d.month - 1]}';
    // UTC, so a clock change can't turn 3 days into 2
    final days = DateTime.utc(to.year, to.month, to.day)
            .difference(DateTime.utc(from.year, from.month, from.day))
            .inDays + 1;
    return days == 1 ? '${show(from)} · 1 day' : '${show(from)} – ${show(to)} · $days days';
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