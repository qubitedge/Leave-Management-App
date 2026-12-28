// services/auth_service.dart
import 'package:supabase_flutter/supabase_flutter.dart';
import 'base_service.dart';

class AuthService extends BaseService {

  // --- Email/Password Auth ---
  Future<AuthResponse> signIn(String email, String password) async {
    return await supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  // // --- Phone Auth Step 1: Send OTP ---
  // /// [phone] must be in E.164 format (e.g., +1234567890)
  // Future<void> signInWithPhone(String phone) async {
  //   await supabase.auth.signInWithOtp(
  //     phone: phone,
  //     shouldCreateUser: false, // Set to false if you only want to allow existing users
  //   );
  // }
  //
  // // --- Phone Auth Step 2: Verify OTP ---
  // Future<AuthResponse> verifyOtp(String phone, String token) async {
  //   return await supabase.auth.verifyOTP(
  //     type: OtpType.sms,
  //     phone: phone,
  //     token: token,
  //   );
  // }

  Future<AuthResponse> signInWithPhoneAndPassword(String phone, String password) async {
    final candidates = phoneCandidates(phone);
    for (final candidate in candidates) {
      try {
        return await supabase.auth.signInWithPassword(phone: candidate, password: password);
      } on AuthException catch (e) {
        if (candidate == candidates.last || e.code != 'invalid_credentials') rethrow;
      }
    }
    throw StateError('unreachable');
  }

  /// A bare 10-digit number is Indian. Some accounts were saved without +91, so try that too.
  static List<String> phoneCandidates(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    return digits.length == 10 ? ['+91$digits', '+$digits'] : ['+$digits'];
  }

  // --- Sign Out ---
  Future<void> signOut() async {
    await supabase.auth.signOut();
  }

  User? get currentUser => supabase.auth.currentUser;

  // Helper to check if user is logged in
  Session? get currentSession => supabase.auth.currentSession;
}