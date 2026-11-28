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

  const Prescription({
    required this.id,
    required this.referenceNo,
    required this.status,
  });

  factory Prescription.fromJson(Map<String, dynamic> j) => Prescription(
        id: j['id'].toString(),
        referenceNo: (j['reference_no'] ?? '').toString(),
        status: (j['status'] ?? 'draft').toString(),
      );
}
