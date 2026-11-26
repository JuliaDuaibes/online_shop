import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'store_data.dart';
import 'store_widgets.dart';

class Storefront extends StatefulWidget {
  const Storefront({super.key, this.data});

  final StoreData? data;

  @override
  State<Storefront> createState() => _StorefrontState();
}

class _StorefrontState extends State<Storefront> {
  final _cart = <String, int>{};
  Catalog _catalog = const Catalog([], []);
  String _query = '';
  String? _category;
  bool _cartOpen = false;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = widget.data;
    if (data == null || _loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final catalog = await data.catalog();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        if (!catalog.categories.any((row) => row['id'] == _category))
          _category = null;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _change(Product product, int delta) {
    final quantity = (_cart[product.id] ?? 0) + delta;
    if (delta > 0 &&
        (quantity > product.stock ||
            quantity > 99 ||
            (_cart.length >= 100 && !_cart.containsKey(product.id))))
      return;
    setState(() {
      if (quantity <= 0) {
        _cart.remove(product.id);
      } else {
        _cart[product.id] = quantity;
      }
    });
  }

  Future<void> _openProduct(Product product) async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(product.name)),
          body: StoreBody(
            children: [
              for (final path in product.photos)
                ProductPhoto(data: widget.data!, path: path),
              Text(
                product.name,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(product.description),
              PriceText(product.price),
              if (product.stock == 0) const Text('نفد المخزون'),
              FilledButton(
                onPressed:
                    product.stock > (_cart[product.id] ?? 0) &&
                        (_cart[product.id] ?? 0) < 99 &&
                        (_cart.length < 100 || _cart.containsKey(product.id))
                    ? () => Navigator.pop(context, true)
                    : null,
                child: const Text('أضف إلى السلة'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || added != true) return;
    _change(product, 1);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('أضيف إلى السلة')));
  }

  Future<void> _checkout(List<RowData> items, int total) async {
    final result = await Navigator.of(context).push<CheckoutResult>(
      MaterialPageRoute(
        builder: (_) =>
            CheckoutPage(data: widget.data!, items: items, total: total),
      ),
    );
    if (!mounted || result == null) return;
    if (result.reference != null) {
      setState(_cart.clear);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تم استلام طلبك'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('رقم الطلب'),
              SelectableText(
                result.reference!,
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تم'),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message!)));
    }
    if (mounted) await _load();
  }

  List<Widget> _shop() {
    final query = _query.trim().toLowerCase();
    final visible = _catalog.products.where(
      (product) =>
          (_category == null || product.categoryId == _category) &&
          (product.name.toLowerCase().contains(query) ||
              product.description.toLowerCase().contains(query)),
    );
    return [
      Text('المنتجات', style: Theme.of(context).textTheme.headlineMedium),
      if (_catalog.products.isNotEmpty)
        TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(
            labelText: 'ابحث عن منتج',
            prefixIcon: Icon(Icons.search),
          ),
        ),
      if (_catalog.categories.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('الكل'),
              selected: _category == null,
              onSelected: (_) => setState(() => _category = null),
            ),
            for (final row in _catalog.categories)
              ChoiceChip(
                label: Text(row['name'] as String),
                selected: _category == row['id'],
                onSelected: (selected) => setState(
                  () => _category = selected ? row['id'] as String : null,
                ),
              ),
          ],
        ),
      if (visible.isEmpty && !_loading && !_failed)
        EmptyState(
          _catalog.products.isEmpty
              ? 'لا توجد منتجات متاحة حالياً.'
              : 'لا توجد منتجات مطابقة.',
        ),
      for (final product in visible)
        Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openProduct(product),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (product.photos.isNotEmpty)
                  ProductPhoto(
                    data: widget.data!,
                    path: product.photos.first,
                    height: 200,
                  ),
                ListTile(
                  title: Text(product.name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PriceText(product.price),
                      if (product.stock == 0) const Text('نفد المخزون'),
                    ],
                  ),
                  trailing: const Icon(
                    Icons.chevron_right),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _cartContents() {
    final products = {
      for (final product in _catalog.products) product.id: product,
    };
    var total = 0;
    var valid = _cart.isNotEmpty;
    final items = <RowData>[];
    final rows = <Widget>[];
    for (final entry in _cart.entries) {
      final product = products[entry.key];
      if (product == null) {
        valid = false;
        rows.add(
          ListTile(
            title: const Text('منتج غير متاح'),
            trailing: TextButton(
              onPressed: () => setState(() => _cart.remove(entry.key)),
              child: const Text('إزالة'),
            ),
          ),
        );
        continue;
      }
      final quantity = entry.value;
      final available = quantity <= product.stock;
      valid = valid && available;
      total += product.price * quantity;
      items.add({
        'product_id': product.id,
        'quantity': quantity,
        'price_minor': product.price,
      });
      rows.add(
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                PriceText(product.price * quantity),
                if (!available) Text('الكمية المتوفرة: ${product.stock}'),
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _change(product, -1),
                      tooltip: 'إنقاص الكمية',
                      icon: const Icon(Icons.remove),
                    ),
                    Text('$quantity'),
                    IconButton(
                      onPressed: quantity < product.stock && quantity < 99
                          ? () => _change(product, 1)
                          : null,
                      tooltip: 'زيادة الكمية',
                      icon: const Icon(Icons.add),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _cart.remove(entry.key)),
                      child: const Text('إزالة'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    return [
      Text('السلة', style: Theme.of(context).textTheme.headlineMedium),
      if (_cart.isEmpty) const EmptyState('السلة فارغة.'),
      ...rows,
      if (_cart.isNotEmpty) ...[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [const Text('المجموع'), PriceText(total)],
        ),
        FilledButton(
          onPressed: valid && !_loading && !_failed
              ? () => _checkout(items, total)
              : null,
          child: const Text('متابعة الطلب'),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final count = _cart.values.fold(0, (sum, quantity) => sum + quantity);
    return Scaffold(
      appBar: AppBar(
        title: const Text('المتجر'),
        actions: [
          if (widget.data != null)
            IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
              tooltip: 'تحديث',
            ),
          Badge(
            label: Text('$count'),
            isLabelVisible: count > 0,
            child: IconButton(
              onPressed: () => setState(() => _cartOpen = !_cartOpen),
              tooltip: _cartOpen ? 'المنتجات' : 'السلة',
              icon: Icon(
                _cartOpen
                    ? Icons.storefront_outlined
                    : Icons.shopping_bag_outlined,
              ),
            ),
          ),
          IconButton(
            onPressed: () async {
              await Navigator.pushNamed(context, '/admin');
              if (mounted) await _load();
            },
            icon: const Icon(Icons.manage_accounts_outlined),
            tooltip: 'الإدارة',
          ),
        ],
      ),
      body: StoreBody(
        children: [
          if (_loading) const LinearProgressIndicator(),
          if (_failed)
            RetryMessage(message: 'تعذر تحديث المنتجات.', retry: _load),
          ...(_cartOpen ? _cartContents() : _shop()),
        ],
      ),
    );
  }
}

class CheckoutResult {
  const CheckoutResult({this.reference, this.message});
  final String? reference, message;
}

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({
    super.key,
    required this.data,
    required this.items,
    required this.total,
  });

  final StoreData data;
  final List<RowData> items;
  final int total;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  RowData? _request;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final field in [_name, _phone, _city, _address]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || (_request == null && !_form.currentState!.validate())) return;
    setState(() {
      _busy = true;
      _error = null;
      _request ??= {
        'p_request_id': newId(),
        'p_name': _name.text.trim(),
        'p_phone': latinDigits(_phone.text.trim()),
        'p_city': _city.text.trim(),
        'p_address': _address.text.trim(),
        'p_items': widget.items,
      };
    });
    try {
      final reference = await widget.data.checkout(_request!);
      if (mounted) Navigator.pop(context, CheckoutResult(reference: reference));
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = switch (error.message) {
        'price_changed' => 'تغيّر سعر أحد المنتجات. راجع السلة قبل المتابعة.',
        'stock_changed' => 'تغيّر توفر أحد المنتجات. راجع الكميات في السلة.',
        _ => null,
      };
      if (message != null) {
        Navigator.pop(context, CheckoutResult(message: message));
      } else {
        setState(() {
          if (error.message == 'invalid_order') _request = null;
          _error = error.message == 'invalid_order'
              ? 'راجع بيانات التوصيل ثم حاول مجدداً.'
              : 'تعذر تأكيد الطلب. أعد المحاولة للتحقق من نفس الطلب.';
        });
      }
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'تعذر تأكيد الطلب. أعد المحاولة للتحقق من نفس الطلب.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _request == null,
    child: Scaffold(
      appBar: AppBar(title: const Text('إتمام الطلب')),
      body: Form(
        key: _form,
        child: StoreBody(
          children: [
            const Text('الدفع عند الاستلام'),
            PriceText(widget.total),
            StoreField(
              controller: _name,
              label: 'الاسم الكامل',
              limit: 150,
              enabled: _request == null,
            ),
            StoreField(
              controller: _phone,
              label: 'رقم الهاتف',
              limit: 25,
              enabled: _request == null,
              keyboard: TextInputType.phone,
              direction: TextDirection.ltr,
              validator: (value) {
                final phone = latinDigits(value?.trim() ?? '');
                final digits = phone.replaceAll(RegExp(r'[^0-9]'), '').length;
                return RegExp(r'^[+0-9 ()-]{7,25}$').hasMatch(phone) &&
                        digits >= 7 &&
                        digits <= 15
                    ? null
                    : 'أدخل رقم هاتف صالحاً';
              },
            ),
            StoreField(
              controller: _city,
              label: 'المدينة',
              limit: 100,
              enabled: _request == null,
            ),
            StoreField(
              controller: _address,
              label: 'عنوان التوصيل',
              limit: 500,
              lines: 3,
              enabled: _request == null,
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(
                _busy
                    ? 'جارٍ إرسال الطلب…'
                    : _request == null
                    ? 'تأكيد الطلب'
                    : 'إعادة المحاولة',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
