import 'package:flutter/foundation.dart';

import '../../../data/mock_data.dart';

/// Where the account is signed in.
@immutable
class SignedInDevice {
  const SignedInDevice({
    required this.id,
    required this.name,
    required this.client,
    required this.place,
    required this.lastActive,
    this.desktop = false,
    this.current = false,
  });

  final String id;

  /// "iPhone 15 Pro"
  final String name;

  /// "Skyward for iOS" · "Safari"
  final String client;

  /// "Jakarta, Indonesia"
  final String place;

  /// "Active now" · "2 days ago"
  final String lastActive;

  /// Drawn as a screen rather than a phone.
  final bool desktop;

  /// The device in hand — it cannot sign itself out from this list.
  final bool current;
}

/// The account's sign-in settings: biometric login, two-step verification,
/// the devices signed in, and when the password last changed.
///
/// Profile-owned, since nothing outside Security & privacy reads it. One
/// instance, so a switch thrown on the page is still thrown on the way back.
class SecurityStore extends ChangeNotifier {
  SecurityStore._();

  static final SecurityStore instance = SecurityStore._();

  bool _biometrics = true;
  bool _twoStep = false;
  DateTime _passwordChanged = _seedPasswordChanged;
  List<SignedInDevice> _devices = List.of(_seedDevices);

  bool get biometrics => _biometrics;
  bool get twoStep => _twoStep;
  DateTime get passwordChanged => _passwordChanged;
  List<SignedInDevice> get devices => List.unmodifiable(_devices);

  /// Changed inside the last six months.
  bool get passwordFresh =>
      MockData.now.difference(_passwordChanged).inDays < 183;

  /// "Changed today" · "Changed 3 months ago"
  String get passwordAge {
    final int days = MockData.now.difference(_passwordChanged).inDays;
    if (days < 1) return 'Changed today';
    if (days < 31) return 'Changed $days ${days == 1 ? 'day' : 'days'} ago';
    final int months = days ~/ 30;
    return 'Changed $months ${months == 1 ? 'month' : 'months'} ago';
  }

  void setBiometrics(bool on) {
    _biometrics = on;
    notifyListeners();
  }

  void setTwoStep(bool on) {
    _twoStep = on;
    notifyListeners();
  }

  void signOut(String deviceId) {
    _devices = _devices.where((d) => d.id != deviceId || d.current).toList();
    notifyListeners();
  }

  void passwordUpdated() {
    _passwordChanged = MockData.now;
    notifyListeners();
  }

  /// Back to the settings the app ships with. For tests.
  void reset() {
    _biometrics = true;
    _twoStep = false;
    _passwordChanged = _seedPasswordChanged;
    _devices = List.of(_seedDevices);
    notifyListeners();
  }

  static final DateTime _seedPasswordChanged = DateTime(2026, 6, 2);

  static const List<SignedInDevice> _seedDevices = [
    SignedInDevice(
      id: 'device-iphone',
      name: 'iPhone 15 Pro',
      client: 'Skyward for iOS',
      place: 'Denpasar, Indonesia',
      lastActive: 'Active now',
      current: true,
    ),
    SignedInDevice(
      id: 'device-macbook',
      name: 'MacBook Air',
      client: 'Safari',
      place: 'Denpasar, Indonesia',
      lastActive: '2 days ago',
      desktop: true,
    ),
    // Last opened on the July trip to Medan — wherever a device was seen,
    // the traveller really was.
    SignedInDevice(
      id: 'device-ipad',
      name: 'iPad Air',
      client: 'Skyward for iPadOS',
      place: 'Medan, Indonesia',
      lastActive: '7 weeks ago',
    ),
  ];
}
