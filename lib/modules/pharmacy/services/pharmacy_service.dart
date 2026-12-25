import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../config/supabase_config.dart';
import '../models/pharmacy_models.dart';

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
  Future<PharmacyOrder> acceptQuote(String quoteId) async {
    final row = await _client.rpc('accept_pharmacy_quote', params: {'p_quote_id': quoteId});
    final map = row is List
        ? Map<String, dynamic>.from(row.first)
        : Map<String, dynamic>.from(row as Map);
    return PharmacyOrder.fromJson(map);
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
  /// Pharmacies the signed-in user owns or actively staffs.
  Future<List<Pharmacy>> myPharmacies() async {
    final rows = await _client.rpc('my_pharmacies');
    return (rows as List)
        .map((e) => Pharmacy.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Prescription review queue for a pharmacy (open, non-terminal states).
  Future<List<Prescription>> reviewQueue(String pharmacyId) async {
    final rows = await _client
        .from('pharmacy_prescriptions')
        .select('id, reference_no, status, submitted_at')
        .eq('pharmacy_id', pharmacyId)
        .inFilter('status', [
          'submitted',
          'under_review',
          'info_required',
          'verification_pending',
          'verified',
          'quotation_issued',
        ])
        .order('submitted_at', ascending: true);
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

  /// Verified pharmacist authorizes medication release → creates the delivery.
  Future<void> authorizeRelease(String orderId) async {
    await _client.rpc('authorize_pharmacy_release', params: {'p_order_id': orderId});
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
            'pharmacy_insurance_providers(name, kind), '
            'pharmacy_patient_profiles(full_name)')
        .eq('account_user_id', uid)
        .order('created_at', ascending: false);
    return (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> addInsurance({
    required String patientId,
    required String providerId,
    required String memberNo,
  }) async {
    final uid = _client.auth.currentUser!.id;
    await _client.from('pharmacy_patient_insurance').insert({
      'account_user_id': uid,
      'patient_id': patientId,
      'provider_id': providerId,
      'member_no': memberNo.trim(),
    });
  }

  Future<void> deleteInsurance(String id) async {
    await _client.from('pharmacy_patient_insurance').delete().eq('id', id);
  }

  // ── Assignment (pharmacy side) ───────────────────────────────────────────────
  /// Deliveries created by release that still need a driver.
  Future<List<Map<String, dynamic>>> unassignedDeliveries(String pharmacyId) async {
    final rows = await _client
        .from('pharmacy_deliveries')
        .select('id, order_id, pickup_pin, dropoff_address, package_count, '
            'pharmacy_orders(reference_no)')
        .eq('pharmacy_id', pharmacyId)
        .eq('status', 'unassigned')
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

  /// Place an OTC order (items: [{product_id, qty}]) for one pharmacy.
  Future<PharmacyOrder> placeOtcOrder({
    required String pharmacyId,
    required List<Map<String, dynamic>> items,
    required String deliveryAddress,
  }) async {
    final row = await _client.rpc('place_pharmacy_otc_order', params: {
      'p_pharmacy': pharmacyId,
      'p_items': items,
      'p_delivery_address': deliveryAddress,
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
            'updated_at')
        .eq('pharmacy_id', pharmacyId)
        .order('is_active', ascending: false)
        .order('name');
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
            'pharmacy_id, user_id, pharmacies(business_name), users(full_name)')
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
