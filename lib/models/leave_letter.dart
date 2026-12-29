/// A finished leave letter. The server writes it; the app only shows it.
class LeaveLetter {
  final String place;
  final String date;
  final List<String> to;
  final String subject;
  final List<String> paragraphs;
  final String name;
  final String designation;

  LeaveLetter.fromJson(Map<String, dynamic> json)
      : place = json['place'],
        date = json['date'],
        to = List<String>.from(json['to']),
        subject = json['subject'],
        paragraphs = List<String>.from(json['paragraphs']),
        name = json['name'],
        designation = json['designation'];
}

/// A letter that is not sent yet, and the words to send it with.
typedef LetterPreview = ({String speech, LeaveLetter letter});
