import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:voiceleave/screens/admin_screen.dart';
import 'package:voiceleave/screens/authority_home.dart';
import 'package:voiceleave/screens/faculty_home.dart';
import 'package:voiceleave/screens/login_screen.dart';
import 'package:voiceleave/screens/signup_screen.dart';

/// Lets notifications show a message from outside any screen
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class VoiceLeave extends StatelessWidget {
  const VoiceLeave({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoiceLeave',
      scaffoldMessengerKey: messengerKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true),
      initialRoute: '/',
      routes: {
        '/': (_) => const AuthGate(),
        '/login': (_) => const LoginScreen(),
        '/signup': (_) => const SignupScreen(),
        '/faculty': (_) => const FacultyHome(),
        '/authority': (_) => const AuthorityHome(),
        '/admin': (_) => const AdminScreen(),
      },
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        // The stream only tells us when to rebuild. Reading the session directly
        // avoids flashing the login screen while the app starts.
        final session = Supabase.instance.client.auth.currentSession;

        // 1. If no session, the user is signed out, show Login
        if (session == null) {
          return const LoginScreen();
        }

        // 2. If session exists, determine the dashboard based on user role
        final role = session.user.userMetadata?['role'];

        switch (role) {
          case 'faculty':
            return const FacultyHome();
          case 'authority':
            return const AuthorityHome();
          case 'admin':
            return const AdminScreen();
          default:
          // Signed in, but the account has no valid role. Say so instead of
          // showing the login screen again as if nothing happened.
            return Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Your account is not set up yet.\nPlease contact the IT Cell.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Supabase.instance.client.auth.signOut(),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            );
        }
      },
    );
  }
}