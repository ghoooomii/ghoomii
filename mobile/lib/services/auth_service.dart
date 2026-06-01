import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  static SupabaseClient get _client => Supabase.instance.client;

  static Future<User> signUpWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final res = await _client.auth.signUp(
      email: email,
      password: password,
      data: {'display_name': displayName},
    );
    if (res.user == null) throw Exception('Sign up failed — please try again');
    return res.user!;
  }

  static Future<User> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final res = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    if (res.user == null) throw Exception('Sign in failed — please try again');
    return res.user!;
  }

  static Future<User> signInWithGoogle() async {
    throw UnimplementedError('Google sign-in is not configured yet');
  }

  static Future<User> signInWithApple() async {
    throw UnimplementedError('Apple sign-in is not configured yet');
  }

  static Future<void> signOut() async {
    await _client.auth.signOut();
  }

  static User? get currentUser => _client.auth.currentUser;

  static String? get accessToken => _client.auth.currentSession?.accessToken;
}
