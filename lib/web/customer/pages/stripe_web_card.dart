import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;
import 'package:web/web.dart' as web;
import 'package:material_ui/material_ui.dart';

/// Web Stripe card field + SetupIntent confirmation using Stripe.js directly
/// (no flutter_stripe_web — which does not compile on this project's Dart SDK).
///
/// This handles ONLY the browser side of the SAME verification flow the mobile
/// app uses: the card is captured by a Stripe Elements card field and the
/// SetupIntent is confirmed with Stripe.js. Everything else (createVerificationCharge,
/// completeVerificationCharge, savePendingCard, verifyPendingCard, and all edge
/// functions) is shared, unchanged, platform-agnostic Dart.

// ── Stripe.js interop bindings ───────────────────────────────────────────────

@JS('Stripe')
external JSStripe _createStripe(String publishableKey);

extension type JSStripe._(JSObject _) implements JSObject {
  external JSElements elements();
  external JSPromise<JSSetupResult> confirmCardSetup(String clientSecret, JSObject data);
}

extension type JSElements._(JSObject _) implements JSObject {
  external JSCardElement create(String type);
}

extension type JSCardElement._(JSObject _) implements JSObject {
  external void mount(web.Element element);
  external void on(String event, JSFunction handler);
  external void unmount();
}

extension type JSSetupResult._(JSObject _) implements JSObject {
  external JSSetupError? get error;
}

extension type JSSetupError._(JSObject _) implements JSObject {
  external String? get message;
}

// ── Module state (one add-card dialog is open at a time) ─────────────────────

JSStripe? _stripe;
JSCardElement? _card;

void initStripeWeb(String publishableKey) {
  if (publishableKey.isEmpty) return;
  _stripe ??= _createStripe(publishableKey);
}

Widget stripeCardField({required void Function(bool complete) onChange}) {
  return _StripeCardFieldView(onChange: onChange);
}

Future<void> confirmCardSetupWeb({
  required String clientSecret,
  required String name,
  String? email,
  String? phone,
}) async {
  final stripe = _stripe;
  final card = _card;
  if (stripe == null || card == null) {
    throw StateError('Stripe card field is not ready.');
  }

  final billing = JSObject();
  billing.setProperty('name'.toJS, name.toJS);
  if (email != null && email.isNotEmpty) billing.setProperty('email'.toJS, email.toJS);
  if (phone != null && phone.isNotEmpty) billing.setProperty('phone'.toJS, phone.toJS);

  final paymentMethod = JSObject();
  paymentMethod.setProperty('card'.toJS, card);
  paymentMethod.setProperty('billing_details'.toJS, billing);

  final data = JSObject();
  data.setProperty('payment_method'.toJS, paymentMethod);

  final result = await stripe.confirmCardSetup(clientSecret, data).toDart;
  final err = result.error;
  if (err != null) {
    throw Exception(err.message ?? 'Card verification failed.');
  }
}

class _StripeCardFieldView extends StatefulWidget {
  final void Function(bool complete) onChange;
  const _StripeCardFieldView({required this.onChange});

  @override
  State<_StripeCardFieldView> createState() => _StripeCardFieldViewState();
}

class _StripeCardFieldViewState extends State<_StripeCardFieldView> {
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType = 'stripe-card-${DateTime.now().microsecondsSinceEpoch}';

    final stripe = _stripe;
    if (stripe != null) {
      final elements = stripe.elements();
      final card = elements.create('card');
      _card = card;

      card.on(
        'change',
        ((JSObject event) {
          final complete = event.getProperty<JSBoolean?>('complete'.toJS)?.toDart ?? false;
          widget.onChange(complete);
        }).toJS,
      );

      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int id) {
        final div = web.document.createElement('div');
        div.setAttribute('style', 'width:100%;height:100%;');
        // Mount once the element exists in the DOM.
        Future.microtask(() {
          try {
            card.mount(div);
          } catch (_) {}
        });
        return div;
      });
    }
  }

  @override
  void dispose() {
    try {
      _card?.unmount();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
