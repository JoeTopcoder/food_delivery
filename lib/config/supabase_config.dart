import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_constants.dart';

class SupabaseConfig {
  static Future<void> initialize() async {
    await Supabase.initialize(
      url: AppConstants.supabaseUrl,
      publishableKey: AppConstants.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );

    // Web OAuth (Google/Apple) returns to the site with `?code=...` in the URL.
    // Normally Supabase.initialize exchanges it automatically, but if that did
    // not establish a session (timing / a redirect that stripped it from the
    // SDK's view), complete the PKCE exchange explicitly so the user is actually
    // signed in instead of bouncing back to the login page.
    if (kIsWeb) {
      try {
        final uri = Uri.base;
        final hasCode = uri.queryParameters.containsKey('code');
        if (hasCode &&
            Supabase.instance.client.auth.currentSession == null) {
          await Supabase.instance.client.auth.getSessionFromUrl(uri);
        }
      } catch (e) {
        // Leave the app to boot unauthenticated; the login UI surfaces errors.
        debugPrint('Supabase web OAuth exchange failed: $e');
      }
    }
  }

  static SupabaseClient get client => Supabase.instance.client;

  static dynamic get auth => Supabase.instance.client.auth;

  static dynamic get realtime => Supabase.instance.client.realtime;
}
