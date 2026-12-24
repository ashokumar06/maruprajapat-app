import 'package:flutter/material.dart';
import '../../main.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/membership_provider.dart';
import '../../providers/scholarship_provider.dart';
import '../../models/user_model.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import '../../services/api_client.dart';
import '../../services/image_validation.dart';
import '../auth/login_screen.dart';
import '../home/photo_url.dart';
import "edit_profile_screen.dart";
import 'apply_membership_screen.dart';
import 'my_applications_screen.dart';
import 'my_posts_screen.dart';
import 'saved_posts_screen.dart';
import 'app_info_screen.dart';
import 'my_businesses_screen.dart';
import 'pending_businesses_screen.dart';
import 'send_notification_screen.dart';
import 'blocked_users_screen.dart';
import 'content_reports_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().currentUserModel;
      if (user != null && user.role == 'guest') {
        context.read<MembershipProvider>().fetchMyRequests();
      }
    });
  }

  void _handleLogout(BuildContext context) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final scholarshipProvider = context.read<ScholarshipProvider>();
    await authProvider.signOut();
    scholarshipProvider.reset();
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  Future<void> _handleDeleteAccount(BuildContext context, String uid) async {
    final authProvider = context.read<AuthProvider>();
    final scholarshipProvider = context.read<ScholarshipProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    if (authProvider.firebaseUser?.uid != uid) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (!mounted || confirmed != true || authProvider.firebaseUser?.uid != uid) {
      return;
    }
    final ok = await authProvider.deleteAccount(uid);
    if (!mounted) return;
    final activeUid = authProvider.firebaseUser?.uid;
    if (activeUid != uid && !(ok && activeUid == null)) return;
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(isEnglish
              ? 'Could not delete your account. Please try again.'
              : (authProvider.error ?? 'खाता हटाया नहीं जा सका')),
        ),
      );
      return;
    }
    scholarshipProvider.reset();
    navigator.pushReplacement(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final authProvider = Provider.of<AuthProvider>(context);
    final membershipProvider = Provider.of<MembershipProvider>(context);
    final user = authProvider.currentUserModel;
    final photo = _isUploadingPhoto ? null : validatedPhotoUrl(user?.profilePhotoUrl);
    final firebaseUser = authProvider.firebaseUser;

    final screenTitle = isEnglish ? 'Profile' : 'प्रोफाइल';
    final height = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: height < kToolbarHeight ? kToolbarHeight : height,
        title: Tooltip(
          message: screenTitle,
          excludeFromSemantics: true,
          child: Text(
            screenTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ThemeConfig.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: isEnglish ? 'Settings' : 'सेटिंग्स',
            icon: const Icon(Icons.settings_outlined, color: ThemeConfig.textPrimary),
            onPressed: () => _showSettingsSheet(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 1. Profile Header
            Center(
              child: Stack(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: ThemeConfig.border,
                    foregroundImage: photo == null ? null : NetworkImage(photo),
                    onForegroundImageError: photo == null ? null : (_, _) {},
                    child: _isUploadingPhoto
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.person, size: 40, color: Colors.white),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: IconButton(
                      tooltip: isEnglish ? 'Change profile photo' : 'प्रोफ़ाइल फ़ोटो बदलें',
                      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                      padding: const EdgeInsets.all(6),
                      onPressed: _isUploadingPhoto ? null : () => _pickAndUploadPhoto(context, user?.uid),
                      icon: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: ThemeConfig.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              user?.fullName.isNotEmpty == true ? user!.fullName : (firebaseUser?.displayName ?? (isEnglish ? 'Guest' : 'अतिथि')),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: ThemeConfig.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: ThemeConfig.success.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _getRoleName(isEnglish, user?.role ?? 'guest'),
                    style: const TextStyle(color: ThemeConfig.success, fontSize: 12),
                  ),
                ),
                if (user != null && user.role != 'guest' && user.id > 0)
                  Text(
                    "${isEnglish ? 'Member ID' : 'सदस्य ID'}: MP${user.id}",
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 12),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Membership application status section
            _buildMembershipSection(context, user, membershipProvider),

            // 3. Menu Items
            Material(
              color: ThemeConfig.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: ThemeConfig.divider),
              ),
              child: Column(
                children: [
                  if (user?.role == 'member' || user?.role == 'admin' || user?.role == 'superadmin') ...[
                    _buildMenuItem(Icons.edit_document, MyPostsScreen.title(context), () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const MyPostsScreen()));
                    }),
                    _buildMenuDivider(),
                  ],
                  if (user?.role == 'admin' || user?.role == 'superadmin') ...[
                    _buildMenuItem(Icons.storefront_outlined, isEnglish ? 'Pending businesses' : 'लंबित व्यवसाय', () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PendingBusinessesScreen()),
                      );
                    }),
                    _buildMenuDivider(),
                    _buildMenuItem(Icons.campaign_outlined, isEnglish ? 'Send notice' : 'सूचना भेजें', () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SendNotificationScreen()),
                      );
                    }),
                    _buildMenuDivider(),
                    _buildMenuItem(Icons.flag_outlined, isEnglish ? 'Reported content' : 'रिपोर्ट की गई सामग्री', () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ContentReportsScreen()),
                      );
                    }),
                    _buildMenuDivider(),
                  ],
                  _buildMenuItem(Icons.block, BlockedUsersScreen.title(context), () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BlockedUsersScreen()),
                    );
                  }),
                  _buildMenuDivider(),
                  _buildMenuItem(Icons.store_mall_directory_outlined, isEnglish ? 'My businesses' : 'मेरे व्यवसाय', () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MyBusinessesScreen()),
                    );
                  }),
                  _buildMenuDivider(),
                  _buildMenuItem(Icons.assignment_outlined, isEnglish ? 'My applications' : 'मेरे आवेदन', () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MyApplicationsScreen()),
                    );
                  }),
                  _buildMenuDivider(),
                  _buildMenuItem(Icons.bookmark_border, SavedPostsScreen.title(context), () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedPostsScreen()));
                  }),
                  _buildMenuDivider(),
                  _buildMenuItem(Icons.person_outline, isEnglish ? 'My details' : 'मेरी जानकारी', () {
                    _showMyInfoSheet(context, user);
                  }),
                  _buildMenuDivider(),
                  _buildMenuItem(Icons.settings_outlined, isEnglish ? 'Settings' : 'सेटिंग्स', () {
                    _showSettingsSheet(context);
                  }),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 4. Logout Button
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 50),
              child: OutlinedButton(
                onPressed: authProvider.isLoading ? null : () => _handleLogout(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ThemeConfig.error,
                  side: const BorderSide(color: ThemeConfig.error),
                ),
                child: authProvider.isLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(ThemeConfig.error),
                        ),
                      )
                    : Text(isEnglish ? 'Log out' : 'लॉगआउट', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
              ),
            ),
            if (user != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: authProvider.isLoading
                      ? null
                      : () => _handleDeleteAccount(context, user.uid),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: Text(isEnglish ? 'Delete account' : 'खाता हटाएँ'),
                  style: TextButton.styleFrom(foregroundColor: ThemeConfig.error),
                ),
              ),
            ],
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  String _getRoleName(bool isEnglish, String role) {
    switch (role) {
      case 'admin':
      case 'superadmin':
        return isEnglish ? 'Administrator' : 'व्यवस्थापक';
      case 'member':
        return isEnglish ? 'Member' : 'सदस्य';
      case 'guest':
      default:
        return isEnglish ? 'Guest' : 'अतिथि';
    }
  }

  static const _maxPhotoSizeMb = 5;
  bool _isUploadingPhoto = false;

  Future<void> _pickAndUploadPhoto(BuildContext context, String? uid) async {
    final auth = context.read<AuthProvider>();
    if (_isUploadingPhoto || uid == null || auth.firebaseUser?.uid != uid) return;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    setState(() => _isUploadingPhoto = true);

    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 200,
        maxHeight: 200,
        imageQuality: 50,
      );
      if (image == null || !context.mounted || auth.firebaseUser?.uid != uid) return;

      final length = await image.length();
      if (!context.mounted || auth.firebaseUser?.uid != uid) return;

      if (length > _maxPhotoSizeMb * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEnglish
                  ? 'Photo exceeds $_maxPhotoSizeMb MB. Choose a smaller photo.'
                  : 'फ़ोटो $_maxPhotoSizeMb MB से बड़ी है। कृपया छोटी फ़ोटो चुनें।',
            ),
            backgroundColor: ThemeConfig.error,
          ),
        );
        return;
      }

      final readable = await canDecodePhoto(image.path);
      if (!context.mounted || auth.firebaseUser?.uid != uid) return;
      if (!readable) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isEnglish
                ? 'Cannot open this photo. Choose another photo.'
                : 'यह फ़ोटो नहीं खुल सकी। दूसरी फ़ोटो चुनें।'),
            backgroundColor: ThemeConfig.error,
          ),
        );
        return;
      }

      final dio = ApiClient().dio;
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(image.path, filename: image.name),
        'folder': 'profile_photos',
      });

      final response = await dio.post('/api/v1/upload/image', data: formData, options: ApiClient.forUser(uid));

      final data = response.data;
      final rawUrl = data is Map ? data['url'] : null;
      final newUrl = rawUrl is String ? validatedPhotoUrl(rawUrl) : null;
      if ((response.statusCode != 200 && response.statusCode != 201) ||
          newUrl == null) {
        throw const FormatException('Invalid profile photo upload response');
      }

      if (!context.mounted || auth.firebaseUser?.uid != uid) return;
      await auth.updateProfile({
        'profile_photo_url': newUrl,
      }, uid: uid);

      if (!context.mounted || auth.firebaseUser?.uid != uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEnglish
              ? 'Profile photo updated.'
              : 'प्रोफ़ाइल फ़ोटो सफलतापूर्वक अपडेट हो गई है।'),
          backgroundColor: ThemeConfig.success,
        ),
      );
    } catch (_) {
      if (!context.mounted || auth.firebaseUser?.uid != uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEnglish
              ? 'Could not update your profile photo. Please try again.'
              : 'प्रोफ़ाइल फ़ोटो अपडेट नहीं हो सकी। फिर से कोशिश करें।'),
          backgroundColor: ThemeConfig.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
      }
    }
  }

  Widget _buildMenuItem(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: ThemeConfig.textSecondary),
      title: Text(
        title,
        style: const TextStyle(
          color: ThemeConfig.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: const Icon(Icons.chevron_right, color: ThemeConfig.textHint),
      onTap: onTap,
    );
  }

  Widget _buildMenuDivider() {
    return const Divider(
      height: 1,
      thickness: 1,
      color: ThemeConfig.divider,
      indent: 16,
      endIndent: 16,
    );
  }

  Widget _buildMembershipSection(BuildContext context, UserModel? user, MembershipProvider membershipProvider) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    if (user == null || user.role != 'guest') {
      return const SizedBox.shrink();
    }

    if (membershipProvider.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20.0),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final request = membershipProvider.latestRequest;

    if (request == null) {
      // No application yet
      return Card(
        color: ThemeConfig.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: ThemeConfig.divider),
        ),
        margin: const EdgeInsets.only(bottom: 24),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ThemeConfig.primary.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.card_membership, color: ThemeConfig.primary, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEnglish
                              ? 'Membership application'
                              : 'सदस्यता आवेदन',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isEnglish
                              ? 'Become a verified member'
                              : 'सत्यापित सदस्य बनने के लिए आवेदन करें',
                          style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                isEnglish
                    ? 'Apply for membership to use community features like posting.'
                    : 'आप अभी इस समाज के सत्यापित सदस्य नहीं हैं। समुदाय की सुविधाओं (जैसे पोस्ट करना) का उपयोग करने के लिए सदस्यता का आवेदन करें।',
                style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ApplyMembershipScreen()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(
                  isEnglish
                    ? 'Apply'
                    : 'आवेदन करें', style: const TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    if (request.status == 'pending') {
      return Card(
        color: ThemeConfig.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: ThemeConfig.warning),
        ),
        margin: const EdgeInsets.only(bottom: 24),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ThemeConfig.warning.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.hourglass_empty, color: ThemeConfig.warning, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEnglish
                              ? 'Application under review'
                              : 'आवेदन समीक्षा के अधीन है',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isEnglish
                              ? 'Verification pending'
                              : 'सत्यापन लंबित (Pending Verification)',
                          style: const TextStyle(fontSize: 12, color: ThemeConfig.warning),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                isEnglish
                    ? 'We received your application. An administrator is checking your details.'
                    : 'आपका सदस्यता आवेदन प्राप्त हो गया है। व्यवस्थापक (Admin) द्वारा आपके विवरण की जांच की जा रही है। कृपया कुछ समय प्रतीक्षा करें।',
                style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary, height: 1.4),
              ),
              if (request.submittedAt?.toLocal() case final date?) ...[
                const SizedBox(height: 8),
                Text(
                  isEnglish
                      ? 'Submitted on: ${date.day}/${date.month}/${date.year}'
                      : 'जमा करने की तिथि: ${date.day}/${date.month}/${date.year}',
                  style: const TextStyle(fontSize: 11, color: ThemeConfig.textHint),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (request.status == 'correction_needed') {
      return Card(
        color: ThemeConfig.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: ThemeConfig.error),
        ),
        margin: const EdgeInsets.only(bottom: 24),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ThemeConfig.error.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.edit_note, color: ThemeConfig.error, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEnglish
                              ? 'Changes requested'
                              : 'सुधार की आवश्यकता है',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isEnglish
                              ? 'Update your details'
                              : 'विवरण में सुधार आवश्यक है',
                          style: const TextStyle(fontSize: 12, color: ThemeConfig.error),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                isEnglish
                    ? 'An administrator requested changes to your application.\nNote: ${request.adminNote ?? "Not provided"}'
                    : 'व्यवस्थापक ने आपके आवेदन में सुधार की मांग की है।\nटिप्पणी: ${request.adminNote ?? "अज्ञात"}',
                style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ApplyMembershipScreen()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(
                  isEnglish
                    ? 'Edit application'
                    : 'आवेदन में सुधार करें', style: const TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    if (request.status == 'rejected') {
      return Card(
        color: ThemeConfig.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: ThemeConfig.error),
        ),
        margin: const EdgeInsets.only(bottom: 24),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ThemeConfig.error.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.cancel_outlined, color: ThemeConfig.error, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEnglish
                              ? 'Application rejected'
                              : 'आवेदन अस्वीकृत',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isEnglish
                              ? 'Membership declined'
                              : 'अस्वीकृत (Rejected)',
                          style: const TextStyle(fontSize: 12, color: ThemeConfig.error),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                isEnglish
                    ? 'Your membership application was rejected.\nReason: ${request.adminNote ?? "Not provided"}'
                    : 'आपका सदस्यता आवेदन अस्वीकृत कर दिया गया है।\nकारण: ${request.adminNote ?? "अज्ञात"}',
                style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ApplyMembershipScreen()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(
                  isEnglish
                    ? 'Apply again'
                    : 'पुनः आवेदन करें', style: const TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  void _showMyInfoSheet(BuildContext context, UserModel? user) {
    if (user == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final isEnglish = Localizations.localeOf(context).languageCode == 'en';
        final unavailable = isEnglish ? 'Unavailable' : 'अप्राप्य';
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isEnglish ? 'My details' : 'मेरी जानकारी (My Profile Info)',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  )
                ],
              ),
              const SizedBox(height: 16),
              const Divider(color: ThemeConfig.divider),
              const SizedBox(height: 8),
              _buildDetailRow(isEnglish ? 'Full name' : 'पूरा नाम', user.fullName.isNotEmpty ? user.fullName : (isEnglish ? 'Guest' : 'अतिथि')),
              _buildDetailRow(isEnglish ? 'Father’s name' : 'पिता का नाम', user.fatherName.isNotEmpty ? user.fatherName : unavailable),
              _buildDetailRow(isEnglish ? 'Phone number' : 'फोन नंबर', user.contactNumber.isNotEmpty ? user.contactNumber : unavailable),
              _buildDetailRow(isEnglish ? 'Village' : 'गाँव', user.village.isNotEmpty ? user.village : unavailable),
              _buildDetailRow(isEnglish ? 'District' : 'जिला', user.district.isNotEmpty ? user.district : unavailable),
              _buildDetailRow(isEnglish ? 'Gotra' : 'गोत्र', user.gotra.isNotEmpty ? user.gotra : unavailable),
              _buildDetailRow(isEnglish ? 'Role' : 'भूमिका (Role)', _getRoleName(isEnglish, user.role)),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(isEnglish ? 'Edit details' : 'जानकारी संपादित करें (Edit Info)', style: const TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showSettingsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        final currentLocale = Localizations.localeOf(context);
        final isEnglish = currentLocale.languageCode == 'en';
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEnglish ? 'Select language' : 'भाषा चुनें / Select Language',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.language, color: ThemeConfig.primary),
                title: const Text('हिंदी (Hindi)', style: TextStyle(fontWeight: FontWeight.bold)),
                trailing: currentLocale.languageCode == 'hi' ? const Icon(Icons.check, color: ThemeConfig.success) : null,
                onTap: () {
                  MyApp.setLocale(context, const Locale('hi', ''));
                  Navigator.pop(context);
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.language, color: ThemeConfig.primary),
                title: const Text('English', style: TextStyle(fontWeight: FontWeight.bold)),
                trailing: currentLocale.languageCode == 'en' ? const Icon(Icons.check, color: ThemeConfig.success) : null,
                onTap: () {
                  MyApp.setLocale(context, const Locale('en', ''));
                  Navigator.pop(context);
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.info_outline, color: ThemeConfig.primary),
                title: Text(isEnglish ? 'App info' : 'ऐप जानकारी (App Info)', style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AppInfoScreen()),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(label, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 14)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}


class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final confirmWord = isEnglish ? 'DELETE' : 'हटाएँ';
    return AlertDialog(
      scrollable: true,
      title: Text(isEnglish ? 'Delete account' : 'खाता हटाएँ'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isEnglish
                ? 'Your profile information will be permanently deleted and you will be signed out. '
                    'Your posts and complaints will remain anonymous.'
                : 'आपकी प्रोफाइल जानकारी स्थायी रूप से हटा दी जाएगी और आप लॉगआउट हो जाएँगे। '
                    'आपकी पोस्ट और शिकायतें बिना नाम के बनी रहेंगी।',
          ),
          const SizedBox(height: 12),
          Text(isEnglish
              ? 'Type "$confirmWord" to confirm'
              : 'पुष्टि के लिए "$confirmWord" लिखें'),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(isEnglish ? 'Cancel' : 'रद्द करें'),
        ),
        TextButton(
          onPressed: _controller.text.trim() == confirmWord
              ? () => Navigator.of(context).pop(true)
              : null,
          style: TextButton.styleFrom(foregroundColor: ThemeConfig.error),
          child: Text(isEnglish ? 'Delete' : 'हटाएँ'),
        ),
      ],
    );
  }
}
