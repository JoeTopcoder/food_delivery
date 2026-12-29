import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../config/supabase_config.dart';
import '../models/pharmacy_models.dart';
import '../models/shift_models.dart';

/// Backend access for the pharmacy customer journey. All writes go through the
/// `pharmacy_*` tables + SECURITY DEFINER RPCs defined in the pharmacy
/// migrations. RLS confines a customer to their own rows; the RPCs enforce the
/// state machine and feature flags (every live feature is OFF until compliance).
class PharmacyService {
  PharmacyService(this._client);
  final SupabaseClient _client;

  static const _rxBucket = 'pharmacy-rx';
  static const _uuid = Uuid();

  // ── Discovery ──────────────────────────────────────────────────────────────
  /// Live (approved + active) pharmacies as a realtime stream, so the customer
  /// sees accepting_orders flip the moment a pharmacist opens/closes a shift.
  Stream<List<Pharmacy>> livePharmaciesStream() {
    return _client
        .from('pharmacies')
        .stream(primaryKey: ['id'])
        .map((rows) {
          final list = rows
              .where((r) =>
                  r['verification_status'] == 'approved' && r['is_active'] == true)
              .map((e) => Pharmacy.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          list.sort((a, b) => a.businessName.compareTo(b.businessName));
          return list;
        });
  }

  /// Live (approved + active) pharmacies. RLS already hides non-live ones.
  Future<List<Pharmacy>> livePharmacies() async {
    final rows = await _client
        .from('pharmacies')
        .select(
            'id, business_name, address, latitude, longitude, logo_url, '
            'supports_insurance, supports_nhf, response_target_mins, accepting_orders')
        .eq('verification_status', 'approved')
        .eq('is_active', true)
        .order('business_name');
    return (rows as List)
        .map((e) => Pharmacy.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  // ── Patients ────────────────────────────────────────────────────────────────
  Future<List<PatientProfile>> myPatients() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _client
        .from('pharmacy_patient_profiles')
        .select('id, full_name, relationship, date_of_birth, contact_phone, is_self')
        .eq('account_user_id', uid)
        .order('is_self', ascending: false)
        .order('full_name');
    return (rows as List)
        .map((e) => PatientProfile.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Create a patient profile (self or an authorized dependent). Records the
  /// authorization attestation alongside it.
  Future<PatientProfile> addPatient({
    required String fullName,
    required String relationship,
    DateTime? dateOfBirth,
    String? contactPhone,
  }) async {
    final uid = _client.auth.currentUser!.id;
    final isSelf = relationship == 'self';
    final row = await _client
        .from('pharmacy_patient_profiles')
        .insert({
          'account_user_id': uid,
          'full_name': fullName.trim(),
          'relationship': relationship,
          if (dateOfBirth != null)
            'date_of_birth': dateOfBirth.toIso8601String().substring(0, 10),
          if (contactPhone != null && contactPhone.trim().isNotEmpty)
            'contact_phone': contactPhone.trim(),
          'is_self': isSelf,
        })
        .select()
        .single();
    final patient = PatientProfile.fromJson(Map<String, dynamic>.from(row));
    // authorization record (self or attested-authorized for a dependent)
    await _client.from('pharmacy_patient_authorizations').insert({
      'patient_id': patient.id,
      'account_user_id': uid,
      'authorization_type': isSelf ? 'self' : 'attested_authorized',
      'attested': true,
      'attested_at': DateTime.now().toUtc().toIso8601String(),
    });
    return patient;
  }

  // ── Prescription draft + documents ───────────────────────────────────────────
  /// Creates a DRAFT prescription so uploaded documents have a parent id.
  Future<Prescription> createDraft({
    required String patientId,
    String? pharmacyId,
    String? deliveryAddress,
    double? deliveryLat,
    double? deliveryLng,
    String? allergies,
    String? currentMedications,
    String? insuranceId,
  }) async {
    final uid = _client.auth.currentUser!.id;
    final row = await _client
        .from('pharmacy_prescriptions')
        .insert({
          'customer_id': uid,
          'patient_id': patientId,
          if (pharmacyId != null) 'pharmacy_id': pharmacyId,
          if (deliveryAddress != null) 'delivery_address': deliveryAddress,
          if (deliveryLat != null) 'delivery_lat': deliveryLat,
          if (deliveryLng != null) 'delivery_lng': deliveryLng,
          if (allergies != null && allergies.trim().isNotEmpty)
            'allergies': allergies.trim(),
          if (currentMedications != null && currentMedications.trim().isNotEmpty)
            'current_medications': currentMedications.trim(),
          if (insuranceId != null) 'insurance_id': insuranceId,
          'status': 'draft',
        })
        .select('id, reference_no, status')
        .single();
    return Prescription.fromJson(Map<String, dynamic>.from(row));
  }

  /// Uploads one prescription page to the PRIVATE pharmacy-rx bucket under
  /// `<uid>/<rx_id>/<file_uuid>` (storage RLS requires the uid prefix; no PHI in
  /// the path) and records a document row. Returns the storage path.
  Future<String> uploadDocument({
    required String prescriptionId,
    required File file,
    required int pageNo,
    String contentType = 'image/jpeg',
  }) async {
    final uid = _client.auth.currentUser!.id;
    final ext = contentType == 'application/pdf' ? 'pdf' : 'jpg';
    final path = '$uid/$prescriptionId/${_uuid.v4()}.$ext';
    await _client.storage.from(_rxBucket).upload(
          path,
          file,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    final size = await file.length();
    await _client.from('pharmacy_prescription_documents').insert({
      'prescription_id': prescriptionId,
      'storage_bucket': _rxBucket,
      'storage_path': path,
      'page_no': pageNo,
      'content_type': contentType,
      'byte_size': size,
    });
    return path;
  }

  Future<void> removeDocument(String prescriptionId, String storagePath) async {
    await _client.storage.from(_rxBucket).remove([storagePath]);
    await _client
        .from('pharmacy_prescription_documents')
        .delete()
        .eq('prescription_id', prescriptionId)
        .eq('storage_path', storagePath);
  }

  /// Attest + submit: sets attestation on the draft, then calls the RPC that
  /// moves it to 'submitted' (enforces attestation, a document, and flags).
  Future<Prescription> attestAndSubmit({
    required String prescriptionId,
    String? pharmacyId,
  }) async {
    await _client
        .from('pharmacy_prescriptions')
        .update({'patient_attested': true})
        .eq('id', prescriptionId);
    final row = await _client.rpc('submit_pharmacy_prescription', params: {
      'p_prescription_id': prescriptionId,
      'p_pharmacy_id': pharmacyId,
    });
    final map = row is List
        ? Map<String, dynamic>.from(row.first)
        : Map<String, dynamic>.from(row as Map);
    return Prescription.fromJson(map);
  }

  // ── Tracking: prescriptions + orders ─────────────────────────────────────────
  /// The customer's submitted prescriptions (drafts excluded), newest first.
  Future<List<Prescription>> myPrescriptions() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _client
        .from('pharmacy_prescriptions')
        .select('id, reference_no, status, submitted_at, pharmacies(business_name)')
        .eq('customer_id', uid)
        .neq('status', 'draft')
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => Prescription.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// The latest issued (open) quote for a prescription, with its line items.
  Future<Quote?> latestIssuedQuote(String prescriptionId) async {
    final rows = await _client
        .from('pharmacy_quotes')
        .select('*')
        .eq('prescription_id', prescriptionId)
        .eq('status', 'issued')
        .order('version', ascending: false)
        .limit(1);
    final list = rows as List;
    if (list.isEmpty) return null;
    final q = Map<String, dynamic>.from(list.first);
    final itemRows = await _client
        .from('pharmacy_quote_items')
        .select('*')
        .eq('quote_id', q['id']);
    final items = (itemRows as List)
        .map((e) => QuoteItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return Quote.fromJson(q, items: items);
  }

  /// Accept a quote → creates the order (payment pending).
  Future<PharmacyOrder> acceptQuote(
    String quoteId, {
    String? deliveryAddress,
    double? deliveryLat,
    double? deliveryLng,
    DateTime? scheduledFor,
  }) async {
    final row = await _client.rpc('accept_pharmacy_quote', params: {
      'p_quote_id': quoteId,
      if (deliveryAddress != null && deliveryAddress.trim().isNotEmpty)
        'p_delivery_address': deliveryAddress.trim(),
      if (deliveryLat != null) 'p_delivery_lat': deliveryLat,
      if (deliveryLng != null) 'p_delivery_lng': deliveryLng,
      if (scheduledFor != null)
        'p_scheduled_for': scheduledFor.toUtc().toIso8601String(),
    });
    final map = row is List
        ? Map<String, dynamic>.from(row.first)
        : Map<String, dynamic>.from(row as Map);
    return PharmacyOrder.fromJson(map);
  }

  /// Distance-based delivery + food-style service fee for an issued quote at a
  /// delivery location (same math as OTC/food). Used by the Approve & checkout
  /// screen so the shown fees match what accept_pharmacy_quote will charge.
  Future<({int subtotalCents, int deliveryCents, int serviceFeeCents, int totalCents})>
      quoteFeeQuote({
    required String quoteId,
    double? deliveryLat,
    double? deliveryLng,
  }) async {
    final res = await _client.rpc('pharmacy_quote_fee_quote', params: {
      'p_quote_id': quoteId,
      if (deliveryLat != null) 'p_delivery_lat': deliveryLat,
      if (deliveryLng != null) 'p_delivery_lng': deliveryLng,
    });
    final m = Map<String, dynamic>.from(res as Map);
    return (
      subtotalCents: (m['subtotal_cents'] as num).toInt(),
      deliveryCents: (m['delivery_cents'] as num).toInt(),
      serviceFeeCents: (m['service_fee_cents'] as num).toInt(),
      totalCents: (m['total_cents'] as num).toInt(),
    );
  }

  /// Decline an open quote.
  Future<void> declineQuote(String quoteId) async {
    await _client
        .from('pharmacy_quotes')
        .update({'status': 'declined'})
        .eq('id', quoteId)
        .eq('status', 'issued');
  }

  Future<List<PharmacyOrder>> myOrders() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _client
        .from('pharmacy_orders')
        .select('id, reference_no, status, payment_status, total_cents, placed_at')
        .eq('customer_id', uid)
        .order('placed_at', ascending: false);
    return (rows as List)
        .map((e) => PharmacyOrder.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Sandbox payment for an order (idempotent). A real provider lands in Phase 5.
  Future<void> paySandbox(String orderId) async {
    final key = 'sandbox-$orderId';
    await _client.rpc('record_pharmacy_sandbox_payment',
        params: {'p_order_id': orderId, 'p_idempotency_key': key});
  }

  // ── Pharmacy side (staff) ────────────────────────────────────────────────────
  /// True only for an account that may open the clinical console: a pharmacy
  /// owner, or an ACTIVE staff member whose role is pharmacist or manager.
  /// Cashier / assistant / fulfilment staff and plain customers are excluded, so
  /// only a pharmacist login reaches the Pharmacy Dashboard.
  Future<bool> isPharmacist() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return false;
    // Owner of any pharmacy?
    final owned = await _client
        .from('pharmacies')
        .select('id')
        .eq('owner_id', uid)
        .limit(1);
    if ((owned as List).isNotEmpty) return true;
    // Active pharmacist / manager staff?
    final staff = await _client
        .from('pharmacy_staff')
        .select('id')
        .eq('user_id', uid)
        .eq('is_active', true)
        .inFilter('role', ['pharmacist', 'manager', 'owner'])
        .limit(1);
    return (staff as List).isNotEmpty;
  }

  /// Pharmacies the signed-in user owns or actively staffs.
  Future<List<Pharmacy>> myPharmacies() async {
    final rows = await _client.rpc('my_pharmacies');
    return (rows as List)
        .map((e) => Pharmacy.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Prescription review queue for a pharmacy (open, non-terminal states),
  /// including the live patient name — via a pharmacist-gated SECURITY DEFINER
  /// RPC so the queue shows real names without broadening PHI RLS.
  Future<List<Prescription>> reviewQueue(String pharmacyId) async {
    final rows = await _client
        .rpc('pharmacy_review_queue', params: {'p_pharmacy': pharmacyId});
    return (rows as List)
        .map((e) => Prescription.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Full detail for review (patient + documents), via SECURITY DEFINER RPC.
  Future<Map<String, dynamic>> prescriptionDetail(String prescriptionId) async {
    final row = await _client.rpc('pharmacy_prescription_detail',
        params: {'p_prescription_id': prescriptionId});
    return Map<String, dynamic>.from(row as Map);
  }

  /// Short-lived signed URL for one document (server-authorized edge function).
  Future<String> documentUrl(String documentId) async {
    final res = await _client.functions.invoke('get-prescription-document',
        body: {'document_id': documentId});
    final data = res.data;
    if (data is Map && data['url'] != null) return data['url'].toString();
    throw Exception('Could not load document');
  }

  /// Pharmacist decision: verified | rejected | info_required | clarification.
  Future<void> reviewPrescription({
    required String prescriptionId,
    required String decision,
    String? internalNote,
    bool prescriberVerified = false,
  }) async {
    await _client.rpc('review_pharmacy_prescription', params: {
      'p_prescription_id': prescriptionId,
      'p_decision': decision,
      'p_internal_note': internalNote,
      'p_prescriber_verified': prescriberVerified,
    });
  }

  /// Issue a quotation. items: list of maps with medication_name, qty,
  /// unit_price_cents (+ optional generic_name/brand/strength/dosage_form/
  /// classification/available). Totals computed server-side.
  Future<Quote> issueQuote({
    required String prescriptionId,
    required List<Map<String, dynamic>> items,
    int insuranceCents = 0,
    int nhfCents = 0,
    int? deliveryCents,
    int? serviceFeeCents,
    int taxCents = 0,
    int? prepMins,
  }) async {
    final row = await _client.rpc('issue_pharmacy_quote', params: {
      'p_prescription_id': prescriptionId,
      'p_items': items,
      'p_insurance_cents': insuranceCents,
      'p_nhf_cents': nhfCents,
      'p_delivery_cents': deliveryCents,
      'p_service_fee_cents': serviceFeeCents,
      'p_tax_cents': taxCents,
      'p_prep_mins': prepMins,
    });
    final map = row is List
        ? Map<String, dynamic>.from(row.first)
        : Map<String, dynamic>.from(row as Map);
    return Quote.fromJson(map);
  }

  /// Paid orders a pharmacy still needs to prepare / release.
  Future<List<PharmacyOrder>> ordersToPrepare(String pharmacyId) async {
    final rows = await _client
        .from('pharmacy_orders')
        .select('id, reference_no, status, payment_status, total_cents, placed_at')
        .eq('pharmacy_id', pharmacyId)
        .eq('payment_status', 'paid')
        .inFilter('status', ['awaiting_preparation', 'preparing', 'release_pending'])
        .order('placed_at', ascending: true);
    return (rows as List)
        .map((e) => PharmacyOrder.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Completed (delivered) orders for this pharmacy since local midnight today.
  Future<List<PharmacyOrder>> completedToday(String pharmacyId) async {
    final now = DateTime.now();
    final startUtc =
        DateTime(now.year, now.month, now.day).toUtc().toIso8601String();
    final rows = await _client
        .from('pharmacy_orders')
        .select('id, reference_no, status, payment_status, total_cents, '
            'placed_at, delivered_at')
        .eq('pharmacy_id', pharmacyId)
        .eq('status', 'delivered')
        .gte('delivered_at', startUtc)
        .order('delivered_at', ascending: false);
    return (rows as List)
        .map((e) => PharmacyOrder.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Verified pharmacist authorizes medication release → creates the delivery.
  Future<void> authorizeRelease(String orderId) async {
    await _client.rpc('authorize_pharmacy_release', params: {'p_order_id': orderId});
  }

  /// Open/close the pharmacy for new orders (the Open/Closed pill + Hours
  /// "Prescription orders" toggle). Persists pharmacies.accepting_orders.
  Future<bool> setAcceptingOrders(String pharmacyId, bool accepting) async {
    final res = await _client.rpc('pharmacy_set_accepting_orders',
        params: {'p_pharmacy': pharmacyId, 'p_accepting': accepting});
    return res == true;
  }

  /// Resolve a returning bag: 'returned' (received back) or 'seal_broken'
  /// (tamper → failed). Updates pharmacy_deliveries + audit.
  Future<void> resolveReturn(String deliveryId, String action) async {
    await _client.rpc('pharmacy_resolve_return',
        params: {'p_delivery': deliveryId, 'p_action': action});
  }

  // ── Driver side ──────────────────────────────────────────────────────────────
  /// The driver's own assigned deliveries (pin-less, no clinical data).
  Future<List<PharmacyDelivery>> driverDeliveries() async {
    final rows = await _client.rpc('pharmacy_driver_deliveries');
    return (rows as List)
        .map((e) => PharmacyDelivery.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Driver enters the pickup PIN (pharmacy → driver handover).
  Future<void> verifyPickup(String deliveryId, String pin) async {
    await _client.rpc('verify_pharmacy_pickup',
        params: {'p_delivery_id': deliveryId, 'p_pin': pin});
  }

  /// Driver enters the delivery PIN (driver → recipient handover).
  Future<void> verifyDelivery(String deliveryId, String pin) async {
    await _client.rpc('verify_pharmacy_delivery',
        params: {'p_delivery_id': deliveryId, 'p_pin': pin});
  }

  /// Pharmacy enters the pickup code the driver presents, to confirm it is
  /// handing the order to the right driver.
  Future<void> confirmPickupAsPharmacy(String deliveryId, String pin) async {
    await _client.rpc('pharmacy_confirm_pickup',
        params: {'p_delivery_id': deliveryId, 'p_pin': pin});
  }

  /// Customer reads their own delivery code to present to the driver at the door.
  /// Returns {delivery_pin, status, has_driver} or {} if no delivery row yet.
  Future<Map<String, dynamic>> customerDeliveryCode(String orderId) async {
    final res = await _client
        .rpc('pharmacy_customer_delivery_code', params: {'p_order_id': orderId});
    return Map<String, dynamic>.from(res as Map);
  }

  /// Driver reports a delivery they cannot complete. requiresReturn (or a
  /// package already picked up) flips it to 'return_required'. No clinical data.
  Future<void> reportDeliveryFailure(
    String deliveryId,
    String reason, {
    bool requiresReturn = false,
  }) async {
    await _client.rpc('report_pharmacy_delivery_failure', params: {
      'p_delivery_id': deliveryId,
      'p_reason': reason,
      'p_requires_return': requiresReturn,
    });
  }

  /// Pharmacy-side: deliveries that failed or need a return, for follow-up.
  Future<List<Map<String, dynamic>>> failedReturns(String pharmacyId) async {
    final rows = await _client
        .from('pharmacy_deliveries')
        .select('id, order_id, status, dropoff_address, package_count, '
            'updated_at, pharmacy_orders(reference_no)')
        .eq('pharmacy_id', pharmacyId)
        .inFilter('status', ['failed', 'return_required', 'returned'])
        .order('updated_at', ascending: false);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // ── Insurance (customer) ─────────────────────────────────────────────────────
  /// Active insurance/benefit providers (NHF, Sagicor, Guardian …). World-readable.
  Future<List<Map<String, dynamic>>> insuranceProviders() async {
    final rows = await _client
        .from('pharmacy_insurance_providers')
        .select('id, name, kind')
        .eq('is_active', true)
        .order('name');
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// The signed-in customer's saved insurance records (own rows only via RLS).
  Future<List<Map<String, dynamic>>> myInsurance() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _client
        .from('pharmacy_patient_insurance')
        .select('id, patient_id, provider_id, member_no, created_at, '
            'front_image_path, back_image_path, '
            'pharmacy_insurance_providers(name, kind), '
            'pharmacy_patient_profiles(full_name)')
        .eq('account_user_id', uid)
        .order('created_at', ascending: false);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Inserts an insurance record and returns its new id (so card images can be
  /// uploaded under that id and attached).
  Future<String> addInsurance({
    required String patientId,
    required String providerId,
    required String memberNo,
  }) async {
    final uid = _client.auth.currentUser!.id;
    final row = await _client
        .from('pharmacy_patient_insurance')
        .insert({
          'account_user_id': uid,
          'patient_id': patientId,
          'provider_id': providerId,
          'member_no': memberNo.trim(),
        })
        .select('id')
        .single();
    return row['id'].toString();
  }

  /// Uploads one side (front/back) of a health card to the PRIVATE pharmacy-rx
  /// bucket under `<uid>/insurance/<insuranceId>/<side>_<uuid>.jpg` and returns
  /// the storage path. A unique filename per upload avoids an UPDATE on storage
  /// (no upsert → no 403), old files simply orphan on replace.
  Future<String> uploadInsuranceImage({
    required String insuranceId,
    required File file,
    required String side, // 'front' | 'back'
  }) async {
    final uid = _client.auth.currentUser!.id;
    final path = '$uid/insurance/$insuranceId/${side}_${_uuid.v4()}.jpg';
    await _client.storage.from(_rxBucket).upload(
          path,
          file,
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
        );
    return path;
  }

  /// Attaches uploaded card-image paths to an insurance record.
  Future<void> setInsuranceImages({
    required String id,
    String? frontPath,
    String? backPath,
  }) async {
    await _client.from('pharmacy_patient_insurance').update({
      if (frontPath != null) 'front_image_path': frontPath,
      if (backPath != null) 'back_image_path': backPath,
    }).eq('id', id);
  }

  /// A short-lived signed URL for a private card image (owner-readable via RLS).
  Future<String> insuranceImageUrl(String storagePath) {
    return _client.storage.from(_rxBucket).createSignedUrl(storagePath, 3600);
  }

  Future<void> deleteInsurance(String id) async {
    await _client.from('pharmacy_patient_insurance').delete().eq('id', id);
  }

  // ── Customer returns ─────────────────────────────────────────────────────────
  /// Opens a return request against one of the customer's own orders.
  Future<void> requestReturn({
    required String orderId,
    required String reason,
  }) async {
    await _client.rpc('request_pharmacy_return', params: {
      'p_order_id': orderId,
      'p_reason': reason,
    });
  }

  /// The customer's own return requests (incidents they reported).
  Future<List<Map<String, dynamic>>> myReturnRequests() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _client
        .from('pharmacy_incidents')
        .select('id, order_id, description, status, created_at, '
            'pharmacy_orders(reference_no)')
        .eq('reported_by', uid)
        .eq('incident_type', 'customer_return_request')
        .order('created_at', ascending: false);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // ── Assignment (pharmacy side) ───────────────────────────────────────────────
  /// Deliveries created by release that need a driver, or are assigned and
  /// awaiting the pharmacy to confirm pickup (driver presents their code).
  Future<List<Map<String, dynamic>>> unassignedDeliveries(String pharmacyId) async {
    final rows = await _client
        .from('pharmacy_deliveries')
        .select('id, order_id, status, driver_id, dropoff_address, package_count, '
            'pharmacy_orders(reference_no)')
        .eq('pharmacy_id', pharmacyId)
        .inFilter('status', ['unassigned', 'assigned', 'arrived_pickup'])
        .order('created_at');
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Food-approved drivers available to assign (name + user id).
  Future<List<Map<String, dynamic>>> availableDrivers() async {
    final rows = await _client.rpc('pharmacy_available_drivers');
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> assignDriver(String deliveryId, String driverUserId) async {
    await _client.rpc('assign_pharmacy_driver',
        params: {'p_delivery_id': deliveryId, 'p_driver_id': driverUserId});
  }

  // ── Refills + OTC (customer) ─────────────────────────────────────────────────
  /// Completed prescriptions the customer can request a refill of.
  Future<List<Prescription>> refillablePrescriptions() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _client
        .from('pharmacy_prescriptions')
        .select('id, reference_no, status, submitted_at, pharmacies(business_name)')
        .eq('customer_id', uid)
        .eq('status', 'completed')
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => Prescription.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<Prescription> requestRefill(String sourcePrescriptionId) async {
    final row = await _client.rpc('request_pharmacy_refill',
        params: {'p_source_prescription': sourcePrescriptionId});
    final map = row is List
        ? Map<String, dynamic>.from(row.first)
        : Map<String, dynamic>.from(row as Map);
    return Prescription.fromJson(map);
  }

  /// Active OTC products of live pharmacies (with pharmacy name).
  Future<List<Map<String, dynamic>>> otcProducts() async {
    final rows = await _client
        .from('pharmacy_otc_products')
        .select('id, pharmacy_id, name, description, image_url, category, '
            'classification, price_cents, age_restricted, pharmacies(business_name)')
        .eq('is_active', true)
        .order('name');
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Delivery + service fee (cents) applied to an OTC order, from pharmacy_settings.
  /// Lets the checkout show an accurate Subtotal/Delivery/Service/Total before pay.
  Future<({int deliveryCents, int serviceFeeCents})> otcFees() async {
    final row = await _client
        .from('pharmacy_settings')
        .select('default_delivery_cents, service_fee_cents')
        .eq('id', 1)
        .maybeSingle();
    return (
      deliveryCents: (row?['default_delivery_cents'] as num?)?.toInt() ?? 0,
      serviceFeeCents: (row?['service_fee_cents'] as num?)?.toInt() ?? 0,
    );
  }

  /// Server-authoritative OTC price breakdown for the given items + delivery
  /// coordinates. Delivery is distance-based and the service fee uses the same
  /// formula as the food checkout (see pharmacy_otc_quote / the fee helpers).
  /// The returned total is exactly what place_pharmacy_otc_order will charge.
  Future<({int subtotalCents, int deliveryCents, int serviceFeeCents, int totalCents})>
      otcQuote({
    required String pharmacyId,
    required List<Map<String, dynamic>> items,
    double? deliveryLat,
    double? deliveryLng,
  }) async {
    final row = await _client.rpc('pharmacy_otc_quote', params: {
      'p_pharmacy': pharmacyId,
      'p_items': items,
      if (deliveryLat != null) 'p_delivery_lat': deliveryLat,
      if (deliveryLng != null) 'p_delivery_lng': deliveryLng,
    });
    final m = row is List
        ? Map<String, dynamic>.from(row.first as Map)
        : Map<String, dynamic>.from(row as Map);
    return (
      subtotalCents: (m['subtotal_cents'] as num?)?.toInt() ?? 0,
      deliveryCents: (m['delivery_cents'] as num?)?.toInt() ?? 0,
      serviceFeeCents: (m['service_fee_cents'] as num?)?.toInt() ?? 0,
      totalCents: (m['total_cents'] as num?)?.toInt() ?? 0,
    );
  }

  /// Place an OTC order (items: [{product_id, qty}]) for one pharmacy.
  Future<PharmacyOrder> placeOtcOrder({
    required String pharmacyId,
    required List<Map<String, dynamic>> items,
    required String deliveryAddress,
    double? deliveryLat,
    double? deliveryLng,
    DateTime? scheduledFor,
    String? insuranceId,
  }) async {
    final row = await _client.rpc('place_pharmacy_otc_order', params: {
      'p_pharmacy': pharmacyId,
      'p_items': items,
      'p_delivery_address': deliveryAddress,
      if (deliveryLat != null) 'p_delivery_lat': deliveryLat,
      if (deliveryLng != null) 'p_delivery_lng': deliveryLng,
      if (scheduledFor != null)
        'p_scheduled_for': scheduledFor.toUtc().toIso8601String(),
      if (insuranceId != null) 'p_insurance_id': insuranceId,
    });
    final map = row is List
        ? Map<String, dynamic>.from(row.first)
        : Map<String, dynamic>.from(row as Map);
    return PharmacyOrder.fromJson(map);
  }

  // ── Pharmacy product & inventory management (staff) ──────────────────────────
  /// All OTC products for a pharmacy the user manages — active AND inactive, so
  /// staff can edit/relist. RLS `can_manage_pharmacy(pharmacy_id)` gates access.
  Future<List<Map<String, dynamic>>> managedProducts(String pharmacyId) async {
    final rows = await _client
        .from('pharmacy_otc_products')
        .select('id, pharmacy_id, name, description, image_url, category, '
            'classification, price_cents, stock_qty, age_restricted, is_active, '
            'barcode, updated_at')
        .eq('pharmacy_id', pharmacyId)
        .order('is_active', ascending: false)
        .order('name');
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Paid orders for the Payouts tab — placed_at + total, newest first.
  /// Grouping by day and totals are computed client-side from live rows.
  Future<List<Map<String, dynamic>>> paidOrdersForPayout(String pharmacyId) async {
    final rows = await _client
        .from('pharmacy_orders')
        .select('id, reference_no, total_cents, placed_at, payment_status')
        .eq('pharmacy_id', pharmacyId)
        .eq('payment_status', 'paid')
        .order('placed_at', ascending: false)
        .limit(400);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Create an OTC product. Price is passed in whole JMD and stored as cents.
  Future<void> createProduct({
    required String pharmacyId,
    required String name,
    required int priceCents,
    String? description,
    String? category,
    String classification = 'otc',
    int stockQty = 0,
    bool ageRestricted = false,
    String? imageUrl,
    String? barcode,
    bool isActive = true,
  }) async {
    await _client.from('pharmacy_otc_products').insert({
      'pharmacy_id': pharmacyId,
      'name': name.trim(),
      'price_cents': priceCents,
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
      if (category != null && category.trim().isNotEmpty) 'category': category.trim(),
      'classification': classification,
      'stock_qty': stockQty,
      'age_restricted': ageRestricted,
      if (imageUrl != null && imageUrl.trim().isNotEmpty) 'image_url': imageUrl.trim(),
      'barcode': (barcode != null && barcode.trim().isNotEmpty) ? barcode.trim() : null,
      'is_active': isActive,
    });
  }

  /// Update editable fields of an OTC product. Only non-null fields are written.
  Future<void> updateProduct(
    String id, {
    String? name,
    int? priceCents,
    String? description,
    String? category,
    int? stockQty,
    bool? ageRestricted,
    bool? isActive,
    String? imageUrl,
    String? barcode,
  }) async {
    final data = <String, dynamic>{
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (name != null) data['name'] = name.trim();
    if (priceCents != null) data['price_cents'] = priceCents;
    if (description != null) data['description'] = description.trim();
    if (category != null) data['category'] = category.trim();
    if (stockQty != null) data['stock_qty'] = stockQty;
    if (ageRestricted != null) data['age_restricted'] = ageRestricted;
    if (isActive != null) data['is_active'] = isActive;
    if (imageUrl != null) data['image_url'] = imageUrl.trim();
    if (barcode != null) data['barcode'] = barcode.trim().isEmpty ? null : barcode.trim();
    await _client.from('pharmacy_otc_products').update(data).eq('id', id);
  }

  /// Set stock to an exact quantity (never negative). Used by the inventory UI.
  Future<void> setStock(String id, int qty) async {
    await _client.from('pharmacy_otc_products').update({
      'stock_qty': qty < 0 ? 0 : qty,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  Future<void> setProductActive(String id, bool active) =>
      updateProduct(id, isActive: active);

  Future<void> deleteProduct(String id) async {
    await _client.from('pharmacy_otc_products').delete().eq('id', id);
  }

  // ── Pharmacist shift control ─────────────────────────────────────────────────
  Map<String, dynamic> _asMap(dynamic row) => row is List
      ? Map<String, dynamic>.from(row.first as Map)
      : Map<String, dynamic>.from(row as Map);

  /// Set or change the 6-digit shift PIN (server-hashed; weak PINs rejected).
  Future<ShiftActionResult> setShiftPin(String pin) async {
    final row = await _client.rpc('set_pharmacist_pin', params: {'p_pin': pin});
    return ShiftActionResult.fromJson(_asMap(row));
  }

  /// Verify the PIN to unlock the screen or sign off an approval.
  Future<ShiftActionResult> verifyShiftPin(String pin) async {
    final row = await _client.rpc('verify_shift_pin', params: {'p_pin': pin});
    return ShiftActionResult.fromJson(_asMap(row));
  }

  /// Start a shift. The server matches the registration number against the
  /// approved credential, checks the PIN, expiry and assignment, all server-side.
  Future<ShiftActionResult> startShift({
    required String pharmacyId,
    required String registrationNumber,
    required String pin,
    String entryMethod = 'scan',
    String? deviceId,
    String? statementVersion,
    String? requestKey,
  }) async {
    final row = await _client.rpc('start_pharmacist_shift', params: {
      'p_pharmacy': pharmacyId,
      'p_registration_number': registrationNumber,
      'p_pin': pin,
      'p_entry_method': entryMethod,
      'p_device_id': deviceId,
      'p_statement_version': statementVersion,
      'p_request_key': requestKey,
    });
    return ShiftActionResult.fromJson(_asMap(row));
  }

  /// The caller's current open, non-expired shift (null if none).
  Future<ActiveShift?> activeShift() async {
    final row = await _client.rpc('get_my_active_shift');
    if (row == null) return null;
    final map = row is Map ? Map<String, dynamic>.from(row) : null;
    return ActiveShift.fromJson(map);
  }

  /// End a shift (self, or a manager ending a forgotten one).
  Future<ShiftActionResult> endShift(String shiftId, {String reason = 'self'}) async {
    final row = await _client.rpc('end_pharmacist_shift',
        params: {'p_shift_id': shiftId, 'p_reason': reason});
    return ShiftActionResult.fromJson(_asMap(row));
  }

  /// Open shifts at a pharmacy (manager view). RLS limits visibility.
  Future<List<Map<String, dynamic>>> pharmacyShifts(String pharmacyId,
      {bool openOnly = true}) async {
    var q = _client
        .from('pharmacist_shifts')
        .select('id, pharmacist_user_id, started_at, expires_at, ended_at, '
            'end_reason, entry_method')
        .eq('pharmacy_id', pharmacyId);
    if (openOnly) q = q.isFilter('ended_at', null);
    final rows = await q.order('started_at', ascending: false).limit(50);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // ── Admin side ───────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> adminOverview() async {
    final row = await _client.rpc('pharmacy_admin_overview');
    return Map<String, dynamic>.from(row as Map);
  }

  Future<List<Map<String, dynamic>>> adminPharmacies() async {
    final rows = await _client
        .from('pharmacies')
        .select('id, business_name, pharmacy_reg_no, address, contact_phone, '
            'verification_status, is_active, delivery_operational, created_at')
        .order('created_at', ascending: false);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> adminSetPharmacyStatus(String id, String status,
      {bool? active}) async {
    await _client.rpc('pharmacy_admin_set_status',
        params: {'p_pharmacy': id, 'p_status': status, 'p_active': active});
  }

  Future<List<Map<String, dynamic>>> adminPendingCredentials() async {
    final rows = await _client
        .from('pharmacist_credentials')
        .select('id, registration_no, expires_on, verification_status, '
            'pharmacy_id, user_id, pharmacies(business_name), users(name)')
        .inFilter('verification_status', ['pending', 'in_review'])
        .order('created_at', ascending: true);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> adminSetCredentialStatus(String id, String status,
      {String? reason}) async {
    await _client.rpc('pharmacy_admin_set_credential_status',
        params: {'p_credential': id, 'p_status': status, 'p_reason': reason});
  }

  Future<Map<String, bool>> pharmacyFlags() async {
    final rows = await _client
        .from('app_config')
        .select('key, value')
        .or('key.like.pharmacy_%,key.eq.service_pharmacy_enabled');
    final out = <String, bool>{};
    for (final r in (rows as List)) {
      out[r['key'].toString()] = r['value'].toString() == 'true';
    }
    return out;
  }

  Future<void> adminSetFlag(String key, bool on) async {
    await _client.rpc('pharmacy_admin_set_flag', params: {'p_key': key, 'p_on': on});
  }

  // ── Admin operational oversight (orders / Rx / returns / OTC) ─────────────────
  List<Map<String, dynamic>> _list(dynamic res) =>
      (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<List<Map<String, dynamic>>> adminOrders({String? status, int limit = 100}) async {
    final res = await _client.rpc('pharmacy_admin_orders',
        params: {'p_status': status, 'p_limit': limit});
    return _list(res);
  }

  Future<Map<String, dynamic>> adminOrderDetail(String orderId) async {
    final res = await _client
        .rpc('pharmacy_admin_order_detail', params: {'p_order': orderId});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> adminSetOrderStatus(String orderId, String status,
      {String? reason}) async {
    await _client.rpc('pharmacy_admin_set_order_status',
        params: {'p_order': orderId, 'p_status': status, 'p_reason': reason});
  }

  Future<List<Map<String, dynamic>>> adminPrescriptions(
      {String? status, int limit = 100}) async {
    final res = await _client.rpc('pharmacy_admin_prescriptions',
        params: {'p_status': status, 'p_limit': limit});
    return _list(res);
  }

  Future<List<Map<String, dynamic>>> adminReturns({String? status, int limit = 100}) async {
    final res = await _client.rpc('pharmacy_admin_returns',
        params: {'p_status': status, 'p_limit': limit});
    return _list(res);
  }

  Future<void> adminResolveIncident(String incidentId, String status) async {
    await _client.rpc('pharmacy_admin_resolve_incident',
        params: {'p_incident': incidentId, 'p_status': status});
  }

  Future<List<Map<String, dynamic>>> adminOtcProducts({String? query, int limit = 200}) async {
    final res = await _client.rpc('pharmacy_admin_otc_products',
        params: {'p_query': query, 'p_limit': limit});
    return _list(res);
  }

  Future<void> adminSetOtcActive(String productId, bool active) async {
    await _client.rpc('pharmacy_admin_set_otc_active',
        params: {'p_product': productId, 'p_active': active});
  }

  /// Best-effort cleanup if the user abandons a draft mid-wizard.
  Future<void> discardDraft(String prescriptionId) async {
    try {
      await _client
          .from('pharmacy_prescriptions')
          .delete()
          .eq('id', prescriptionId)
          .eq('status', 'draft');
    } catch (_) {/* non-fatal */}
  }
}

final pharmacyService = PharmacyService(SupabaseConfig.client);
