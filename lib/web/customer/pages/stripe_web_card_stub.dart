import 'package:material_ui/material_ui.dart';

/// Non-web stub for the Stripe.js card field. The card page that uses these is
/// only ever built on the web; this exists so the mobile build compiles without
/// pulling in dart:ui_web / package:web / dart:js_interop.

void initStripeWeb(String publishableKey) {}

Widget stripeCardField({required void Function(bool complete) onChange}) {
  return const SizedBox.shrink();
}

Future<void> confirmCardSetupWeb({
  required String clientSecret,
  required String name,
  String? email,
  String? phone,
}) async {
  throw UnsupportedError('Stripe web card confirmation is only available on web.');
}
