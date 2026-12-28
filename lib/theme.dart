import 'package:flutter/material.dart';

/// Colours from the university seal (blue ring, rose) and the website (action blue).
abstract final class Brand {
  static const seal = Color(0xFF1B2F7A);
  static const blue = Color(0xFF2563EB);
  static const rose = Color(0xFFA3123A);
  static const page = Color(0xFFF7FAFF);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF475569);
  static const line = Color(0xFFDCE4F2);
  static const approved = Color(0xFF166534);
  static const waiting = Color(0xFF8A5300);
}

ThemeData buildTheme() {
  const font = 'PlusJakartaSans';
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const buttonText = TextStyle(fontFamily: font, fontSize: 16, fontWeight: FontWeight.w600);

  return ThemeData(
    fontFamily: font,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Brand.blue,
      primary: Brand.blue,
      error: Brand.rose,
      surface: Colors.white,
      onSurface: Brand.ink,
      onSurfaceVariant: Brand.muted,
      outline: const Color(0xFF7C8AA5),
      outlineVariant: Brand.line,
      surfaceTint: Colors.transparent,
      // Dialogs and menus
      surfaceContainer: Colors.white,
      surfaceContainerHigh: Colors.white,
    ),
    scaffoldBackgroundColor: Brand.page,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.2),
      titleLarge: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.3),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.4),
      bodyLarge: TextStyle(fontSize: 16, height: 1.5),
      bodyMedium: TextStyle(fontSize: 14, height: 1.5),
    ).apply(bodyColor: Brand.ink, displayColor: Brand.ink),
    appBarTheme: const AppBarTheme(backgroundColor: Brand.page, scrolledUnderElevation: 0, centerTitle: false),
    dividerTheme: const DividerThemeData(color: Brand.line, space: 1, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: rounded, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), shape: rounded, textStyle: buttonText),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: buttonText.copyWith(fontSize: 15))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFB6C2D9)),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Color(0xFFDBE7FE),
      height: 72,
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: rounded),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: const TextStyle(
        fontFamily: font,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: Brand.ink,
      ),
    ),
    sliderTheme: const SliderThemeData(disabledThumbColor: Color(0xFFA9BBDD), disabledInactiveTrackColor: Brand.line),
  );
}

/// A white panel. Lists sit inside one panel; only things you act on get their own.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Panel({super.key, required this.child, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Brand.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

/// Says what is happening, or what to do next, when there is no list to show.
class Notice extends StatelessWidget {
  final String title;
  final String text;
  final String action;
  final VoidCallback? onAction;
  const Notice(this.title, this.text, {super.key, this.action = 'Try again', this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(text, style: const TextStyle(color: Brand.muted), textAlign: TextAlign.center),
            if (onAction != null) TextButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      );
}

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));

/// Returns true only if the person confirms.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: Brand.rose) : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
