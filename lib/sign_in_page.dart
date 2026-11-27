import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_api.dart';
import 'preview_ui.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.onToggleLanguage,
    required this.api,
    required this.onAuthenticated,
  });

  final VoidCallback onToggleLanguage;
  final AuthApi api;
  final Future<void> Function(ShopUser) onAuthenticated;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool obscurePassword = true;
  int? errorStatus;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      errorStatus = null;
    });
    try {
      final user = await widget.api.signIn(email.text.trim(), password.text);
      if (mounted) {
        TextInput.finishAutofillContext();
        await widget.onAuthenticated(user);
      }
    } on AuthFailure catch (error) {
      if (mounted) setState(() => errorStatus = error.status);
    } catch (_) {
      if (mounted) setState(() => errorStatus = 0);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String errorText(BuildContext context) => switch (errorStatus) {
    401 => tr(
      context,
      'البريد الإلكتروني أو كلمة المرور غير صحيحة',
      'Invalid email or password',
    ),
    422 => tr(
      context,
      'تحقق من البريد الإلكتروني وكلمة المرور',
      'Check your email and password',
    ),
    _ => tr(
      context,
      'تعذر الاتصال بالمتجر. حاول مجددًا.',
      'Could not reach the store. Try again.',
    ),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(10, 34, 10, 13),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: LanguageButton(onPressed: widget.onToggleLanguage),
              ),
            ),
            const SizedBox(height: 26),
            ResponsivePair(
              spacing: 26,
              first: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .65,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Transform.scale(
                      scale: 1.07,
                      alignment: Alignment.topCenter,
                      child: Image.asset(
                        'assets/images/sign_in_hero.png',
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
              second: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: buildForm(context),
              ),
            ),
            const SizedBox(height: 24),
            const ShopTrustFooter(),
          ],
        ),
      ),
    ),
  );

  Widget buildForm(BuildContext context) => AutofillGroup(
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              tr(context, 'أهلًا بعودتك', 'Welcome back'),
              style: const TextStyle(
                color: catalogPrimary,
                fontSize: ShopFontSize.pageTitle,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(context, 'سجّل دخولك إلى المتجر', 'Sign in to the store'),
            style: const TextStyle(
              color: catalogMuted,
              fontSize: ShopFontSize.body,
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: email,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            textDirection: TextDirection.ltr,
            textAlign: Directionality.of(context) == TextDirection.rtl
                ? TextAlign.right
                : TextAlign.left,
            textInputAction: TextInputAction.next,
            style: const TextStyle(
              color: catalogMuted,
              fontSize: ShopFontSize.body,
            ),
            autofillHints: const [AutofillHints.email],
            decoration: fieldDecoration(
              tr(context, 'البريد الإلكتروني', 'Email'),
              Icons.mail_outline_rounded,
            ),
            validator: (value) => value?.trim().contains('@') == true
                ? null
                : tr(
                    context,
                    'أدخل بريدًا إلكترونيًا صالحًا',
                    'Enter a valid email',
                  ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: password,
            enabled: !busy,
            obscureText: obscurePassword,
            textInputAction: TextInputAction.done,
            style: const TextStyle(
              color: catalogMuted,
              fontSize: ShopFontSize.body,
            ),
            maxLength: 256,
            autofillHints: const [AutofillHints.password],
            decoration: fieldDecoration(
              tr(context, 'كلمة المرور', 'Password'),
              Icons.lock_outline_rounded,
              counterText: '',
              suffixIcon: IconButton(
                onPressed: () => setState(() {
                  obscurePassword = !obscurePassword;
                }),
                tooltip: obscurePassword
                    ? tr(context, 'إظهار كلمة المرور', 'Show password')
                    : tr(context, 'إخفاء كلمة المرور', 'Hide password'),
                icon: Icon(
                  obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            onFieldSubmitted: (_) => submit(),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return tr(context, 'أدخل كلمة المرور', 'Enter your password');
              }
              return null;
            },
          ),
          const SizedBox(height: 25),
          if (errorStatus != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  errorText(context),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          FilledButton(
            onPressed: busy ? null : submit,
            style: FilledButton.styleFrom(
              backgroundColor: catalogPrimary,
              foregroundColor: catalogSurface,
              minimumSize: const Size.fromHeight(51),
              visualDensity: VisualDensity.standard,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: ShopFontSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 24),
                Expanded(
                  child: Text(
                    busy
                        ? tr(context, 'جارٍ التحميل…', 'Please wait…')
                        : tr(context, 'تسجيل الدخول', 'Sign in'),
                    textAlign: TextAlign.center,
                  ),
                ),
                Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.arrow_back
                      : Icons.arrow_forward,
                  size: 24,
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  InputDecoration fieldDecoration(
    String label,
    IconData icon, {
    String? counterText,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(14));
    final error = Theme.of(context).colorScheme.error;
    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.never,
      labelStyle: const TextStyle(
        color: catalogMuted,
        fontSize: ShopFontSize.body,
      ),
      prefixIcon: Icon(icon),
      prefixIconColor: catalogPrimary,
      suffixIcon: suffixIcon,
      suffixIconColor: catalogPrimary,
      counterText: counterText,
      filled: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: border,
      enabledBorder: border.copyWith(
        borderSide: const BorderSide(color: catalogBorder),
      ),
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: catalogPrimary, width: 1.5),
      ),
      errorBorder: border.copyWith(borderSide: BorderSide(color: error)),
      focusedErrorBorder: border.copyWith(
        borderSide: BorderSide(color: error, width: 1.5),
      ),
    );
  }
}
