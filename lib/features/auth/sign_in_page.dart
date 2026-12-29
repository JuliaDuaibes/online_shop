import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../shared/localization/shop_localizations.dart';
import '../../shared/theme/shop_theme.dart';
import '../../shared/widgets/preview_ui.dart';
import 'auth_api.dart';

const _burgundy = Color(0xff750d30);
const _paper = Color(0xfffaf5f5);
const _line = Color(0xffd9c1c3);
const _ink = Color(0xff62535b);

class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.onToggleLanguage,
    required this.api,
    this.register = false,
    required this.onAuthenticated,
  });

  final VoidCallback onToggleLanguage;
  final AuthApi api;
  final bool register;
  final Future<void> Function(ShopUser) onAuthenticated;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final fullName = TextEditingController();
  final phone = TextEditingController();
  final confirmation = TextEditingController();
  bool obscureConfirmation = true;
  bool busy = false;
  bool obscurePassword = true;
  int? errorStatus;

  @override
  void dispose() {
    fullName.dispose();
    phone.dispose();
    confirmation.dispose();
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
      final user = widget.register
          ? await widget.api.signUp(
              fullName: fullName.text,
              phone: phone.text,
              email: email.text,
              password: password.text,
              confirmation: confirmation.text,
            )
          : await widget.api.signIn(email.text.trim(), password.text);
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
    409 when widget.register => shopText(context, 'auth.emailTaken'),
    422 when widget.register => shopText(context, 'auth.checkDetails'),
    401 when widget.register => shopText(context, 'auth.storeConnectionFailed'),
    401 => shopText(context, 'auth.invalidEmailOrPassword'),
    422 => shopText(context, 'auth.checkYourEmailAndPassword'),
    _ => shopText(context, 'auth.storeConnectionFailed'),
  };

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      backgroundColor: widget.register ? null : _paper,
      body: !widget.register
          ? signInLayout(context)
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 34, 16, 16),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: LanguageButton(
                            onPressed: widget.onToggleLanguage,
                          ),
                        ),
                        const SizedBox(height: 26),
                        buildForm(context),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    ),
  );

  Widget signInLayout(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final inset = (width * .08).clamp(20.0, 48.0);
        final top = (width * .048).clamp(14.0, 32.0);
        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: CustomPaint(
            painter: const _CornerWaves(),
            child: Stack(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      safe.left + inset,
                      safe.top + top + 74,
                      safe.right + inset,
                      safe.bottom + 64,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 490),
                        child: buildForm(context),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: safe.top + top,
                  right: safe.right + top,
                  child: languageSelector(context),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget languageSelector(BuildContext context) => OutlinedButton(
    onPressed: widget.onToggleLanguage,
    style: OutlinedButton.styleFrom(
      backgroundColor: _paper,
      foregroundColor: _burgundy,
      side: const BorderSide(color: _line, width: 1.2),
      shape: const StadiumBorder(),
      minimumSize: const Size(96, 40),
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    child: Row(
      textDirection: TextDirection.ltr,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.language_rounded, size: 23, color: _burgundy),
        const SizedBox(width: 8),
        Text(
          shopText(context, 'common.switchLanguage'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const Icon(Icons.arrow_drop_down, size: 24, color: _burgundy),
      ],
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
              shopText(
                context,
                widget.register ? 'auth.signUp' : 'auth.welcomeBack',
              ),
              textAlign: widget.register ? TextAlign.start : TextAlign.center,
              style: TextStyle(
                color: widget.register ? catalogPrimary : _burgundy,
                fontSize: widget.register
                    ? ShopFontSize.pageTitle
                    : (MediaQuery.sizeOf(context).width * .082).clamp(
                        30.0,
                        46.0,
                      ),
                fontWeight: widget.register ? FontWeight.w700 : FontWeight.w800,
                height: 1.15,
              ),
            ),
          ),
          if (!widget.register) ...[
            const SizedBox(height: 12),
            Text(
              shopText(context, 'auth.signInToTheStore'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _ink, fontSize: 19),
            ),
          ],
          SizedBox(height: widget.register ? 16 : 32),
          if (widget.register) ...[
            for (final isPhone in [false, true]) ...[
              TextFormField(
                controller: isPhone ? phone : fullName,
                enabled: !busy,
                keyboardType: isPhone
                    ? TextInputType.phone
                    : TextInputType.name,
                textDirection: isPhone ? TextDirection.ltr : null,
                textInputAction: TextInputAction.next,
                autofillHints: [
                  isPhone ? AutofillHints.telephoneNumber : AutofillHints.name,
                ],
                maxLength: isPhone ? 40 : 150,
                decoration: fieldDecoration(
                  shopText(
                    context,
                    isPhone ? 'account.phoneNumber' : 'account.fullName',
                  ),
                  isPhone ? Icons.phone_outlined : Icons.person_outline,
                  counterText: '',
                ),
                validator: (value) {
                  final length = value?.trim().runes.length ?? 0;
                  if (length == 0) return shopText(context, 'auth.required');
                  return length > (isPhone ? 40 : 150)
                      ? shopText(context, 'auth.checkDetails')
                      : null;
                },
              ),
              const SizedBox(height: 14),
            ],
          ],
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
              shopText(context, 'common.email'),
              Icons.mail_outline_rounded,
            ),
            validator: (value) => value?.trim().contains('@') == true
                ? null
                : shopText(context, 'auth.enterAValidEmail'),
          ),
          const SizedBox(height: 14),
          for (final confirm in [false, if (widget.register) true]) ...[
            if (confirm) const SizedBox(height: 14),
            passwordField(context, confirm),
          ],
          SizedBox(height: widget.register ? 25 : 32),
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
            style: !widget.register
                ? FilledButton.styleFrom(
                    backgroundColor: _burgundy,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(56),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : FilledButton.styleFrom(
                    backgroundColor: catalogPrimary,
                    foregroundColor: catalogSurface,
                    minimumSize: const Size.fromHeight(51),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 8,
                    ),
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
                        ? shopText(context, 'auth.pleaseWait')
                        : shopText(
                            context,
                            widget.register ? 'auth.signUp' : 'auth.signIn',
                          ),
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
          SizedBox(height: widget.register ? 8 : 20),
          TextButton(
            onPressed: busy
                ? null
                : () {
                    if (widget.register) {
                      Navigator.of(context).pop();
                      return;
                    }
                    FocusScope.of(context).unfocus();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SignInPage(
                          register: true,
                          api: widget.api,
                          onAuthenticated: widget.onAuthenticated,
                          onToggleLanguage: widget.onToggleLanguage,
                        ),
                      ),
                    );
                  },
            child: widget.register
                ? Text(shopText(context, 'auth.existingCustomer'))
                : registrationLink(context),
          ),
        ],
      ),
    ),
  );

  Widget registrationLink(BuildContext context) {
    final label = shopText(context, 'auth.newCustomer');
    final split = label.indexOf(RegExp('[?؟]')) + 1;
    return Text.rich(
      TextSpan(
        text: label.substring(0, split),
        children: [
          TextSpan(
            text: label.substring(split),
            style: const TextStyle(
              color: _burgundy,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline,
              decorationColor: _burgundy,
            ),
          ),
        ],
      ),
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 16,
        color: busy ? catalogMuted : _ink,
        fontWeight: FontWeight.w400,
      ),
    );
  }

  Widget passwordField(BuildContext context, bool confirm) {
    final hidden = confirm ? obscureConfirmation : obscurePassword;
    final last = confirm || !widget.register;
    return TextFormField(
      controller: confirm ? confirmation : password,
      enabled: !busy,
      obscureText: hidden,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      style: const TextStyle(color: catalogMuted, fontSize: ShopFontSize.body),
      maxLength: 256,
      autofillHints: [
        widget.register ? AutofillHints.newPassword : AutofillHints.password,
      ],
      decoration: fieldDecoration(
        shopText(context, confirm ? 'auth.confirmPassword' : 'auth.password'),
        Icons.lock_outline_rounded,
        counterText: '',
        suffixIcon: IconButton(
          onPressed: () => setState(() {
            if (confirm) {
              obscureConfirmation = !hidden;
            } else {
              obscurePassword = !hidden;
            }
          }),
          tooltip: shopText(
            context,
            hidden ? 'common.showPassword' : 'common.hidePassword',
          ),
          icon: Icon(
            hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
        ),
      ),
      onFieldSubmitted: last ? (_) => submit() : null,
      validator: (value) {
        if (value == null || value.isEmpty) {
          return shopText(context, 'auth.enterYourPassword');
        }
        if (confirm && value != password.text) {
          return shopText(context, 'account.passwordsDoNotMatch');
        }
        if (widget.register &&
            !confirm &&
            (value.runes.length < 12 || value.runes.length > 256)) {
          return shopText(context, 'account.passwordLength');
        }
        return null;
      },
    );
  }

  InputDecoration fieldDecoration(
    String label,
    IconData icon, {
    String? counterText,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(widget.register ? 14 : 17),
    );
    final primary = widget.register ? catalogPrimary : _burgundy;
    final error = Theme.of(context).colorScheme.error;
    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.never,
      labelStyle: TextStyle(
        color: widget.register ? catalogMuted : _ink,
        fontSize: widget.register ? ShopFontSize.body : 18,
      ),
      prefixIcon: Icon(icon),
      prefixIconConstraints: widget.register
          ? null
          : const BoxConstraints(minWidth: 60),
      prefixIconColor: primary,
      suffixIcon: suffixIcon,
      suffixIconColor: primary,
      counterText: counterText,
      filled: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: border,
      enabledBorder: border.copyWith(
        borderSide: widget.register
            ? const BorderSide(color: catalogBorder)
            : const BorderSide(color: _line, width: 1.2),
      ),
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
      errorBorder: border.copyWith(borderSide: BorderSide(color: error)),
      focusedErrorBorder: border.copyWith(
        borderSide: BorderSide(color: error, width: 1.5),
      ),
    );
  }
}

class _CornerWaves extends CustomPainter {
  const _CornerWaves();

  @override
  void paint(Canvas canvas, Size size) {
    // Normalized curves follow the corners independently of the form width.
    final width = math.min(size.width, size.height * 1.35);
    final height = math.min(size.height, width * 1.45);
    final paint = Paint();
    canvas.save();
    canvas.scale(width, height);
    canvas.drawPath(
      Path()
        ..lineTo(.455, 0)
        ..cubicTo(.325, .082, .117, .035, 0, .21)
        ..close(),
      paint..color = const Color(0xffedd8de),
    );
    canvas.drawPath(
      Path()
        ..lineTo(.385, 0)
        ..cubicTo(.255, .046, .078, .095, 0, .21)
        ..close(),
      paint..color = const Color(0xff9c3a5a),
    );
    canvas.drawPath(
      Path()
        ..lineTo(.244, 0)
        ..cubicTo(.158, .064, .071, .088, 0, .159)
        ..close(),
      paint..color = _burgundy,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(size.width, size.height);
    canvas.scale(-width, -height);
    canvas.drawPath(
      Path()
        ..lineTo(.488, 0)
        ..cubicTo(.312, .073, .188, .024, 0, .104)
        ..close(),
      paint..color = const Color(0xffeedde0),
    );
    canvas.drawPath(
      Path()
        ..lineTo(.368, 0)
        ..cubicTo(.204, .041, .102, .115, 0, .119)
        ..close(),
      paint..color = const Color(0xffe6cbd2),
    );
    canvas.drawPath(
      Path()
        ..lineTo(.377, 0)
        ..cubicTo(.223, .027, .147, .082, 0, .072)
        ..close(),
      paint..color = _burgundy,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CornerWaves oldDelegate) => false;
}
