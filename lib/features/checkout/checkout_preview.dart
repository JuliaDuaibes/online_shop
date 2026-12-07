import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../shared/localization/shop_localizations.dart';
import '../../shared/widgets/preview_ui.dart';
import '../cart/cart_state.dart';
import '../catalog/products_api.dart';
import 'delivery_location.dart';
import 'delivery_location_picker.dart';
import '../../shared/utils/price_input.dart' show latinDigits;
import '../../shared/theme/shop_theme.dart';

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

  String? _deliveryError(String value, int limit, String key) =>
      _showDeliveryErrors && !_validDeliveryValue(value, limit)
      ? shopText(context, key)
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
                ? shopText(context, 'checkout.chooseDeliveryLocation')
                : shopText(context, 'checkout.changeDeliveryLocation'),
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
    title: shopText(context, 'common.checkout'),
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
                shopText(context, 'checkout.deliveryDetails'),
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
                    label: shopText(context, 'checkout.fullName'),
                    controller: _name,
                    focusNode: _nameFocus,
                    error: _deliveryError(
                      _name.text.trim(),
                      150,
                      'checkout.enterRecipientName',
                    ),
                    keyboardType: TextInputType.name,
                    autofillHints: const [AutofillHints.name],
                    icon: Icons.person_outline,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 14),
                  deliveryField(
                    id: 'checkout-phone',
                    label: shopText(context, 'checkout.phoneNumber'),
                    controller: _phone,
                    focusNode: _phoneFocus,
                    error: _deliveryError(
                      _phone.text.trim(),
                      40,
                      'checkout.enterADeliveryPhoneNumber',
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
              label: shopText(context, 'checkout.manualDeliveryAddress'),
              hint: shopText(context, 'checkout.streetBuildingFloor'),
              controller: _address,
              focusNode: _addressFocus,
              error: _deliveryError(
                _deliveryAddress,
                1000,
                'checkout.enterDeliveryAddress',
              ),
              keyboardType: TextInputType.streetAddress,
            ),
          ]),
          second: checkoutCard([
            Row(
              children: [
                Expanded(
                  child: Text(
                    shopText(context, 'common.total'),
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
                      priceLabel(_total(widget.cart.pendingOrder))
                          .replaceFirst('₪', '₪ '),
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
              label: Text(shopText(context, 'checkout.continueToVisa')),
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
    'unavailable' => shopText(context, 'checkout.itemUnavailable'),
    'stock_changed' => shopText(context, 'checkout.stockChanged'),
    'price_changed' => shopText(context, 'checkout.priceChanged'),
    'option_changed' => shopText(context, 'checkout.optionChanged'),
    'request_conflict' => shopText(
      context,
      'checkout.confirmationRequestChanged',
    ),
    'delivery' => shopText(context, 'checkout.invalidDeliveryDetails'),
    _ => shopText(context, 'checkout.orderConfirmationFailed'),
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
              shopText(context, 'checkout.cardDetails'),
              style: const TextStyle(
                color: catalogPrimary,
                fontSize: ShopFontSize.sectionTitle,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              shopText(context, 'checkout.simulatedPaymentHint'),
              style: const TextStyle(color: catalogMuted),
            ),
            const SizedBox(height: 12),
            field(
              label: shopText(context, 'checkout.cardholder'),
              hint: shopText(context, 'checkout.nameOnCard'),
              icon: Icons.person_outline,
              controller: holder,
              formatters: [LengthLimitingTextInputFormatter(60)],
              validate: (value) => value!.trim().isEmpty
                  ? shopText(context, 'checkout.enterACardholderName')
                  : null,
            ),
            const SizedBox(height: 12),
            field(
              label: shopText(context, 'checkout.cardNumber'),
              hint: '0000 0000 0000 0000',
              icon: Icons.credit_card_outlined,
              controller: number,
              numeric: true,
              formatters: [groupedDigits(16, 4, ' ')],
              validate: (value) => digits(value!).length == 16
                  ? null
                  : shopText(context, 'checkout.enterA16DigitCardNumber'),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: field(
                    label: shopText(context, 'checkout.expiryDate'),
                    hint: 'MM/YY',
                    icon: Icons.calendar_month_outlined,
                    controller: expiry,
                    numeric: true,
                    formatters: [groupedDigits(4, 2, '/')],
                    validate: (value) =>
                        RegExp(r'^(0[1-9]|1[0-2])/\d{2}$').hasMatch(value!)
                        ? null
                        : shopText(context, 'checkout.enterMmYy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: field(
                    label: shopText(context, 'checkout.securityCode'),
                    hint: 'CVV',
                    icon: Icons.lock_outline,
                    controller: securityCode,
                    numeric: true,
                    obscure: true,
                    formatters: [groupedDigits(3, 3, '')],
                    validate: (value) => digits(value!).length == 3
                        ? null
                        : shopText(context, 'checkout.enter3Digits'),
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
                ? shopText(context, 'checkout.simulatedPaymentComplete')
                : shopText(context, 'checkout.orderConfirmed'),
            style: const TextStyle(
              fontSize: ShopFontSize.sectionTitle,
              color: catalogText,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            saved.demoPaid
                ? shopText(context, 'checkout.simulatedPaymentOrderSaved', {
                    'id': saved.id,
                  })
                : shopText(context, 'checkout.unpaidOrderSaved', {
                    'id': saved.id,
                  }),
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
    return PopScope(
      canPop: !saving && receipt == null && !cartChanged,
      child: ShopPage(
        title: shopText(context, 'checkout.visaPayment'),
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
                      child: Text(shopText(context, 'checkout.amountDue')),
                    ),
                    Text(
                      priceLabel(widget.total),
                      textDirection: TextDirection.ltr,
                      style: catalogPriceStyle,
                    ),
                  ],
                ),
              ),
              if (!cartChanged) const SizedBox(height: 16),
              if (receipt case final saved?)
                receiptCard(saved)
              else if (!cartChanged)
                cardForm(),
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
                label: Text(shopText(context, 'checkout.viewMyOrders')),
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
                      ? shopText(context, 'checkout.confirming')
                      : shopText(context, 'checkout.confirmSimulatedPayment'),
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
                      ? shopText(context, 'checkout.backToStore')
                      : shopText(context, 'checkout.backToCart'),
                ),
              ),
            widget.buildFooter(!saving),
          ],
        ),
      ),
    );
  }
}
