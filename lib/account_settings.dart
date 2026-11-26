import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'auth_api.dart';
import 'preview_ui.dart';

class AccountSettings extends StatefulWidget {
  const AccountSettings({
    super.key,
    required this.api,
    required this.language,
    required this.onPhotoChanged,
    required this.onSessionEnded,
    this.onSignOut,
  });

  final AuthApi api;
  final Widget language;
  final ValueChanged<Uint8List?> onPhotoChanged;
  final VoidCallback onSessionEnded;
  final VoidCallback? onSignOut;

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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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

  Widget section(String title, IconData icon, List<Widget> fields) => Card(
    margin: EdgeInsets.zero,
    shape: catalogShape(20),
    color: catalogSurface,
    clipBehavior: Clip.antiAlias,
    elevation: 0,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: catalogBlush,
          child: ListTile(
            leading: Icon(icon, color: catalogBurgundy),
            title: Semantics(
              header: true,
              child: Text(
                title,
                style: const TextStyle(
                  color: catalogBurgundy,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: fields,
          ),
        ),
      ],
    ),
  );

  Widget photoEditor() => Column(
    children: [
      ProfileAvatar(photo: replacementPhoto ?? profile?.photo, size: 84),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: busy || pickingPhoto ? null : choosePhoto,
        icon: const Icon(Icons.add_a_photo_outlined, size: 18),
        label: Text(label('تغيير الصورة', 'Change Photo')),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: profile == null || !busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          label('إعدادات الحساب', 'Account Settings'),
          style: const TextStyle(
            color: catalogBurgundy,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          widget.language,
          if (widget.onSignOut != null)
            IconButton(
              onPressed: busy ? null : widget.onSignOut,
              tooltip: label('تسجيل الخروج', 'Sign out'),
              icon: const Icon(Icons.logout),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: profile == null
          ? Center(
              child: busy
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: load,
                      child: Text(label('إعادة المحاولة', 'Retry')),
                    ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      section(
                        label('المعلومات الشخصية', 'Personal Information'),
                        Icons.person_outline,
                        [
                          photoEditor(),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: profile!.email,
                            readOnly: true,
                            textDirection: TextDirection.ltr,
                            decoration: InputDecoration(
                              labelText: label('البريد الإلكتروني', 'Email'),
                              suffixIcon: const Icon(Icons.lock_outline),
                              fillColor: catalogSurface,
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: name,
                            enabled: !busy,
                            maxLength: 150,
                            decoration: InputDecoration(
                              labelText: label('الاسم الكامل', 'Full Name'),
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: phone,
                            enabled: !busy,
                            maxLength: 40,
                            keyboardType: TextInputType.phone,
                            textDirection: TextDirection.ltr,
                            decoration: InputDecoration(
                              labelText: label('رقم الهاتف', 'Phone Number'),
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: busy || pickingPhoto ? null : save,
                            child: Text(label('حفظ التغييرات', 'Save Changes')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      section(
                        label('تغيير كلمة المرور', 'Change Password'),
                        Icons.lock_outline,
                        [
                          Form(
                            key: passwordForm,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _PasswordField(
                                  controller: current,
                                  label: label(
                                    'كلمة المرور الحالية',
                                    'Current Password',
                                  ),
                                  enabled: !busy,
                                  validator: (value) =>
                                      value!.isEmpty || value.runes.length > 256
                                      ? label(
                                          'أدخل كلمة المرور الحالية',
                                          'Enter your current password (up to 256 characters)',
                                        )
                                      : null,
                                ),
                                const SizedBox(height: 12),
                                _PasswordField(
                                  controller: replacement,
                                  label: label(
                                    'كلمة المرور الجديدة',
                                    'New Password',
                                  ),
                                  enabled: !busy,
                                  validator: (value) =>
                                      value!.runes.length < 12 ||
                                          value.runes.length > 256
                                      ? label(
                                          'استخدم من 12 إلى 256 حرفًا',
                                          'Use 12–256 characters',
                                        )
                                      : null,
                                ),
                                const SizedBox(height: 12),
                                _PasswordField(
                                  controller: confirmation,
                                  label: label(
                                    'تأكيد كلمة المرور الجديدة',
                                    'Confirm New Password',
                                  ),
                                  enabled: !busy,
                                  validator: (value) =>
                                      value != replacement.text
                                      ? label(
                                          'كلمتا المرور غير متطابقتين',
                                          'Passwords do not match',
                                        )
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: busy || pickingPhoto
                                      ? null
                                      : changePassword,
                                  child: Text(
                                    label(
                                      'تغيير كلمة المرور',
                                      'Change Password',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  label(
                                    'بعد التغيير، يلزم تسجيل الدخول من جديد.',
                                    'After changing your password, sign in again.',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (busy || pickingPhoto) const LinearProgressIndicator(),
                    ],
                  ),
                ),
              ),
            ),
    ),
  );
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.photo,
    required this.size,
    this.iconColor = catalogBurgundy,
  });

  final Uint8List? photo;
  final double size;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: catalogBlush,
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
    required this.label,
    required this.enabled,
    required this.validator,
  });

  final TextEditingController controller;
  final String label;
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
    decoration: InputDecoration(
      labelText: widget.label,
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
