import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import '../home/widgets/airport_sheet.dart';
import 'widgets/profile_kit.dart';

/// The account holder's own details: photo, name, how to reach them, and the
/// airport every search starts from.
///
/// Nothing is written until Save, and Save stays faded until something has
/// actually changed — so backing out is always safe and always obvious.
/// Checks wait for the first Save before turning anything red, the same
/// courtesy the sign-up form extends.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final UserProfile _original = AccountStore.instance.profile;

  late final TextEditingController _first = TextEditingController(
    text: _original.firstName,
  );
  late final TextEditingController _last = TextEditingController(
    text: _original.lastName,
  );
  late final TextEditingController _email = TextEditingController(
    text: _original.email,
  );
  late final TextEditingController _phone = TextEditingController(
    text: _original.phone,
  );

  late Airport _home = _original.homeAirport;
  late String? _avatar = _original.avatarUrl;
  bool _checked = false;

  static final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? get _firstError =>
      _checked && _first.text.trim().isEmpty ? 'Enter your first name' : null;

  String? get _lastError =>
      _checked && _last.text.trim().isEmpty ? 'Enter your last name' : null;

  String? get _emailError {
    if (!_checked) return null;
    final String value = _email.text.trim();
    if (value.isEmpty) return 'Enter your email';
    if (!_emailShape.hasMatch(value)) return "That doesn't look like an email";
    return null;
  }

  String? get _phoneError {
    if (!_checked) return null;
    final int digits = _phone.text.replaceAll(RegExp(r'\D'), '').length;
    if (digits == 0) return 'Enter a phone number for flight alerts';
    if (digits < 8 || digits > 15) return 'Include the country code — +62 …';
    return null;
  }

  bool get _dirty =>
      _first.text.trim() != _original.firstName ||
      _last.text.trim() != _original.lastName ||
      _email.text.trim() != _original.email ||
      _phone.text.trim() != _original.phone ||
      _home.code != _original.homeAirport.code ||
      _avatar != _original.avatarUrl;

  void _changed() => setState(() {});

  void _save() {
    FocusScope.of(context).unfocus();
    setState(() => _checked = true);
    if (_firstError != null ||
        _lastError != null ||
        _emailError != null ||
        _phoneError != null) {
      HapticFeedback.mediumImpact();
      return;
    }
    HapticFeedback.lightImpact();
    AccountStore.instance.updateProfile(
      UserProfile(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        homeAirport: _home,
        avatarUrl: _avatar,
      ),
    );
    showProfileToast(context, 'Profile saved');
    Navigator.of(context).pop();
  }

  Future<void> _pickHome() async {
    final Airport? picked = await showAirportSheet(
      context,
      title: 'Home airport',
      selected: _home,
    );
    if (picked != null) setState(() => _home = picked);
  }

  bool _uploading = false;

  void _changePhoto() {
    showAppSheet<void>(
      context,
      title: 'Profile photo',
      subtitle: 'How you appear across Skyward',
      children: [
        Builder(
          builder: (sheet) => Column(
            children: [
              SheetAction(
                icon: AppIcons.camera,
                label: 'Take a photo',
                onTap: () {
                  Navigator.of(sheet).pop();
                  _pickAndUpload(ImageSource.camera);
                },
              ),
              SheetAction(
                icon: AppIcons.gallery,
                label: 'Choose from library',
                onTap: () {
                  Navigator.of(sheet).pop();
                  _pickAndUpload(ImageSource.gallery);
                },
              ),
              if (_avatar != null)
                SheetAction(
                  icon: AppIcons.photoRemove,
                  label: 'Remove photo',
                  subtitle: 'Your initials show instead',
                  danger: true,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    setState(() => _avatar = null);
                    showProfileToast(
                      context,
                      'Photo removed — save to keep it',
                      icon: AppIcons.gallery,
                      aboveBar: true,
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Picks a photo from the camera or gallery, uploads it to Supabase storage,
  /// and points the avatar at the uploaded image's public URL. Nothing is
  /// persisted to the profile until the user taps Save.
  Future<void> _pickAndUpload(ImageSource source) async {
    if (_uploading) return;
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (picked == null) return;

      final String? userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) {
        if (mounted) {
          showProfileToast(context, 'Sign in to change your photo',
              aboveBar: true);
        }
        return;
      }

      setState(() => _uploading = true);
      if (mounted) {
        showProfileToast(context, 'Uploading photo…',
            icon: AppIcons.gallery, aboveBar: true);
      }

      final Uint8List bytes = await picked.readAsBytes();
      // Unique name per upload — upsert:false avoids the storage 403 RLS error.
      final String fileName =
          'profile-photos/$userId-${DateTime.now().millisecondsSinceEpoch}.jpg';

      await Supabase.instance.client.storage.from('profile-photos').uploadBinary(
            fileName,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );

      final String publicUrl = Supabase.instance.client.storage
          .from('profile-photos')
          .getPublicUrl(fileName);

      if (!mounted) return;
      setState(() => _avatar = publicUrl);
      showProfileToast(
        context,
        'Photo ready — save to keep it',
        icon: AppIcons.gallery,
        aboveBar: true,
      );
    } catch (_) {
      if (mounted) {
        showProfileToast(context, "Couldn't upload that photo — try again",
            aboveBar: true);
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String name = '${_first.text.trim()} ${_last.text.trim()}'.trim();

    return FeaturePage(
      title: 'Edit profile',
      bottomBar: FormActionBar(
        label: 'Save changes',
        onTap: _dirty ? _save : null,
      ),
      children: [
        FadeInUp(
          child: _AvatarBlock(
            name: name.isEmpty ? '?' : name,
            imageUrl: _avatar,
            onTap: _changePhoto,
          ),
        ),
        const SizedBox(height: 24),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardHeading(
                    title: 'Your name',
                    caption:
                        'How we greet you. The name on your passport lives '
                        'under Travel documents.',
                  ),
                  LabeledField(
                    label: 'First name',
                    icon: AppIcons.user,
                    hint: 'Arya',
                    controller: _first,
                    errorText: _firstError,
                    capitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.givenName],
                    onChanged: (_) => _changed(),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Last name',
                    icon: AppIcons.user,
                    hint: 'Pratama',
                    controller: _last,
                    errorText: _lastError,
                    capitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.familyName],
                    onChanged: (_) => _changed(),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardHeading(
                    title: 'Contact',
                    caption:
                        'Where tickets, receipts and gate changes are sent.',
                  ),
                  LabeledField(
                    label: 'Email',
                    icon: AppIcons.mail,
                    hint: 'you@example.com',
                    controller: _email,
                    errorText: _emailError,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    onChanged: (_) => _changed(),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Mobile',
                    icon: AppIcons.call,
                    hint: '+62 812 3456 7890',
                    controller: _phone,
                    errorText: _phoneError,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    onChanged: (_) => _changed(),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 3,
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardHeading(
                    title: 'Home airport',
                    caption: 'Every new search starts from here.',
                  ),
                  PickerField(
                    label: 'Flying from',
                    icon: AppIcons.location,
                    value: '${_home.city} · ${_home.name}',
                    note: _CodeMark(code: _home.code),
                    onTap: _pickHome,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The portrait, large, with a camera badge pinned to it and a line under it
/// — the photo is the first thing on the page, so changing it is too.
class _AvatarBlock extends StatelessWidget {
  const _AvatarBlock({
    required this.name,
    required this.imageUrl,
    required this.onTap,
  });

  final String name;
  final String? imageUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: PressEffect(
        onTap: onTap,
        scale: 0.96,
        child: Column(
          children: [
            SizedBox(
              width: 104,
              height: 104,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      shape: BoxShape.circle,
                      border: AppColors.cardBorder,
                    ),
                    child: UserAvatar(name: name, imageUrl: imageUrl, size: 94),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 2,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.surface, width: 3),
                      ),
                      child: const Icon(
                        AppIcons.camera,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Change photo',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "DPS" set in a small white well at the end of the airport pill — the same
/// mark the airport picker leads each row with.
class _CodeMark extends StatelessWidget {
  const _CodeMark({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: AppColors.innerBorder,
      ),
      child: Text(
        code,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: AppColors.ink,
        ),
      ),
    );
  }
}
