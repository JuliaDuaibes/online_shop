import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import 'checkout_ui.dart';
import 'customer_cart.dart';
import 'delivery_location.dart';
import 'delivery_location_picker.dart';
import 'preview_ui.dart';
import 'products_api.dart';

class CheckoutDraft {
  const CheckoutDraft(this.items);
  final List<({int id, int quantity, int price})> items;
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
  });

  static const route = '/preview/checkout';
  static const shopRoute = '/checkout';
  final Widget languageButton;
  final CheckoutDraft? draft;
  final CustomerCart cart;
  final ProductsApi api;

  @override
  State<CheckoutPreview> createState() => _CheckoutPreviewState();
}

class _CheckoutPreviewState extends State<CheckoutPreview> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  DeliveryLocation? _deliveryLocation;
  bool _paymentOpen = false;

  Future<void> _openPayment() async {
    if (_paymentOpen) return;
    _paymentOpen = true;
    final draft = widget.draft;
    final pending = widget.cart.pendingOrder;
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final address = _address.text.trim().isNotEmpty
        ? _address.text.trim()
        : _deliveryLocation?.label ?? '';
    final items = pending == null
        ? null
        : (jsonDecode(pending) as Map)['items'] as List;
    final total =
        items?.fold<int>(
          0,
          (sum, item) =>
              sum + (item['price_minor'] as int) * (item['quantity'] as int),
        ) ??
        draft?.total ??
        0;
    final returnToCart = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentPreview(
          language: widget.languageButton,
          total: total,
          onConfirm: pending != null || (draft?.items.isNotEmpty ?? false)
              ? () async {
                  if (pending == null &&
                      (name.isEmpty ||
                          name.length > 150 ||
                          phone.isEmpty ||
                          phone.length > 40 ||
                          address.isEmpty ||
                          address.length > 1000)) {
                    throw const ProductsApiException(422, null);
                  }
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
                      'name': name,
                      'phone': phone,
                      'address': address,
                      'items': [
                        for (final item in draft!.items)
                          {
                            'product_id': item.id,
                            'quantity': item.quantity,
                            'price_minor': item.price,
                          },
                      ],
                    });
                  }
                  await widget.cart.savePendingOrder(payload);
                  final int orderId;
                  try {
                    orderId = await widget.api.placeOrder(payload);
                  } on ProductsApiException catch (error) {
                    if (error.status == 409 || error.status == 422) {
                      await widget.cart.clearPendingOrder();
                    }
                    rethrow;
                  }
                  await widget.cart.completeOrder(payload);
                  return orderId;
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
        ),
      ),
    );
    if (mounted && location != null) {
      setState(() => _deliveryLocation = location);
    }
  }

  @override
  Widget build(BuildContext context) => CheckoutSurface(
    title: tr(context, 'إتمام الطلب', 'Checkout'),
    language: widget.languageButton,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 42, 18, 16),
            children: [
              AutofillGroup(
                child: Column(
                  children: [
                    TextField(
                      controller: _name,
                      keyboardType: TextInputType.name,
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                      decoration: checkoutField(tr(context, 'الاسم', 'Name')),
                    ),
                    const SizedBox(height: 28),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: checkoutField(
                        tr(context, 'رقم الهاتف', 'Phone number'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 42),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: catalogBurgundy,
                  backgroundColor: catalogSurface,
                  side: const BorderSide(color: catalogBurgundy, width: 1.4),
                  minimumSize: const Size(0, 68),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                ),
                onPressed: _chooseDeliveryLocation,
                child: Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _deliveryLocation == null
                            ? tr(
                                context,
                                'حدّد موقع التوصيل',
                                'Choose delivery location',
                              )
                            : tr(
                                context,
                                'تغيير موقع التوصيل',
                                'Change delivery location',
                              ),
                        style: const TextStyle(
                          color: catalogText,
                          fontWeight: FontWeight.w700,
                          fontSize: 21,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios, size: 18),
                  ],
                ),
              ),
              if (_deliveryLocation case final location?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Text(
                    location.label,
                    style: const TextStyle(color: catalogMuted),
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _address,
                keyboardType: TextInputType.streetAddress,
                decoration: checkoutField(
                  tr(
                    context,
                    'عنوان التوصيل اليدوي',
                    'Manual delivery address',
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(color: catalogBorder),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 4,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr(context, 'الإجمالي', 'Total'),
                      style: const TextStyle(
                        color: catalogText,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      priceLabel(widget.draft?.total ?? 0)
                          .replaceFirst('₪', '₪ '),
                      textDirection: TextDirection.ltr,
                      style: catalogPriceStyle.copyWith(fontSize: 26),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: checkoutActionStyle,
                onPressed: _openPayment,
                child: Text(tr(context, 'جرّب الدفع', 'Try Payment')),
              ),
            ],
          ),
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
    this.onConfirm,
  });

  static const route = '/preview/payment';
  final Widget language;
  final int total;
  final Future<int> Function()? onConfirm;

  @override
  State<PaymentPreview> createState() => _PaymentPreviewState();
}

class _PaymentPreviewState extends State<PaymentPreview> {
  bool saving = false;
  int? orderId;
  String? errorCode;

  Future<void> confirm() async {
    if (saving || orderId != null) return;
    setState(() {
      saving = true;
      errorCode = null;
    });
    try {
      final id = await widget.onConfirm!();
      if (mounted) setState(() => orderId = id);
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

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving && orderId == null && !cartChanged,
    child: ShopPage(
      title: tr(context, 'محاكاة الدفع', 'Payment Simulation'),
      language: widget.language,
      body: CenteredContent(
        child: Column(
          children: [
            Chip(
              backgroundColor: catalogBlush,
              side: BorderSide.none,
              label: Text(tr(context, 'تجربة فقط', 'Demo only')),
            ),
            const SizedBox(height: 28),
            const ShopIllustration(Icons.credit_card_outlined),
            const SizedBox(height: 32),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: catalogBlush,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Text(
                    tr(context, 'المبلغ المطلوب', 'Amount due'),
                    style: const TextStyle(fontSize: 20, color: catalogMuted),
                  ),
                  Text(
                    priceLabel(widget.total),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            if (errorCode != null) Text(errorMessage(context)),
            if (orderId != null)
              Text(
                tr(
                  context,
                  'تم حفظ الطلب رقم $orderId · غير مدفوع',
                  'Order #$orderId saved · Unpaid',
                ),
              ),
          ],
        ),
      ),
      footer: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: widget.onConfirm != null && orderId == null && !cartChanged
            ? FilledButton(
                onPressed: saving || errorCode == 'delivery' ? null : confirm,
                child: Text(tr(context, 'تأكيد الطلب', 'Confirm order')),
              )
            : OutlinedButton(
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
      ),
    ),
  );
}
