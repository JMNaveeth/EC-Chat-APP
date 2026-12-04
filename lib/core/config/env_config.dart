import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment configuration loader.
///
/// Precedence:
/// 1. Compile-time `--dart-define` values (required for release builds).
/// 2. Runtime `.env` values loaded via `flutter_dotenv` (debug/profile only).
abstract final class EnvConfig {
  static const String _defineSupabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
  );
  static const String _defineSupabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );
  static const String _defineGeminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
  );
  static const String _defineTurnUrl = String.fromEnvironment('TURN_URL');
  static const String _defineTurnUsername = String.fromEnvironment(
    'TURN_USERNAME',
  );
  static const String _defineTurnCredential = String.fromEnvironment(
    'TURN_CREDENTIAL',
  );

  /// Initializes `.env` loading in non-release builds without crashing if `.env`
  /// is absent (`.env` is intentionally not bundled as a Flutter asset).
  static Future<void> init() async {
    if (kReleaseMode) {
      return;
    }
    try {
      await dotenv.load(fileName: '.env');
    } catch (_) {
      // Safe fallback when running without a local `.env` asset.
    }
  }

  static String _resolve(String dartDefineValue, String envKey) {
    final trimmedDefine = dartDefineValue.trim();
    if (trimmedDefine.isNotEmpty) {
      return trimmedDefine;
    }
    if (dotenv.isInitialized) {
      return (dotenv.maybeGet(envKey) ?? '').trim();
    }
    return '';
  }

  static String get supabaseUrl => _resolve(_defineSupabaseUrl, 'SUPABASE_URL');

  static String get supabaseAnonKey =>
      _resolve(_defineSupabaseAnonKey, 'SUPABASE_ANON_KEY');

  static String get geminiApiKey =>
      _resolve(_defineGeminiApiKey, 'GEMINI_API_KEY');

  static String get turnUrl => _resolve(_defineTurnUrl, 'TURN_URL');

  static String get turnUsername =>
      _resolve(_defineTurnUsername, 'TURN_USERNAME');

  static String get turnCredential =>
      _resolve(_defineTurnCredential, 'TURN_CREDENTIAL');

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static bool get hasGeminiKey => geminiApiKey.isNotEmpty;

  static bool get hasTurnConfig =>
      turnUrl.isNotEmpty &&
      turnUsername.isNotEmpty &&
      turnCredential.isNotEmpty;

  static List<String> get missingKeys {
    final missing = <String>[];
    if (supabaseUrl.isEmpty) missing.add('SUPABASE_URL');
    if (supabaseAnonKey.isEmpty) missing.add('SUPABASE_ANON_KEY');
    if (geminiApiKey.isEmpty) missing.add('GEMINI_API_KEY');
    if (turnUrl.isEmpty) missing.add('TURN_URL');
    if (turnUsername.isEmpty) missing.add('TURN_USERNAME');
    if (turnCredential.isEmpty) missing.add('TURN_CREDENTIAL');
    return missing;
  }
}
