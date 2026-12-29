import 'package:flutter/material.dart';

import '../models/leave_letter.dart';
import '../theme.dart';

enum LetterChoice { send, recordAgain, delete }

/// Shows the applicant their letter before it goes out. Null when they just close it.
Future<LetterChoice?> reviewLetter(BuildContext context, LeaveLetter letter, {required String sendTo}) =>
    _showLetter<LetterChoice>(
      context,
      letter,
      title: 'Your letter',
      actions: (context) => [
        FilledButton(
          onPressed: () => Navigator.pop(context, LetterChoice.send),
          child: Text('Send to $sendTo'),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context, LetterChoice.recordAgain),
              child: const Text('Record again'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Brand.rose),
              onPressed: () => Navigator.pop(context, LetterChoice.delete),
              child: const Text('Delete'),
            ),
          ],
        ),
      ],
    );

/// The eye: read the request instead of listening to it.
class LetterButton extends StatelessWidget {
  final LeaveLetter letter;
  const LetterButton(this.letter, {super.key});

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 48,
        child: IconButton.filledTonal(
          tooltip: 'Read letter',
          style: IconButton.styleFrom(backgroundColor: const Color(0xFFE6EEFE), foregroundColor: Brand.blue),
          onPressed: () => _showLetter<void>(context, letter, title: 'Leave letter'),
          icon: const Icon(Icons.visibility_rounded),
        ),
      );
}

Future<T?> _showLetter<T>(
  BuildContext context,
  LeaveLetter letter, {
  required String title,
  List<Widget> Function(BuildContext context)? actions,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Brand.page,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: _Paper(letter),
              ),
            ),
            if (actions != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: actions(context)),
              ),
          ],
        ),
      ),
    );

class _Paper extends StatelessWidget {
  final LeaveLetter letter;
  const _Paper(this.letter);

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 20);
    return DecoratedBox(
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Brand.line)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: DefaultTextStyle(
          style: Theme.of(context).textTheme.bodyLarge!,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${letter.place}\n${letter.date}', textAlign: TextAlign.right),
              gap,
              Text(['To', ...letter.to].join('\n')),
              gap,
              Text('Subject: ${letter.subject}', style: const TextStyle(fontWeight: FontWeight.w700)),
              gap,
              const Text('Respected Sir/Madam,'),
              for (final paragraph in letter.paragraphs)
                Padding(padding: const EdgeInsets.only(top: 12), child: Text(paragraph)),
              gap,
              const Text('Yours faithfully,', textAlign: TextAlign.right),
              // The same name follows in plain letters
              ExcludeSemantics(
                child: Text(
                  letter.name,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontFamily: 'GreatVibes', fontSize: 34, height: 1.4, color: Brand.seal),
                ),
              ),
              Text('${letter.name}\n${letter.designation}', textAlign: TextAlign.right),
            ],
          ),
        ),
      ),
    );
  }
}
