import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../shared/theme/shop_theme.dart';
import '../../shared/widgets/preview_ui.dart';
import '../auth/auth_api.dart';

class AccountSettings extends StatefulWidget {
  const AccountSettings({
    super.key,
    required this.api,
    required this.language,
    required this.onPhotoChanged,
    required this.onSessionEnded,
    required this.onSignOut,
    required this.buildFooter,
  });

  final AuthApi api;
  final Widget language;
  final ValueChanged<Uint8List?> onPhotoChanged;
  final VoidCallback onSessionEnded;
  final Future<void> Function() onSignOut;
  final Widget Function(bool enabled) buildFooter;

  @override
  State<AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends State<AccountSettings> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final current = TextEditingController();
  final replacement = TextEditingController();
  final confirmation = TextEditingController();
  final passwordForm = GlobalKey<FormState>();
  AccountProfile? profile;
  Uint8List? replacementPhoto;
  bool busy = true;
  bool pickingPhoto = false;

  String label(String ar, String en) => tr(context, ar, en);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final controller in [
      name,
      phone,
      current,
      replacement,
      confirmation,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      if (error is AuthFailure && error.status == 401) {
        widget.onSessionEnded();
      } else {
        showMessage(
          error is AuthFailure && error.status == 403
              ? label(
                  'كلمة المرور الحالية غير صحيحة',
                  'Incorrect current password',
                )
              : label(
                  'تعذر إكمال الطلب. حاول مجددًا.',
                  'Could not complete the request. Try again.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() => run(() async {
    final result = await widget.api.profile();
    if (!mounted) return;
    profile = result;
    name.text = result.fullName;
    phone.text = result.phone;
    widget.onPhotoChanged(result.photo);
  });

  Future<void> choosePhoto() async {
    setState(() => pickingPhoto = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Images',
            extensions: ['jpg', 'jpeg', 'png', 'webp'],
            mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
            uniformTypeIdentifiers: [
              'public.jpeg',
              'public.png',
              'org.webmproject.webp',
            ],
          ),
        ],
      );
      if (file == null || !mounted) return;
      final length = await file.length();
      if (length == 0 || length > 2 * 1024 * 1024) {
        throw const FormatException('Invalid photo size');
      }
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
      try {
        (await codec.getNextFrame()).image.dispose();
      } finally {
        codec.dispose();
      }
      if (mounted) setState(() => replacementPhoto = bytes);
    } catch (_) {
      if (mounted) {
        showMessage(
          label(
            'اختر صورة JPEG أو PNG أو WebP بحجم لا يتجاوز ٢ ميغابايت.',
            'Choose a JPEG, PNG or WebP photo up to 2 MB.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => pickingPhoto = false);
    }
  }

  Future<void> save() => run(() async {
    final result = await widget.api.saveProfile(
      name.text,
      phone.text,
      photo: replacementPhoto,
    );
    if (!mounted) return;
    profile = result;
    replacementPhoto = null;
    name.text = result.fullName;
    phone.text = result.phone;
    widget.onPhotoChanged(result.photo);
    showMessage(label('تم حفظ التغييرات', 'Changes saved'));
  });

  void changePassword() {
    if (!passwordForm.currentState!.validate()) return;
    run(() async {
      await widget.api.changePassword(current.text, replacement.text);
      if (mounted) widget.onSessionEnded();
    });
  }

  Widget sectionTitle(String title) => Semantics(
    header: true,
    child: Text(
      title,
      style: const TextStyle(
        color: catalogPrimary,
        fontSize: ShopFontSize.sectionTitle,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  Widget field({
    required String title,
    IconData? icon,
    required Widget Function(InputDecoration) buildField,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: catalogText,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        Semantics(
          label: title,
          child: buildField(
            InputDecoration(
              suffixIcon: icon == null ? null : Icon(icon, size: 20),
              counterText: '',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: const BorderSide(color: catalogBorder),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget photoEditor() => Center(
    child: Stack(
      alignment: Alignment.bottomRight,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: catalogSurface,
            shape: BoxShape.circle,
            border: Border.all(color: catalogBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: ProfileAvatar(
              photo: replacementPhoto ?? profile?.photo,
              size: 86,
            ),
          ),
        ),
        IconButton.filled(
          onPressed: busy || pickingPhoto ? null : choosePhoto,
          tooltip: label('تغيير الصورة', 'Change Photo'),
          style: IconButton.styleFrom(
            backgroundColor: catalogPrimary,
            foregroundColor: catalogSurface,
            side: const BorderSide(color: catalogSurface, width: 2),
          ),
          icon: const Icon(Icons.photo_camera_outlined, size: 22),
        ),
      ],
    ),
  );

  Widget accountForm() => Card(
    shape: catalogShape(18),
    color: catalogSurface,
    margin: EdgeInsets.zero,
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: ResponsivePair(
        spacing: 24,
        first: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: sectionTitle(
                    label('المعلومات الشخصية', 'Personal Information'),
                  ),
                ),
                const SizedBox(width: 16),
                photoEditor(),
              ],
            ),
            const SizedBox(height: 14),
            field(
              title: label('البريد الإلكتروني', 'Email'),
              icon: Icons.lock_outline,
              buildField: (decoration) => TextFormField(
                key: const ValueKey('profile-email'),
                initialValue: profile!.email,
                readOnly: true,
                textDirection: TextDirection.ltr,
                decoration: decoration,
              ),
            ),
            field(
              title: label('الاسم الكامل', 'Full Name'),
              buildField: (decoration) => TextField(
                key: const ValueKey('profile-name'),
                controller: name,
                enabled: !busy,
                maxLength: 150,
                decoration: decoration,
              ),
            ),
            field(
              title: label('رقم الهاتف', 'Phone Number'),
              buildField: (decoration) => TextField(
                key: const ValueKey('profile-phone'),
                controller: phone,
                enabled: !busy,
                maxLength: 40,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: decoration,
              ),
            ),
            OutlinedButton(
              onPressed: busy || pickingPhoto ? null : save,
              style: OutlinedButton.styleFrom(
                foregroundColor: catalogPrimary,
                side: const BorderSide(color: catalogPrimary),
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(label('حفظ التغييرات', 'Save Changes')),
            ),
          ],
        ),
        second: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            sectionTitle(label('تغيير كلمة المرور', 'Change Password')),
            const SizedBox(height: 14),
            Form(
              key: passwordForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field(
                    title: label('كلمة المرور الحالية', 'Current Password'),
                    buildField: (decoration) => _PasswordField(
                      controller: current,
                      decoration: decoration,
                      enabled: !busy,
                      validator: (value) =>
                          value!.isEmpty || value.runes.length > 256
                          ? label(
                              'أدخل كلمة المرور الحالية',
                              'Enter your current password (up to 256 characters)',
                            )
                          : null,
                    ),
                  ),
                  field(
                    title: label('كلمة المرور الجديدة', 'New Password'),
                    buildField: (decoration) => _PasswordField(
                      controller: replacement,
                      decoration: decoration,
                      enabled: !busy,
                      validator: (value) =>
                          value!.runes.length < 12 || value.runes.length > 256
                          ? label(
                              'استخدم من 12 إلى 256 حرفًا',
                              'Use 12–256 characters',
                            )
                          : null,
                    ),
                  ),
                  field(
                    title: label(
                      'تأكيد كلمة المرور الجديدة',
                      'Confirm New Password',
                    ),
                    buildField: (decoration) => _PasswordField(
                      controller: confirmation,
                      decoration: decoration,
                      enabled: !busy,
                      validator: (value) => value != replacement.text
                          ? label(
                              'كلمتا المرور غير متطابقتين',
                              'Passwords do not match',
                            )
                          : null,
                    ),
                  ),
                  FilledButton(
                    onPressed: busy || pickingPhoto ? null : changePassword,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(label('تغيير كلمة المرور', 'Change Password')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final enabled = !busy && !pickingPhoto;
    return PopScope(
      canPop: enabled,
      child: Scaffold(
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: widget.buildFooter(enabled),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            label('حسابي', 'My account'),
                            style: const TextStyle(
                              color: catalogText,
                              fontSize: ShopFontSize.pageTitle,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      widget.language,
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (profile != null)
                          accountForm()
                        else
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Center(
                              child: busy
                                  ? const CircularProgressIndicator()
                                  : TextButton(
                                      onPressed: load,
                                      child: Text(
                                        label('إعادة المحاولة', 'Retry'),
                                      ),
                                    ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        OutlinedButton(
                          onPressed: enabled
                              ? () => run(widget.onSignOut)
                              : null,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: catalogPrimary,
                            side: const BorderSide(color: catalogPrimary),
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.logout, size: 22),
                              Expanded(
                                child: Text(
                                  label('تسجيل الخروج', 'Sign out'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: ShopFontSize.body,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 22),
                            ],
                          ),
                        ),
                        if (!enabled && profile != null)
                          const LinearProgressIndicator(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.photo,
    required this.size,
    this.iconColor = catalogPrimary,
  });

  final Uint8List? photo;
  final double size;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: catalogTint,
      child: Icon(Icons.person_outline, color: iconColor, size: size * .58),
    );
    final bytes = photo;
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: bytes == null
            ? placeholder
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.decoration,
    required this.enabled,
    required this.validator,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final bool enabled;
  final FormFieldValidator<String> validator;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    enabled: widget.enabled,
    obscureText: hidden,
    autocorrect: false,
    enableSuggestions: false,
    validator: widget.validator,
    decoration: widget.decoration.copyWith(
      suffixIcon: IconButton(
        tooltip: hidden
            ? tr(context, 'إظهار كلمة المرور', 'Show password')
            : tr(context, 'إخفاء كلمة المرور', 'Hide password'),
        onPressed: widget.enabled
            ? () => setState(() => hidden = !hidden)
            : null,
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );
}
