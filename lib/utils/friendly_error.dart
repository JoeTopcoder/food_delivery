/// Converts raw exceptions/errors into user-friendly messages.
String friendlyError(Object? error) {
  final msg = error.toString().toLowerCase();

  // Blocked / suspended account (place-order returns code ACCOUNT_SUSPENDED).
  if (msg.contains('account_suspended') ||
      msg.contains('account is currently on hold') ||
      msg.contains('account has been suspended')) {
    return "Your account is currently on hold, so you can't place an order "
        "right now. Please reach out to us at sales@thehotbite.com and we'll "
        "be happy to help you get back ordering.";
  }

  // Cash restricted for this customer (place-order returns CASH_NOT_ALLOWED).
  if (msg.contains('cash_not_allowed') ||
      msg.contains("cash on delivery isn't available")) {
    return "Cash on delivery isn't available for your account. Please pay by "
        "card to place your order.";
  }

  // Network / DNS
  if (msg.contains('socketexception') ||
      msg.contains('failed host lookup') ||
      msg.contains('no address associated') ||
      msg.contains('connection refused') ||
      msg.contains('network is unreachable') ||
      msg.contains('no internet') ||
      msg.contains('errno = 7')) {
    return 'No internet connection. Please check your network and try again.';
  }

  // Timeout
  if (msg.contains('timed out') || msg.contains('timeout')) {
    return 'Request timed out. Please try again.';
  }

  // Duffel product not enabled on the account yet (Stays / Cars).
  if (msg.contains("isn't enabled on this duffel") ||
      msg.contains('request access to duffel') ||
      msg.contains('not enabled on this duffel')) {
    if (msg.contains('stays') || msg.contains('accommodation')) {
      return "Stays aren't available just yet — we're switching them on soon. "
          'Please check back later.';
    }
    if (msg.contains('cars') || msg.contains('car hire') || msg.contains('rental')) {
      return "Car hire isn't available just yet — we're switching it on soon. "
          'Please check back later.';
    }
    return "This service isn't available just yet. Please check back later.";
  }

  // Auth
  if (msg.contains('invalid login') || msg.contains('invalid credentials')) {
    return 'Incorrect email or password. Please try again.';
  }
  if (msg.contains('email not confirmed')) {
    return 'Please verify your email before signing in.';
  }
  if (msg.contains('google sign-in was cancelled') ||
      msg.contains('sign_in_canceled')) {
    return 'Google sign-in was cancelled.';
  }
  if (msg.contains('google sign-in is not fully configured')) {
    return 'Google sign-in config is incomplete. Add your app SHA key in Firebase and check Supabase Google provider settings.';
  }
  if (msg.contains('google token was rejected by supabase') ||
      msg.contains('unacceptable audience in id_token')) {
    return 'Google client IDs do not match between Firebase and Supabase.';
  }
  if (msg.contains('google provider is disabled in supabase auth')) {
    return 'Enable Google provider in Supabase Auth settings and try again.';
  }
  if (msg.contains('user already registered') ||
      msg.contains('already been registered') ||
      msg.contains('already registered') ||
      msg.contains('email already')) {
    return 'An account with this email already exists.';
  }
  if (msg.contains('rate limit') ||
      msg.contains('too many requests') ||
      msg.contains('only request this after') ||
      msg.contains('for your security')) {
    return 'Too many attempts. Please wait a moment and try again.';
  }
  if (msg.contains('signup') && msg.contains('disabled')) {
    return 'Sign-ups are currently disabled. Please contact support.';
  }
  if (msg.contains('email') && msg.contains('invalid')) {
    return 'Please enter a valid email address.';
  }
  if (msg.contains('database error saving new user') ||
      msg.contains('database error creating new user')) {
    return 'Account creation failed. Please try again or contact support.';
  }
  if (msg.contains('unexpected_failure') ||
      msg.contains('database error')) {
    // Extract the Supabase-provided message if available so it's debuggable.
    final errorStr = error.toString();
    final msgMatch = RegExp(r'message:\s*([^,\)]+)').firstMatch(errorStr);
    final detail = msgMatch?.group(1)?.trim() ?? '';
    if (detail.isNotEmpty &&
        !detail.toLowerCase().contains('unexpected_failure') &&
        !detail.toLowerCase().contains('database error')) {
      return 'Server error: $detail. Please try again.';
    }
    return 'A server error occurred. Please try again or check your Supabase project status.';
  }
  if (msg.contains('weak password') || msg.contains('password')) {
    if (msg.contains('at least')) {
      return 'Password is too weak. Use at least 6 characters.';
    }
  }
  if (msg.contains('jwt expired') ||
      msg.contains('token expired') ||
      msg.contains('refresh_token_not_found') ||
      msg.contains('session expired') ||
      msg.contains('sign out and sign back in') ||
      msg.contains('legacy_jwt') ||
      msg.contains('invalid jwt') ||
      msg.contains('unauthorized_legacy')) {
    return 'Your session has expired. Please sign out and sign in again.';
  }
  if (msg.contains('please sign in first')) {
    return 'Please sign in (or confirm your email) to continue.';
  }
  if (msg.contains('not authorized') ||
      msg.contains('permission denied') ||
      msg.contains('insufficient_privilege') ||
      msg == 'exception: forbidden' ||
      msg.contains(': forbidden')) {
    return 'You don\'t have permission to do that. If you were just made an '
        'admin, sign out and back in first.';
  }

  // Payment / card declines
  if (msg.contains('insufficient funds') || msg.contains('insufficient_funds'))
    return 'Your card has insufficient funds. Please add funds or use a different card.';
  if (msg.contains('card was declined') || msg.contains('card_declined') || msg.contains('do_not_honor'))
    return 'Your card was declined. Please try a different card.';
  if (msg.contains('expired card') || msg.contains('card_expired'))
    return 'Your card is expired. Please use a different card.';
  if (msg.contains('lost_card') || msg.contains('stolen_card'))
    return 'Your card could not be processed. Please use a different card.';

  // Pharmacy review / quote
  if (msg.contains('not_verified_pharmacist')) {
    return 'This account is not a verified pharmacist for this pharmacy, so it '
        'cannot review prescriptions or send a price. A registered pharmacist '
        'with an approved credential must do this.';
  }
  if (msg.contains('must_be_verified_first')) {
    return 'Verify the prescription before sending a price.';
  }
  if (msg.contains('invalid_state')) {
    return 'This prescription has already moved on and can no longer be reviewed here.';
  }
  if (msg.contains('no_items')) {
    return 'Add at least one medicine with a price before sending.';
  }
  if (msg.contains('controlled_disabled') || msg.contains('cold_chain_disabled') ||
      msg.contains('prohibited_item')) {
    return 'That medicine type can\'t be dispensed through the app right now.';
  }

  // Supabase / Postgres
  if (msg.contains('changed twice per year') || msg.contains('changed_twice_per_year')) {
    return "You've already changed your birthday the maximum number of times this year. Contact support if you need it corrected.";
  }
  // Ride: one active/scheduled ride per passenger.
  if (msg.contains('active_ride_exists') ||
      msg.contains('uq_passenger_active_ride') ||
      msg.contains('ride in progress or scheduled')) {
    return 'You already have a ride in progress or scheduled. Finish or '
        'cancel it from "My rides" before booking another.';
  }
  if (msg.contains('duplicate key') || msg.contains('unique constraint')) {
    return 'This record already exists.';
  }
  if (msg.contains('foreign key') || msg.contains('violates foreign key')) {
    return 'This item is linked to other data and can\'t be changed.';
  }
  if (msg.contains('row-level security') || msg.contains('rls')) {
    return 'Access denied. Please try signing in again.';
  }

  // Server
  if (msg.contains('500') || msg.contains('internal server error')) {
    return 'Something went wrong on our end. Please try again later.';
  }
  if (msg.contains('502') ||
      msg.contains('bad gateway') ||
      msg.contains('503') ||
      msg.contains('service unavailable')) {
    return 'The server is temporarily unavailable. Please try again shortly.';
  }
  if (msg.contains('404') || msg.contains('not found')) {
    return 'The requested item was not found.';
  }

  // Extract edge function error messages (they're wrapped in Exception('...')
  // Pattern: Exception: message
  final errorStr = error.toString();
  if (errorStr.startsWith('Exception: ')) {
    final actualMsg = errorStr.replaceFirst('Exception: ', '').trim();
    // If it's a specific edge function error, pass it through
    if (actualMsg.isNotEmpty && actualMsg.length < 150) {
      return actualMsg;
    }
  }

  // Unmapped Supabase/PostgREST errors (e.g. PostgrestException) carry a useful
  // `message:` — surface it instead of a vague fallback, so admin-side failures
  // like a schema-cache miss or a constraint are actually actionable. Append the
  // error code when present (e.g. PGRST202, 23514) to aid support.
  final pgMsg = RegExp(r'message:\s*(.+?)(?:,\s*(?:code|details|hint):|\)$|$)',
          dotAll: true)
      .firstMatch(errorStr)
      ?.group(1)
      ?.trim();
  if (pgMsg != null && pgMsg.isNotEmpty && pgMsg.length < 160) {
    final code = RegExp(r'code:\s*([A-Za-z0-9]+)').firstMatch(errorStr)?.group(1);
    final pretty = pgMsg[0].toUpperCase() + pgMsg.substring(1);
    return code != null && code.isNotEmpty ? '$pretty ($code)' : pretty;
  }

  // Generic fallback
  return 'Something went wrong. Please try again.';
}
