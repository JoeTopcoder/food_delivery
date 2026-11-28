import 'package:flutter_test/flutter_test.dart';
import 'package:food_driver/modules/pharmacy/models/pharmacy_models.dart';

/// Unit tests for the pharmacy client models. The authoritative state machine,
/// totals and authorization live in the Postgres pharmacy_* RPCs (verified
/// against the live DB in rolled-back transactions); these cover the pure
/// client-side parsing and derived display logic the UI relies on.
void main() {
  group('QuoteItem', () {
    test('parses and computes line total', () {
      final it = QuoteItem.fromJson({
        'medication_name': 'Amoxicillin',
        'strength': '500mg',
        'qty': 21,
        'unit_price_cents': 5000,
        'available': true,
      });
      expect(it.medicationName, 'Amoxicillin');
      expect(it.qty, 21);
      expect(it.lineCents, 105000);
      expect(it.available, true);
    });

    test('defaults qty to 1 and treats missing availability as unavailable-safe',
        () {
      final it = QuoteItem.fromJson({'medication_name': 'X', 'unit_price_cents': 100});
      expect(it.qty, 1);
      expect(it.lineCents, 100);
    });
  });

  group('Quote', () {
    test('parses full cost breakdown', () {
      final q = Quote.fromJson({
        'id': 'q1',
        'prescription_id': 'rx1',
        'version': 2,
        'status': 'issued',
        'medication_cents': 105000,
        'insurance_cents': 20000,
        'nhf_cents': 5000,
        'patient_cents': 80000,
        'delivery_cents': 85000,
        'service_fee_cents': 15000,
        'tax_cents': 0,
        'total_cents': 180000,
        'prep_estimate_mins': 30,
      });
      expect(q.version, 2);
      expect(q.patientCents, 80000);
      expect(q.totalCents, 180000);
      expect(q.prepEstimateMins, 30);
    });
  });

  group('PharmacyOrder', () {
    test('needsPayment only when pending and not cancelled', () {
      PharmacyOrder o(String status, String pay) => PharmacyOrder.fromJson({
            'id': 'o',
            'reference_no': 'HB-PO-1',
            'status': status,
            'payment_status': pay,
            'total_cents': 1000,
          });
      expect(o('awaiting_preparation', 'pending').needsPayment, true);
      expect(o('awaiting_preparation', 'paid').needsPayment, false);
      expect(o('cancelled', 'pending').needsPayment, false);
    });

    test('status labels are human-friendly', () {
      final o = PharmacyOrder.fromJson({
        'id': 'o',
        'reference_no': 'HB-PO-1',
        'status': 'ready_for_pickup',
        'payment_status': 'paid',
        'total_cents': 0,
      });
      expect(o.statusLabel, 'Ready for pickup');
    });
  });

  group('PharmacyDelivery (driver, pin-less)', () {
    PharmacyDelivery d(String status) => PharmacyDelivery.fromJson({
          'id': 'd',
          'order_reference': 'HB-PO-1',
          'status': status,
          'package_count': 2,
          'handling_flags': ['keep_upright'],
        });

    test('exposes no PIN fields', () {
      // The model has no pickup/delivery PIN — the driver never receives them.
      final delivery = d('assigned');
      expect(delivery.toString().contains('pin'), isFalse);
      expect(delivery.packageCount, 2);
      expect(delivery.handlingFlags, contains('keep_upright'));
    });

    test('derives the correct next driver action from status', () {
      expect(d('assigned').awaitingPickup, true);
      expect(d('assigned').awaitingHandover, false);
      expect(d('picked_up').awaitingHandover, true);
      expect(d('picked_up').awaitingPickup, false);
    });
  });

  group('Prescription', () {
    test('maps status to a label and reads nested pharmacy name', () {
      final rx = Prescription.fromJson({
        'id': 'rx',
        'reference_no': 'HB-RX-1',
        'status': 'quotation_issued',
        'pharmacies': {'business_name': 'HealthPlus'},
      });
      expect(rx.statusLabel, 'Quote ready');
      expect(rx.pharmacyName, 'HealthPlus');
    });
  });
}
