import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'customer_cart.dart';
import 'delivery_location.dart';
import 'delivery_location_picker.dart';
import 'preview_ui.dart';
import 'products_api.dart';
import 'price_input.dart' show latinDigits;

class CheckoutDraft {
  const CheckoutDraft(this.items);
  final List<({CartLine line, int quantity, int price})> items;
  int get total =>
      items.fold(0, (sum, item) => sum + item.quantity * item.price);
}

class CheckoutPreview extends StatefulWidget {
  const CheckoutPreview({
    super.key,
    required this.languageButton,
    required this.draft,
    required this.cart,
    required this.api,
    required this.buildFooter,
    required this.onViewOrders,
  });

  static const route = '/preview/checkout';
  static const shopRoute = '/checkout';
  final Widget languageButton;
  final CheckoutDraft? draft;
  final CustomerCart cart;
  final ProductsApi api;
  final Widget Function(bool enabled) buildFooter;
  final VoidCallback onViewOrders;

  @override
  State<CheckoutPreview> createState() => _CheckoutPreviewState();
}

class _CheckoutPreviewState extends State<CheckoutPreview> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _addressFocus = FocusNode();
  DeliveryLocation? _deliveryLocation;
  bool _paymentOpen = false;
  bool _showDeliveryErrors = false;

  String get _deliveryAddress => _address.text.trim().isNotEmpty
      ? _address.text.trim()
      : _deliveryLocation?.label ?? '';

  bool _validDeliveryValue(String value, int limit) =>
      value.isNotEmpty && value.length <= limit;

  String? _deliveryError(String value, int limit, String ar, String en) =>
      _showDeliveryErrors && !_validDeliveryValue(value, limit)
      ? tr(context, ar, en)
      : null;

  int _total(String? pending) {
    if (pending == null) return widget.draft?.total ?? 0;
    final items = (jsonDecode(pending) as Map)['items'] as List;
    return items.fold<int>(
      0,
      (sum, item) =>
          sum + (item['price_minor'] as int) * (item['quantity'] as int),
    );
  }

  Future<void> _openPayment() async {
    if (_paymentOpen) return;
    final draft = widget.draft;
    final pending = widget.cart.pendingOrder;
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final address = _deliveryAddress;
    if (pending == null) {
      final firstInvalid = !_validDeliveryValue(name, 150)
          ? _nameFocus
          : !_validDeliveryValue(phone, 40)
          ? _phoneFocus
          : !_validDeliveryValue(address, 1000)
          ? _addressFocus
          : null;
      if (firstInvalid != null) {
        setState(() => _showDeliveryErrors = true);
        firstInvalid.requestFocus();
        return;
      }
    }
    _paymentOpen = true;
    FocusScope.of(context).unfocus();
    final returnToCart = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentPreview(
          language: widget.languageButton,
          buildFooter: widget.buildFooter,
          total: _total(pending),
          onViewOrders: widget.onViewOrders,
          onConfirm: pending != null || (draft?.items.isNotEmpty ?? false)
              ? () async {
                  var payload = widget.cart.pendingOrder;
                  if (payload == null) {
                    final random = Random.secure();
                    final hex = List.generate(
                      32,
                      (_) => random.nextInt(16).toRadixString(16),
                    ).join();
                    final key =
                        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
                        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
                    payload = jsonEncode({
                      'request_key': key,
                      'payment_method': 'visa_demo',
                      'name': name,
                      'phone': phone,
                      'address': address,
                      'items': [
                        for (final item in draft!.items)
                          {
                            'product_id': item.line.id,
                            'quantity': item.quantity,
                            'price_minor': item.price,
                            if (item.line.color != null)
                              'color': item.line.color,
                            if (item.line.size != null) 'size': item.line.size,
                          },
                      ],
                    });
                  }
                  await widget.cart.savePendingOrder(payload);
                  final OrderReceipt receipt;
                  try {
                    receipt = await widget.api.placeOrder(payload);
                  } on ProductsApiException catch (error) {
                    if (error.status == 409 || error.status == 422) {
                      await widget.cart.clearPendingOrder();
                    }
                    rethrow;
                  }
                  await widget.cart.completeOrder(payload);
                  return receipt;
                }
              : null,
        ),
      ),
    );
    _paymentOpen = false;
    if (mounted && returnToCart == true) Navigator.pop(context);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  Future<void> _chooseDeliveryLocation() async {
    FocusScope.of(context).unfocus();
    final location = await Navigator.of(context).push<DeliveryLocation>(
      MaterialPageRoute(
        builder: (_) => DeliveryLocationPicker(
          initialLocation:
              _deliveryLocation ??
              DeliveryLocation(address: _address.text.trim()),
          languageButton: widget.languageButton,
          footer: widget.buildFooter(true),
        ),
      ),
    );
    if (mounted && location != null) {
      setState(() => _deliveryLocation = location);
    }
  }

  Widget checkoutCard(List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    color: catalogSurface,
    elevation: 0,
    shape: catalogShape(16),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget deliveryField({
    required String id,
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    String? error,
    required TextInputType keyboardType,
    Iterable<String>? autofillHints,
    IconData? icon,
    String? hint,
    TextDirection? textDirection,
    TextInputAction? textInputAction,
  }) {
    const radius = BorderRadius.all(Radius.circular(12));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: catalogText,
            fontSize: ShopFontSize.body,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        Semantics(
          label: label,
          child: TextField(
            key: ValueKey(id),
            controller: controller,
            focusNode: focusNode,
            onChanged: (_) {
              if (_showDeliveryErrors) setState(() {});
            },
            keyboardType: keyboardType,
            autofillHints: autofillHints,
            textDirection: textDirection,
            textAlign: Directionality.of(context) == TextDirection.rtl
                ? TextAlign.right
                : TextAlign.left,
            textInputAction: textInputAction,
            decoration: InputDecoration(
              hintText: hint,
              errorText: error,
              suffixIcon: icon == null
                  ? null
                  : Icon(icon, size: 22, color: catalogMuted),
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: const OutlineInputBorder(borderRadius: radius),
              enabledBorder: const OutlineInputBorder(
                borderRadius: radius,
                borderSide: BorderSide(color: catalogBorder),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: radius,
                borderSide: BorderSide(color: catalogPrimary, width: 1.4),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget locationButton(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      foregroundColor: catalogPrimary,
      backgroundColor: catalogTint.withValues(alpha: .45),
      side: const BorderSide(color: catalogPrimary),
      minimumSize: const Size(0, 54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    ),
    onPressed: _chooseDeliveryLocation,
    child: Row(
      children: [
        const Icon(Icons.location_on_outlined, size: 25),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _deliveryLocation == null
                ? tr(context, 'حدّد موقع التوصيل', 'Choose delivery location')
                : tr(context, 'تغيير موقع التوصيل', 'Change delivery location'),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: ShopFontSize.body,
            ),
          ),
        ),
        const Icon(Icons.chevron_right, size: 23),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ShopPage(
    title: tr(context, 'إتمام الطلب', 'Checkout'),
    language: Directionality(
      textDirection: TextDirection.ltr,
      child: widget.languageButton,
    ),
    contentPadding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
    footer: widget.buildFooter(true),
    body: ListView(
      padding: const EdgeInsets.only(bottom: 14),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        ResponsivePair(
          firstFlex: 3,
          secondFlex: 2,
          spacing: 14,
          first: checkoutCard([
            Semantics(
              header: true,
              child: Text(
                tr(context, 'بيانات التوصيل', 'Delivery details'),
                style: const TextStyle(
                  color: catalogText,
                  fontSize: ShopFontSize.sectionTitle,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 16),
            AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  deliveryField(
                    id: 'checkout-name',
                    label: tr(context, 'الاسم الكامل', 'Full name'),
                    controller: _name,
                    focusNode: _nameFocus,
                    error: _deliveryError(
                      _name.text.trim(),
                      150,
                      'أدخل اسم المستلم.',
                      'Enter the recipient’s name.',
                    ),
                    keyboardType: TextInputType.name,
                    autofillHints: const [AutofillHints.name],
                    icon: Icons.person_outline,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 14),
                  deliveryField(
                    id: 'checkout-phone',
                    label: tr(context, 'رقم الهاتف', 'Phone number'),
                    controller: _phone,
                    focusNode: _phoneFocus,
                    error: _deliveryError(
                      _phone.text.trim(),
                      40,
                      'أدخل رقم هاتف للتوصيل.',
                      'Enter a delivery phone number.',
                    ),
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    textDirection: TextDirection.ltr,
                    icon: Icons.call_outlined,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            locationButton(context),
            if (_deliveryLocation case final location?)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  location.label,
                  style: const TextStyle(color: catalogMuted),
                ),
              ),
            const SizedBox(height: 16),
            deliveryField(
              id: 'checkout-address',
              label: tr(
                context,
                'عنوان التوصيل اليدوي',
                'Manual delivery address',
              ),
              hint: tr(
                context,
                'الشارع، المبنى، الطابق',
                'Street, building, floor',
              ),
              controller: _address,
              focusNode: _addressFocus,
              error: _deliveryError(
                _deliveryAddress,
                1000,
                'أدخل عنوان التوصيل أو اختر موقعًا.',
                'Enter an address or choose a delivery location.',
              ),
              keyboardType: TextInputType.streetAddress,
            ),
          ]),
          second: checkoutCard([
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr(context, 'الإجمالي', 'Total'),
                    style: const TextStyle(
                      color: catalogText,
                      fontSize: ShopFontSize.sectionTitle,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      priceLabel(
                        _total(widget.cart.pendingOrder),
                      ).replaceFirst('₪', '₪ '),
                      textDirection: TextDirection.ltr,
                      style: catalogPriceStyle.copyWith(
                        fontSize: ShopFontSize.sectionTitle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: catalogPrimary,
                foregroundColor: catalogSurface,
                minimumSize: const Size(0, 54),
                textStyle: const TextStyle(
                  fontSize: ShopFontSize.body,
                  fontWeight: FontWeight.w800,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _openPayment,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.credit_card_outlined, size: 25),
              label: Text(tr(context, 'الدفع بالفيزا', 'Continue to Visa')),
            ),
          ]),
        ),
      ],
    ),
  );
}

class PaymentPreview extends StatefulWidget {
  const PaymentPreview({
    super.key,
    required this.language,
    required this.total,
    required this.buildFooter,
    required this.onViewOrders,
    this.onConfirm,
  });

  final Widget language;
  final int total;
  final Widget Function(bool enabled) buildFooter;
  final VoidCallback onViewOrders;
  final Future<OrderReceipt> Function()? onConfirm;

  @override
  State<PaymentPreview> createState() => _PaymentPreviewState();
}

class _PaymentPreviewState extends State<PaymentPreview> {
  final form = GlobalKey<FormState>();
  final holder = TextEditingController();
  final number = TextEditingController();
  final expiry = TextEditingController();
  final securityCode = TextEditingController();
  bool saving = false;
  OrderReceipt? receipt;
  String? errorCode;

  @override
  void dispose() {
    for (final controller in [holder, number, expiry, securityCode]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> confirm() async {
    final onConfirm = widget.onConfirm;
    if (onConfirm == null || saving || receipt != null) return;
    if (!form.currentState!.validate()) {
      Scrollable.ensureVisible(form.currentContext!);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      errorCode = null;
    });
    try {
      final result = await onConfirm();
      if (mounted) {
        for (final controller in [holder, number, expiry, securityCode]) {
          controller.clear();
        }
        setState(() => receipt = result);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => errorCode = error is ProductsApiException
              ? error.code ?? (error.status == 422 ? 'delivery' : 'retry')
              : 'retry',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool get cartChanged => const {
    'unavailable',
    'stock_changed',
    'price_changed',
    'option_changed',
    'request_conflict',
  }.contains(errorCode);

  String errorMessage(BuildContext context) => switch (errorCode) {
    'unavailable' => tr(
      context,
      'أحد المنتجات لم يعد متاحاً. ارجع إلى السلة لإزالته.',
      'An item is no longer available. Return to the cart to remove it.',
    ),
    'stock_changed' => tr(
      context,
      'المخزون الحالي أقل من الكمية المطلوبة. ارجع إلى السلة لتعديلها.',
      'There is less stock than requested. Return to the cart to adjust the quantity.',
    ),
    'price_changed' => tr(
      context,
      'تغيّر سعر أحد المنتجات. راجع السعر الجديد في السلة.',
      'An item price changed. Return to the cart to review it.',
    ),
    'option_changed' => tr(
      context,
      'اللون أو المقاس المختار لم يعد متاحًا. ارجع إلى السلة لتغييره.',
      'The selected color or size is no longer available. Return to the cart to change it.',
    ),
    'request_conflict' => tr(
      context,
      'تغيّر طلب التأكيد. ارجع إلى السلة وراجع الطلب.',
      'The confirmation request changed. Return to the cart to review the order.',
    ),
    'delivery' => tr(
      context,
      'ارجع إلى صفحة الطلب وأدخل اسماً ورقم هاتف وعنوان توصيل صالحاً.',
      'Go back to checkout and enter a valid name, phone number, and delivery address.',
    ),
    _ => tr(
      context,
      'تعذر التحقق من حفظ الطلب. أعد محاولة التأكيد.',
      'Could not verify that the order was saved. Retry confirmation.',
    ),
  };

  static String digits(String value) =>
      latinDigits(value).replaceAll(RegExp(r'[^0-9]'), '');

  static TextInputFormatter groupedDigits(
    int limit,
    int group,
    String separator,
  ) => TextInputFormatter.withFunction((_, value) {
    if (!value.composing.isCollapsed) return value;
    final raw = digits(value.text);
    final clean = raw.substring(0, min(limit, raw.length));
    final text = [
      for (var start = 0; start < clean.length; start += group)
        clean.substring(start, min(start + group, clean.length)),
    ].join(separator);
    final offset = value.selection.isValid
        ? value.selection.extentOffset
        : value.text.length;
    final position = min(
      clean.length,
      digits(value.text.substring(0, offset)).length,
    );
    final separatorsBefore = position == 0 ? 0 : (position - 1) ~/ group;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: position + separatorsBefore * separator.length,
      ),
    );
  });

  Widget field({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    required FormFieldValidator<String> validate,
    List<TextInputFormatter> formatters = const [],
    bool numeric = false,
    bool obscure = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: const TextStyle(color: catalogText, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 5),
      Semantics(
        label: label,
        child: TextFormField(
          controller: controller,
          enabled:
              widget.onConfirm != null &&
              !saving &&
              !cartChanged &&
              errorCode != 'delivery',
          textDirection: numeric ? TextDirection.ltr : null,
          keyboardType: numeric ? TextInputType.number : TextInputType.text,
          textInputAction: obscure
              ? TextInputAction.done
              : TextInputAction.next,
          autofillHints: const [],
          autocorrect: false,
          enableSuggestions: false,
          obscureText: obscure,
          inputFormatters: formatters,
          validator: validate,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 19),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 11,
              vertical: 12,
            ),
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
            enabledBorder: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              borderSide: BorderSide(color: catalogBorder),
            ),
          ),
        ),
      ),
    ],
  );

  Widget cardForm() => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: catalogSurface,
    shape: catalogShape(20),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(context, 'بيانات البطاقة', 'Card details'),
              style: const TextStyle(
                color: catalogPrimary,
                fontSize: ShopFontSize.sectionTitle,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              tr(
                context,
                'محاكاة الدفع · استخدم بيانات غير حقيقية.',
                'Payment simulation · Use dummy card details.',
              ),
              style: const TextStyle(color: catalogMuted),
            ),
            const SizedBox(height: 12),
            field(
              label: tr(context, 'اسم حامل البطاقة', 'Cardholder'),
              hint: tr(context, 'الاسم على البطاقة', 'Name on card'),
              icon: Icons.person_outline,
              controller: holder,
              formatters: [LengthLimitingTextInputFormatter(60)],
              validate: (value) => value!.trim().isEmpty
                  ? tr(
                      context,
                      'أدخلي اسم حامل البطاقة',
                      'Enter a cardholder name',
                    )
                  : null,
            ),
            const SizedBox(height: 12),
            field(
              label: tr(context, 'رقم البطاقة', 'Card number'),
              hint: '0000 0000 0000 0000',
              icon: Icons.credit_card_outlined,
              controller: number,
              numeric: true,
              formatters: [groupedDigits(16, 4, ' ')],
              validate: (value) => digits(value!).length == 16
                  ? null
                  : tr(
                      context,
                      'رقم البطاقة لازم يكون 16 خانة',
                      'Enter a 16-digit card number',
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: field(
                    label: tr(context, 'تاريخ الانتهاء', 'Expiry date'),
                    hint: 'MM/YY',
                    icon: Icons.calendar_month_outlined,
                    controller: expiry,
                    numeric: true,
                    formatters: [groupedDigits(4, 2, '/')],
                    validate: (value) =>
                        RegExp(r'^(0[1-9]|1[0-2])/\d{2}$').hasMatch(value!)
                        ? null
                        : tr(context, 'أدخلي الشهر والسنة', 'Enter MM/YY'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: field(
                    label: tr(context, 'رمز الأمان', 'Security code'),
                    hint: 'CVV',
                    icon: Icons.lock_outline,
                    controller: securityCode,
                    numeric: true,
                    obscure: true,
                    formatters: [groupedDigits(3, 3, '')],
                    validate: (value) => digits(value!).length == 3
                        ? null
                        : tr(context, 'أدخلي 3 أرقام', 'Enter 3 digits'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget receiptCard(OrderReceipt saved) => Card(
    margin: EdgeInsets.zero,
    color: catalogSurface,
    shape: catalogShape(20),
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Column(
        children: [
          const CircleAvatar(
            radius: 28,
            backgroundColor: catalogTint,
            foregroundColor: catalogPrimary,
            child: Icon(Icons.check_rounded, size: 30),
          ),
          const SizedBox(height: 12),
          Text(
            saved.demoPaid
                ? tr(context, 'تم الدفع التجريبي', 'Simulated payment complete')
                : tr(context, 'تم تأكيد الطلب', 'Order confirmed'),
            style: const TextStyle(
              fontSize: ShopFontSize.sectionTitle,
              color: catalogText,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            saved.demoPaid
                ? tr(
                    context,
                    'تم حفظ الطلب رقم ${saved.id} · دفع تجريبي',
                    'Order #${saved.id} saved · Visa simulation',
                  )
                : tr(
                    context,
                    'تم حفظ الطلب رقم ${saved.id} · غير مدفوع',
                    'Order #${saved.id} saved · Unpaid',
                  ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: catalogMuted),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final canConfirm =
        widget.onConfirm != null && receipt == null && !cartChanged;
    final cardPreview = ListenableBuilder(
      listenable: Listenable.merge([holder, number, expiry]),
      builder: (context, _) {
        final entered = digits(number.text);
        final last = entered.substring(max(0, entered.length - 4));
        return _DemoVisaCard(
          lastFour: last,
          holder: holder.text.trim(),
          expiry: expiry.text,
        );
      },
    );
    return PopScope(
      canPop: !saving && receipt == null && !cartChanged,
      child: ShopPage(
        title: tr(context, 'الدفع بالفيزا', 'Visa Payment'),
        language: widget.language,
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: catalogSurface,
                  border: Border.all(color: catalogBorder),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: catalogTint,
                      foregroundColor: catalogPrimary,
                      child: Icon(Icons.receipt_long_outlined),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(tr(context, 'المبلغ المطلوب', 'Amount due')),
                    ),
                    Text(
                      priceLabel(widget.total),
                      textDirection: TextDirection.ltr,
                      style: catalogPriceStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (receipt case final saved?)
                receiptCard(saved)
              else if (cartChanged)
                cardPreview
              else
                ResponsivePair(first: cardPreview, second: cardForm()),
            ],
          ),
        ),
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (receipt != null)
              FilledButton.icon(
                onPressed: widget.onViewOrders,
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(tr(context, 'عرض طلباتي', 'View my orders')),
              ),
            if (errorCode != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  errorMessage(context),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (canConfirm)
              FilledButton.icon(
                onPressed: saving || errorCode == 'delivery' ? null : confirm,
                icon: saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_outline),
                label: Text(
                  saving
                      ? tr(context, 'جاري تأكيد الطلب…', 'Confirming…')
                      : tr(
                          context,
                          'تأكيد الدفع التجريبي',
                          'Confirm simulated payment',
                        ),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              )
            else
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: widget.onConfirm == null
                    ? () =>
                          Navigator.popUntil(context, ModalRoute.withName('/'))
                    : () => Navigator.pop(context, true),
                child: Text(
                  widget.onConfirm == null
                      ? tr(context, 'العودة للمتجر', 'Back to Store')
                      : tr(context, 'العودة للسلة', 'Back to cart'),
                ),
              ),
            widget.buildFooter(!saving),
          ],
        ),
      ),
    );
  }
}

class _DemoVisaCard extends StatelessWidget {
  const _DemoVisaCard({
    required this.lastFour,
    required this.holder,
    required this.expiry,
  });

  final String lastFour, holder, expiry;

  @override
  Widget build(BuildContext context) => Semantics(
    label: tr(context, 'معاينة بطاقة فيزا', 'Visa card preview'),
    excludeSemantics: true,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xff913552), catalogPrimary, Color(0xff421222)],
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'Inter',
            color: Colors.white,
            fontSize: ShopFontSize.body,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    Icons.contactless_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                  Text(
                    'VISA',
                    style: TextStyle(
                      fontSize: ShopFontSize.sectionTitle,
                      fontWeight: FontWeight.w800,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Icon(
                Icons.sim_card_rounded,
                color: Color(0xffeadba1),
                size: 29,
              ),
              const SizedBox(height: 8),
              Text(
                lastFour.isEmpty
                    ? '••••  ••••  ••••  ••••'
                    : '••••  ••••  ••••  $lastFour',
                style: const TextStyle(
                  fontSize: ShopFontSize.body,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 13),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      holder.isEmpty ? 'CARD HOLDER' : holder.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(expiry.isEmpty ? 'MM/YY' : expiry),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
