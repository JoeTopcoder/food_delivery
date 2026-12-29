// Plain models for the pharmacy vertical (hand-written, no json_serializable
// — avoids touching shared .g.dart files). Keys match the `pharmacy_*` schema
// (snake_case). Money fields are JMD cents (int).

class Pharmacy {
  final String id;
  final String businessName;
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? logoUrl;
  final bool supportsInsurance;
  final bool supportsNhf;
  final int responseTargetMins;
  final bool acceptingOrders;
  final bool shiftEnforcementEnabled;

  const Pharmacy({
    required this.id,
    required this.businessName,
    this.address,
    this.latitude,
    this.longitude,
    this.logoUrl,
    this.supportsInsurance = false,
    this.supportsNhf = false,
    this.responseTargetMins = 60,
    this.acceptingOrders = false,
    this.shiftEnforcementEnabled = false,
  });

  factory Pharmacy.fromJson(Map<String, dynamic> j) => Pharmacy(
        id: j['id'].toString(),
        businessName: (j['business_name'] ?? '').toString(),
        address: j['address']?.toString(),
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
        logoUrl: j['logo_url']?.toString(),
        supportsInsurance: j['supports_insurance'] == true,
        supportsNhf: j['supports_nhf'] == true,
        responseTargetMins: (j['response_target_mins'] as num?)?.toInt() ?? 60,
        acceptingOrders: j['accepting_orders'] == true,
        shiftEnforcementEnabled: j['shift_enforcement_enabled'] == true,
      );
}

class PatientProfile {
  final String id;
  final String fullName;
  final String relationship; // self|child|dependent|parent|spouse|other
  final DateTime? dateOfBirth;
  final String? contactPhone;
  final bool isSelf;

  const PatientProfile({
    required this.id,
    required this.fullName,
    required this.relationship,
    this.dateOfBirth,
    this.contactPhone,
    this.isSelf = false,
  });

  factory PatientProfile.fromJson(Map<String, dynamic> j) => PatientProfile(
        id: j['id'].toString(),
        fullName: (j['full_name'] ?? '').toString(),
        relationship: (j['relationship'] ?? 'self').toString(),
        dateOfBirth: j['date_of_birth'] != null
            ? DateTime.tryParse(j['date_of_birth'].toString())
            : null,
        contactPhone: j['contact_phone']?.toString(),
        isSelf: j['is_self'] == true,
      );

  String get relationshipLabel {
    switch (relationship) {
      case 'self':
        return 'Myself';
      case 'child':
        return 'Child';
      case 'dependent':
        return 'Dependent';
      case 'parent':
        return 'Parent';
      case 'spouse':
        return 'Spouse';
      default:
        return 'Other';
    }
  }
}

class Prescription {
  final String id;
  final String referenceNo;
  final String status;
  final String? pharmacyName;
  final String? patientName;
  final DateTime? submittedAt;

  const Prescription({
    required this.id,
    required this.referenceNo,
    required this.status,
    this.pharmacyName,
    this.patientName,
    this.submittedAt,
  });

  factory Prescription.fromJson(Map<String, dynamic> j) => Prescription(
        id: j['id'].toString(),
        referenceNo: (j['reference_no'] ?? '').toString(),
        status: (j['status'] ?? 'draft').toString(),
        pharmacyName: (j['pharmacies'] is Map)
            ? (j['pharmacies']['business_name']?.toString())
            : j['pharmacy_name']?.toString(),
        patientName: j['patient_name']?.toString(),
        submittedAt: j['submitted_at'] != null
            ? DateTime.tryParse(j['submitted_at'].toString())
            : null,
      );

  String get statusLabel {
    switch (status) {
      case 'submitted':
        return 'Submitted';
      case 'under_review':
        return 'Under review';
      case 'info_required':
        return 'Info needed';
      case 'verification_pending':
        return 'Verifying';
      case 'verified':
        return 'Verified';
      case 'rejected':
        return 'Rejected';
      case 'quotation_issued':
        return 'Quote ready';
      case 'expired':
        return 'Expired';
      case 'completed':
        return 'Completed';
      default:
        return status;
    }
  }
}

class QuoteItem {
  final String medicationName;
  final String? strength;
  final String? dosageForm;
  final int qty;
  final int unitPriceCents;
  final bool available;

  const QuoteItem({
    required this.medicationName,
    this.strength,
    this.dosageForm,
    required this.qty,
    required this.unitPriceCents,
    this.available = true,
  });

  factory QuoteItem.fromJson(Map<String, dynamic> j) => QuoteItem(
        medicationName: (j['medication_name'] ?? '').toString(),
        strength: j['strength']?.toString(),
        dosageForm: j['dosage_form']?.toString(),
        qty: (j['qty'] as num?)?.toInt() ?? 1,
        unitPriceCents: (j['unit_price_cents'] as num?)?.toInt() ?? 0,
        available: j['available'] != true ? false : true,
      );

  int get lineCents => qty * unitPriceCents;
}

class Quote {
  final String id;
  final String prescriptionId;
  final int version;
  final String status;
  final int medicationCents;
  final int insuranceCents;
  final int nhfCents;
  final int patientCents;
  final int deliveryCents;
  final int serviceFeeCents;
  final int taxCents;
  final int totalCents;
  final int? prepEstimateMins;
  final DateTime? expiresAt;
  final List<QuoteItem> items;

  const Quote({
    required this.id,
    required this.prescriptionId,
    required this.version,
    required this.status,
    required this.medicationCents,
    required this.insuranceCents,
    required this.nhfCents,
    required this.patientCents,
    required this.deliveryCents,
    required this.serviceFeeCents,
    required this.taxCents,
    required this.totalCents,
    this.prepEstimateMins,
    this.expiresAt,
    this.items = const [],
  });

  factory Quote.fromJson(Map<String, dynamic> j, {List<QuoteItem> items = const []}) =>
      Quote(
        id: j['id'].toString(),
        prescriptionId: j['prescription_id'].toString(),
        version: (j['version'] as num?)?.toInt() ?? 1,
        status: (j['status'] ?? 'issued').toString(),
        medicationCents: (j['medication_cents'] as num?)?.toInt() ?? 0,
        insuranceCents: (j['insurance_cents'] as num?)?.toInt() ?? 0,
        nhfCents: (j['nhf_cents'] as num?)?.toInt() ?? 0,
        patientCents: (j['patient_cents'] as num?)?.toInt() ?? 0,
        deliveryCents: (j['delivery_cents'] as num?)?.toInt() ?? 0,
        serviceFeeCents: (j['service_fee_cents'] as num?)?.toInt() ?? 0,
        taxCents: (j['tax_cents'] as num?)?.toInt() ?? 0,
        totalCents: (j['total_cents'] as num?)?.toInt() ?? 0,
        prepEstimateMins: (j['prep_estimate_mins'] as num?)?.toInt(),
        expiresAt: j['expires_at'] != null
            ? DateTime.tryParse(j['expires_at'].toString())
            : null,
        items: items,
      );
}

/// A delivery as the DRIVER sees it — minimal, PIN-less, no clinical data.
class PharmacyDelivery {
  final String id;
  final String orderReference;
  final String status;
  final String? pickupAddress;
  final double? pickupLat;
  final double? pickupLng;
  final String? dropoffAddress;
  final double? dropoffLat;
  final double? dropoffLng;
  final String? authorizedRecipient;
  final int packageCount;
  final List<String> handlingFlags;
  final bool leaveUnattendedAllowed;
  final int payoutCents;

  /// The pickup code the driver shows to the pharmacy at collection.
  final String? pickupPin;

  const PharmacyDelivery({
    required this.id,
    required this.orderReference,
    required this.status,
    this.pickupAddress,
    this.pickupLat,
    this.pickupLng,
    this.dropoffAddress,
    this.dropoffLat,
    this.dropoffLng,
    this.authorizedRecipient,
    this.packageCount = 1,
    this.handlingFlags = const [],
    this.leaveUnattendedAllowed = false,
    this.payoutCents = 0,
    this.pickupPin,
  });

  factory PharmacyDelivery.fromJson(Map<String, dynamic> j) => PharmacyDelivery(
        id: j['id'].toString(),
        orderReference: (j['order_reference'] ?? '').toString(),
        status: (j['status'] ?? '').toString(),
        pickupAddress: j['pickup_address']?.toString(),
        pickupLat: (j['pickup_lat'] as num?)?.toDouble(),
        pickupLng: (j['pickup_lng'] as num?)?.toDouble(),
        dropoffAddress: j['dropoff_address']?.toString(),
        dropoffLat: (j['dropoff_lat'] as num?)?.toDouble(),
        dropoffLng: (j['dropoff_lng'] as num?)?.toDouble(),
        authorizedRecipient: j['authorized_recipient']?.toString(),
        packageCount: (j['package_count'] as num?)?.toInt() ?? 1,
        handlingFlags: (j['handling_flags'] as List?)?.cast<String>() ?? const [],
        leaveUnattendedAllowed: j['leave_unattended_allowed'] == true,
        payoutCents: (j['payout_cents'] as num?)?.toInt() ?? 0,
        pickupPin: j['pickup_pin']?.toString(),
      );

  /// Next action for the driver given current status.
  bool get awaitingPickup => status == 'assigned' || status == 'arrived_pickup';
  bool get awaitingHandover => status == 'picked_up' || status == 'in_transit';

  String get statusLabel {
    switch (status) {
      case 'assigned':
        return 'Go to pharmacy';
      case 'arrived_pickup':
        return 'At pharmacy';
      case 'picked_up':
        return 'Picked up';
      case 'in_transit':
        return 'On the way';
      default:
        return status;
    }
  }
}

class PharmacyOrder {
  final String id;
  final String referenceNo;
  final String status;
  final String paymentStatus;
  final int totalCents;
  final DateTime? placedAt;
  final DateTime? deliveredAt;

  const PharmacyOrder({
    required this.id,
    required this.referenceNo,
    required this.status,
    required this.paymentStatus,
    required this.totalCents,
    this.placedAt,
    this.deliveredAt,
  });

  factory PharmacyOrder.fromJson(Map<String, dynamic> j) => PharmacyOrder(
        id: j['id'].toString(),
        referenceNo: (j['reference_no'] ?? '').toString(),
        status: (j['status'] ?? '').toString(),
        paymentStatus: (j['payment_status'] ?? 'pending').toString(),
        totalCents: (j['total_cents'] as num?)?.toInt() ?? 0,
        placedAt: j['placed_at'] != null
            ? DateTime.tryParse(j['placed_at'].toString())
            : null,
        deliveredAt: j['delivered_at'] != null
            ? DateTime.tryParse(j['delivered_at'].toString())
            : null,
      );

  bool get needsPayment => paymentStatus == 'pending' && status != 'cancelled';

  String get statusLabel {
    switch (status) {
      case 'awaiting_preparation':
        return 'Awaiting preparation';
      case 'preparing':
        return 'Preparing';
      case 'release_pending':
        return 'Pharmacist check';
      case 'ready_for_pickup':
        return 'Ready for pickup';
      case 'driver_assigned':
        return 'Driver assigned';
      case 'driver_arrived':
        return 'Driver arrived';
      case 'picked_up':
        return 'Picked up';
      case 'in_transit':
        return 'On the way';
      case 'delivered':
        return 'Delivered';
      case 'delivery_failed':
        return 'Delivery failed';
      case 'returned':
        return 'Returned';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }
}
