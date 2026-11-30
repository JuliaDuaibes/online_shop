import 'package:flutter/material.dart';

import '../../shared/widgets/preview_ui.dart';
import '../catalog/product_options.dart' show localizedProductText;
import '../../shared/theme/shop_theme.dart';
import '../catalog/products_api.dart';

class OrderHistory extends StatefulWidget {
  const OrderHistory({
    super.key,
    required this.api,
    this.admin = false,
    this.onChanged,
  });

  final ProductsApi api;
  final bool admin;
  final VoidCallback? onChanged;

  @override
  State<OrderHistory> createState() => _OrderHistoryState();
}

class _OrderHistoryState extends State<OrderHistory> {
  late Future<List<ShopOrder>> orders = widget.api.orders(admin: widget.admin);
  final updating = <int>{};

  Future<void> reload() async {
    final request = widget.api.orders(admin: widget.admin);
    setState(() {
      orders = request;
    });
    try {
      await request;
    } catch (_) {
      // The list displays the error and lets the user retry.
    }
  }

  String statusLabel(OrderStatus status) => switch (status) {
    OrderStatus.newOrder => tr(context, 'جديد', 'New'),
    OrderStatus.preparing => tr(context, 'قيد التجهيز', 'Preparing'),
    OrderStatus.shipped => tr(context, 'خرج للتوصيل', 'Out for delivery'),
    OrderStatus.delivered => tr(context, 'تم التسليم', 'Delivered'),
    OrderStatus.cancelled => tr(context, 'ملغى', 'Cancelled'),
  };

  Future<void> update(ShopOrder order, OrderStatus status) async {
    final id = order.receipt.id;
    if (updating.contains(id)) return;
    setState(() => updating.add(id));
    try {
      if (status == OrderStatus.cancelled) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(tr(context, 'إلغاء الطلب؟', 'Cancel this order?')),
            content: Text(
              tr(
                context,
                'سترجع الكميات إلى المخزون.',
                'The quantities will return to stock.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr(context, 'رجوع', 'Back')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(tr(context, 'إلغاء الطلب', 'Cancel order')),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      if (widget.admin) {
        await widget.api.updateOrder(id, status);
      } else {
        await widget.api.cancelOrder(id);
      }
      widget.onChanged?.call();
      if (mounted) await reload();
    } catch (error) {
      if (!mounted) return;
      final code = error is ProductsApiException ? error.code : null;
      if (code == 'invalid_order_status') {
        await reload();
        if (!mounted) return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (code) {
            'stock_limit' => tr(
              context,
              'إرجاع الكمية يتجاوز حد المخزون.',
              'Restoring these items would exceed the stock limit.',
            ),
            'invalid_order_status' => tr(
              context,
              'تغيّرت حالة الطلب. راجع حالته الحالية.',
              'The order status changed. Check its current status.',
            ),
            _ => tr(
              context,
              'تعذر تحديث حالة الطلب. راجع القائمة وحاول مجدداً.',
              'Could not update the order. Refresh the list and try again.',
            ),
          }),
        ),
      );
    } finally {
      if (mounted) setState(() => updating.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ShopOrder>>(
    future: orders,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: reload,
            child: Text(
              tr(
                context,
                'تعذر تحميل الطلبات. أعد المحاولة',
                'Could not load orders. Retry',
              ),
            ),
          ),
        );
      }
      final rows = snapshot.data!;
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(top: widget.admin ? 10 : 0, bottom: 10),
          itemCount: rows.isEmpty ? 1 : rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) => rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.receipt_long_outlined,
                        color: catalogPrimary,
                        size: 40,
                      ),
                      const SizedBox(height: 12),
                      Text(tr(context, 'لا توجد طلبات بعد', 'No orders yet')),
                    ],
                  ),
                )
              : orderCard(rows[index]),
        ),
      );
    },
  );

  Widget orderCard(ShopOrder order) {
    final id = order.receipt.id;
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(order.createdAt);
    final status = statusLabel(order.status);
    final cancelled = order.status == OrderStatus.cancelled;
    final colors = Theme.of(context).colorScheme;
    final accent = cancelled ? colors.error : const Color(0xff23643d);
    final statusBackground = cancelled
        ? colors.errorContainer
        : const Color(0xffd4ead8);
    return Card(
      margin: EdgeInsets.zero,
      color: Color.lerp(catalogSurface, statusBackground, .55),
      shape: catalogShape(
        widget.admin ? 20 : 22,
      ).copyWith(side: BorderSide(color: accent.withValues(alpha: .45))),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('order-$id'),
        collapsedIconColor: accent,
        iconColor: accent,
        tilePadding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: widget.admin ? 0 : 8,
        ),
        leading: CircleAvatar(
          radius: widget.admin ? 20 : 22,
          backgroundColor: statusBackground,
          foregroundColor: accent,
          child: Icon(
            cancelled ? Icons.cancel_outlined : Icons.receipt_long_outlined,
          ),
        ),
        title: Text(
          tr(context, 'طلب رقم $id', 'Order #$id'),
          style: TextStyle(
            color: catalogText,
            fontSize: ShopFontSize.body,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: widget.admin && !cancelled
            ? Text('$date · $status', style: TextStyle(color: accent))
            : Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(date),
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: statusBackground,
                        shape: const StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: ShopFontSize.caption,
                            color: cancelled ? colors.onErrorContainer : accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          for (final item in order.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        '${tr(context, item.ar, item.en)} × ${item.quantity}',
                        ?localizedProductText(
                          context,
                          item.colorAr,
                          item.colorEn,
                          item.color,
                        ),
                        ?item.size,
                      ].join(' · '),
                    ),
                  ),
                  Text(
                    priceLabel(item.price * item.quantity),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            ),
          const Divider(),
          Text(
            '${tr(context, 'الإجمالي', 'Total')} ${priceLabel(order.total)}',
            style: catalogPriceStyle,
          ),
          Text(
            order.receipt.demoPaid
                ? tr(context, 'فيزا تجريبية', 'Visa simulation')
                : tr(context, 'غير مدفوع', 'Unpaid'),
          ),
          const SizedBox(height: 8),
          Text(order.name),
          Text(order.phone),
          Text(order.address),
          if (widget.admin && order.status.next.isNotEmpty) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: PopupMenuButton<OrderStatus>(
                enabled: !updating.contains(id),
                onSelected: (status) => update(order, status),
                itemBuilder: (_) => [
                  for (final status in order.status.next)
                    PopupMenuItem(
                      value: status,
                      child: Text(statusLabel(status)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    tr(context, 'تحديث الحالة', 'Update status'),
                    style: catalogPriceStyle,
                  ),
                ),
              ),
            ),
          ],
          if (!widget.admin &&
              order.status.next.contains(OrderStatus.cancelled)) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OutlinedButton.icon(
                onPressed: updating.contains(id)
                    ? null
                    : () => update(order, OrderStatus.cancelled),
                icon: const Icon(Icons.cancel_outlined),
                label: Text(tr(context, 'إلغاء الطلب', 'Cancel order')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
