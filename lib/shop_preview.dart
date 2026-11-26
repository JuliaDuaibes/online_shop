import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'checkout_preview.dart';
import 'customer_cart.dart';
import 'preview_ui.dart';
import 'store_data.dart' show latinDigits, parsePrice;

class Category {
  const Category(this.id, this.ar, this.en);

  final String id, ar, en;
  String label(BuildContext context) => tr(context, ar, en);
}

class PreviewProduct {
  const PreviewProduct(
    this.ar,
    this.en,
    this.description,
    this.price,
    this.stock,
    this.category, {
    this.id,
    this.imageName,
    this.image,
    this.availableForSale = true,
    this.published = true,
    this.deleted = false,
  });

  final String ar, en, description;
  final int? id;
  final int price, stock;
  final String category;
  final String? imageName;
  final Uint8List? image;
  final bool availableForSale, published, deleted;

  String name(BuildContext context) => tr(context, ar, en);
}

typedef Filters = ({String? category, int? min, int? max, bool inStock});
const Filters noFilters = (
  category: null,
  min: null,
  max: null,
  inStock: false,
);

class ShopPreview extends StatefulWidget {
  const ShopPreview({
    super.key,
    required this.language,
    required this.profileAvatar,
    required this.loadProducts,
    required this.loadCategories,
    required this.customerCart,
    this.startInCart = false,
    this.addedProduct,
    this.back = false,
  });

  final Widget language;
  final Widget profileAvatar;
  final Future<List<PreviewProduct>> Function() loadProducts;
  final Future<List<Category>> Function() loadCategories;
  final CustomerCart customerCart;
  final bool startInCart;
  final PreviewProduct? addedProduct;
  final bool back;

  @override
  State<ShopPreview> createState() => _ShopPreviewState();
}

class _ShopPreviewState extends State<ShopPreview> {
  late bool cart = widget.startInCart;
  late Future<List<PreviewProduct>> products = widget.loadProducts();
  final search = TextEditingController();
  Filters filters = noFilters;

  @override
  void initState() {
    super.initState();
    if (widget.addedProduct case final product?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) addProduct(product);
      });
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> openFilters() async {
    FocusScope.of(context).unfocus();
    final selection = await showModalBottomSheet<Filters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      barrierColor: catalogText.withValues(alpha: .32),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      constraints: const BoxConstraints(maxWidth: 540),
      builder: (_) =>
          _FilterSheet(initial: filters, loadCategories: widget.loadCategories),
    );
    if (mounted && selection != null) setState(() => filters = selection);
  }

  Future<void> changeQuantity(PreviewProduct product, int quantity) async {
    final id = product.id;
    if (id == null) return;
    await changeCartQuantity(id, quantity);
  }

  Future<void> changeCartQuantity(int id, int quantity) async {
    try {
      await widget.customerCart.changeQuantity(id, quantity);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, 'تعذر حفظ السلة', 'Could not save the cart'),
          ),
        ),
      );
    }
  }

  void addProduct(PreviewProduct product) {
    final count = widget.customerCart.quantity(product.id);
    if (count < product.stock) changeQuantity(product, count + 1);
  }

  void openProduct(PreviewProduct product) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetails(
          product: product,
          language: widget.language,
          onAdd: () {
            addProduct(product);
            setState(() => cart = true);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.customerCart,
    builder: (context, _) => buildPage(context),
  );

  Widget buildPage(BuildContext context) {
    final storeLabel = tr(context, 'المتجر', 'Store');
    final cartLabel = tr(context, 'السلة', 'Cart');
    return ShopPage(
      title: cart ? cartLabel : storeLabel,
      language: widget.language,
      profileAvatar: widget.profileAvatar,
      layout: ShopLayout.storefront,
      back: widget.back,
      body: FutureBuilder(
        future: products,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            final catalog = snapshot.data!;
            return cart
                ? buildCart(context, catalog)
                : buildStore(context, catalog);
          }
          return Center(
            child: snapshot.hasError
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr(
                          context,
                          'تعذر تحميل المنتجات',
                          'Could not load products',
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => products = widget.loadProducts()),
                        child: Text(tr(context, 'إعادة المحاولة', 'Retry')),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          );
        },
      ),
      footer: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            tab(storeLabel, Icons.storefront_outlined, false),
            const SizedBox(width: 6),
            tab(cartLabel, Icons.shopping_basket_outlined, true),
          ],
        ),
      ),
    );
  }

  Widget tab(String label, IconData icon, bool isCart) {
    final selected = cart == isCart;
    final color = selected ? catalogBurgundy : catalogText;
    final count = widget.customerCart.itemCount;
    return Expanded(
      child: Semantics(
        selected: selected,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: OutlinedButton.icon(
            onPressed: () => setState(() {
              if (isCart != cart) products = widget.loadProducts();
              cart = isCart;
            }),
            style: OutlinedButton.styleFrom(
              foregroundColor: color,
              backgroundColor: selected ? catalogBlush : catalogSurface,
              minimumSize: const Size(0, 44),
              side: selected
                  ? BorderSide.none
                  : const BorderSide(color: catalogBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            icon: Badge.count(
              count: count,
              isLabelVisible: isCart && count > 0,
              backgroundColor: catalogBurgundy,
              child: Icon(icon, size: 24),
            ),
            label: Text(label),
          ),
        ),
      ),
    );
  }

  Widget buildStore(BuildContext context, List<PreviewProduct> products) {
    final query = search.text.trim().toLowerCase();
    final results = products
        .where(
          (product) =>
              (product.ar.contains(query) ||
                  product.en.toLowerCase().contains(query)) &&
              (filters.category == null ||
                  filters.category == product.category) &&
              (filters.min == null || product.price >= filters.min!) &&
              (filters.max == null || product.price <= filters.max!) &&
              (!filters.inStock || product.stock > 0),
        )
        .toList();

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: tr(context, 'ابحث عن منتج', 'Search products'),
                  hintStyle: const TextStyle(color: catalogMuted),
                  prefixIcon: const Icon(Icons.search, color: catalogBurgundy),
                  filled: true,
                  fillColor: catalogSurface,
                  isDense: true,
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 42,
                    minHeight: 42,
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
            const SizedBox(width: 6),
            IconButton.outlined(
              tooltip: tr(context, 'تصفية المنتجات', 'Filter products'),
              onPressed: openFilters,
              style: IconButton.styleFrom(
                minimumSize: const Size(46, 44),
                backgroundColor: filters == noFilters
                    ? catalogSurface
                    : catalogBlush,
                shape: catalogShape(11),
              ),
              icon: const Icon(Icons.tune, color: catalogBurgundy),
            ),
          ],
        ),
        Expanded(
          child: results.isEmpty
              ? empty(
                  Icons.shopping_bag_outlined,
                  products.isEmpty
                      ? tr(context, 'لا توجد منتجات بعد', 'No products yet')
                      : tr(
                          context,
                          'لا توجد منتجات مطابقة',
                          'No matching products',
                        ),
                )
              : buildProductGrid(results),
        ),
      ],
    );
  }

  Widget buildProductGrid(List<PreviewProduct> results) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 6.0;
      const inset = 3.0;
      final tileWidth = (constraints.maxWidth - gap) / 2;
      final photoHeight = (tileWidth - inset * 2) * .88;
      final textHeight = MediaQuery.textScalerOf(context).scale(17) * 2.4;
      return GridView.builder(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
          mainAxisExtent:
              photoHeight + (textHeight + 10).clamp(52.0, double.infinity),
        ),
        itemCount: results.length,
        itemBuilder: (context, index) {
          final product = results[index];
          final canAdd =
              widget.customerCart.quantity(product.id) < product.stock;
          return Card.outlined(
            margin: EdgeInsets.zero,
            color: catalogSurface,
            clipBehavior: Clip.antiAlias,
            shape: catalogShape(10),
            child: Padding(
              padding: const EdgeInsets.all(inset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: photoHeight,
                    child: Semantics(
                      button: true,
                      label: product.name(context),
                      child: InkWell(
                        onTap: () => openProduct(product),
                        borderRadius: BorderRadius.circular(7),
                        child: CatalogPhoto(bytes: product.image, radius: 7),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => openProduct(product),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name(context),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: catalogText,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      height: 1.1,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    tr(
                                      context,
                                      '${priceLabel(product.price).substring(1)} ₪',
                                      priceLabel(product.price),
                                    ),
                                    textDirection: TextDirection.ltr,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: catalogPriceStyle.copyWith(
                                      height: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: tr(
                              context,
                              'أضف ${product.name(context)} للسلة',
                              'Add ${product.name(context)} to cart',
                            ),
                            onPressed: canAdd
                                ? () => addProduct(product)
                                : null,
                            icon: const _BasketPlusIcon(),
                            style: IconButton.styleFrom(
                              foregroundColor: catalogBurgundy,
                              disabledForegroundColor: catalogMuted,
                              backgroundColor: catalogBlush,
                              disabledBackgroundColor: catalogBeige,
                              visualDensity: VisualDensity.compact,
                              minimumSize: const Size(38, 40),
                              padding: const EdgeInsets.all(5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(7),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  Widget buildCart(BuildContext context, List<PreviewProduct> catalog) {
    final quantities = widget.customerCart.quantities;
    final pending = widget.customerCart.pendingOrder != null;
    if (quantities.isEmpty && !pending) {
      return empty(
        Icons.shopping_basket_outlined,
        tr(context, 'سلتك فارغة', 'Your cart is empty'),
      );
    }
    final byId = {for (final product in catalog) product.id: product};
    final draft = CheckoutDraft([
      for (final entry in quantities.entries)
        if (byId[entry.key] case final product?)
          (id: entry.key, quantity: entry.value, price: product.price),
    ]);
    final valid =
        quantities.isNotEmpty &&
        quantities.entries.every(
          (entry) => entry.value <= (byId[entry.key]?.stock ?? 0),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              for (final entry in quantities.entries)
                Builder(
                  builder: (context) {
                    final product = byId[entry.key];
                    final stock = product?.stock ?? 0;
                    return Card.outlined(
                      child: ListTile(
                        title: Text(
                          product?.name(context) ??
                              tr(
                                context,
                                'المنتج رقم ${entry.key}',
                                'Product #${entry.key}',
                              ),
                        ),
                        subtitle: Text(
                          product == null
                              ? tr(
                                  context,
                                  'المنتج غير متاح. أزله من السلة.',
                                  'Product unavailable. Remove it from your cart.',
                                )
                              : entry.value > stock
                              ? tr(
                                  context,
                                  'المتوفر الآن: $stock. خفّض الكمية.',
                                  '$stock available now. Reduce the quantity.',
                                )
                              : tr(
                                  context,
                                  'الكمية: ${entry.value} · ${priceLabel(product.price)} للقطعة',
                                  'Quantity: ${entry.value} · ${priceLabel(product.price)} each',
                                ),
                        ),
                        trailing: IconButton(
                          tooltip: product == null
                              ? tr(context, 'إزالة المنتج', 'Remove product')
                              : tr(context, 'إزالة قطعة', 'Remove one'),
                          onPressed: pending
                              ? null
                              : () => changeCartQuantity(
                                  entry.key,
                                  product == null
                                      ? 0
                                      : entry.value > stock
                                      ? stock
                                      : entry.value - 1,
                                ),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        FilledButton(
          onPressed: valid || pending
              ? () async {
                  await Navigator.pushNamed(
                    context,
                    CheckoutPreview.shopRoute,
                    arguments: draft,
                  );
                  if (mounted) {
                    setState(() {
                      products = widget.loadProducts();
                    });
                  }
                }
              : null,
          child: Text(
            pending
                ? tr(context, 'متابعة تأكيد الطلب', 'Resume order confirmation')
                : tr(context, 'إتمام الطلب', 'Checkout'),
          ),
        ),
      ],
    );
  }

  Widget empty(IconData icon, String label) => CenteredContent(
    child: Column(
      children: [
        ShopIllustration(icon),
        const SizedBox(height: 16),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );
}

class _BasketPlusIcon extends StatelessWidget {
  const _BasketPlusIcon();

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      const Icon(Icons.shopping_basket_outlined, size: 22),
      Transform.translate(
        offset: const Offset(0, 3),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: IconTheme.of(context).color == catalogMuted
                ? catalogBeige
                : catalogBlush,
          ),
          child: const Icon(Icons.add, size: 10),
        ),
      ),
    ],
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.loadCategories});
  final Future<List<Category>> Function() loadCategories;
  final Filters initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  final form = GlobalKey<FormState>();
  final categoryField = GlobalKey<FormFieldState<String>>();
  static const fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(9)),
    borderSide: BorderSide(color: catalogBorder),
  );
  late Future<List<Category>> categories = widget.loadCategories();
  late bool inStock = widget.initial.inStock;
  late final min = priceController(widget.initial.min);
  late final max = priceController(widget.initial.max);

  TextEditingController priceController(int? value) => TextEditingController(
    text: value == null ? '' : priceLabel(value).substring(1),
  );

  int? parse(String text) {
    final normalized = latinDigits(text.trim()).replaceAll('٫', '.');
    if (RegExp(r'^0+(?:\.0{1,2})?$').hasMatch(normalized)) return 0;
    return parsePrice(normalized);
  }

  @override
  void dispose() {
    min.dispose();
    max.dispose();
    super.dispose();
  }

  Widget labeledField(String label, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      const SizedBox(height: 5),
      Semantics(label: label, child: field),
    ],
  );

  InputDecoration fieldDecoration({Widget? suffix}) => InputDecoration(
    border: fieldBorder,
    enabledBorder: fieldBorder,
    focusedBorder: fieldBorder.copyWith(
      borderSide: const BorderSide(color: catalogBurgundy, width: 1.5),
    ),
    suffixIcon: suffix,
    errorMaxLines: 3,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  );

  Widget bound(String label, TextEditingController controller) => labeledField(
    label,
    TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: controller == min
          ? TextInputAction.next
          : TextInputAction.done,
      decoration: fieldDecoration(
        suffix: const Center(
          widthFactor: 1,
          child: Text('₪', style: TextStyle(color: catalogMuted)),
        ),
      ),
      validator: (value) {
        if (value!.trim().isEmpty) return null;
        final price = parse(value);
        if (price == null) {
          return tr(context, 'أدخل سعراً صالحاً', 'Enter a valid price');
        }
        final lower = parse(min.text);
        if (controller == max && lower != null && price < lower) {
          return tr(context, 'أقل من الحد الأدنى', 'Below minimum');
        }
        return null;
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(context, 'تصفية المنتجات', 'Filter products'),
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<Category>>(
                future: categories,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: () =>
                          setState(() => categories = widget.loadCategories()),
                      child: Text(
                        tr(
                          context,
                          'تعذر تحميل التصنيفات. أعد المحاولة',
                          'Could not load categories. Retry',
                        ),
                      ),
                    );
                  }
                  final items = snapshot.data;
                  if (items == null) return const LinearProgressIndicator();
                  return labeledField(
                    tr(context, 'التصنيف', 'Category'),
                    DropdownButtonFormField<String>(
                      key: categoryField,
                      initialValue:
                          items.any(
                            (item) => item.id == widget.initial.category,
                          )
                          ? widget.initial.category
                          : null,
                      isExpanded: true,
                      dropdownColor: catalogSurface,
                      icon: const Icon(Icons.keyboard_arrow_down),
                      decoration: fieldDecoration(),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(
                            tr(context, 'كل التصنيفات', 'All categories'),
                          ),
                        ),
                        for (final item in items)
                          DropdownMenuItem(
                            value: item.id,
                            child: Text(item.label(context)),
                          ),
                      ],
                      onChanged: (_) {},
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: bound(
                      tr(context, 'الحد الأدنى للسعر', 'Minimum price'),
                      min,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: bound(
                      tr(context, 'الحد الأقصى للسعر', 'Maximum price'),
                      max,
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                side: const BorderSide(color: catalogBurgundy, width: 1.5),
                title: Text(tr(context, 'المتوفر فقط', 'In stock only')),
                value: inStock,
                onChanged: (value) => setState(() => inStock = value!),
              ),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop<Filters>(context, (
                      category: categoryField.currentState == null
                          ? widget.initial.category
                          : categoryField.currentState!.value,
                      min: parse(min.text),
                      max: parse(max.text),
                      inStock: inStock,
                    ));
                  }
                },
                child: Text(tr(context, 'تطبيق الفلاتر', 'Apply filters')),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop<Filters>(context, noFilters),
                child: Text(tr(context, 'مسح الفلاتر', 'Clear filters')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ProductDetails extends StatelessWidget {
  const ProductDetails({
    super.key,
    required this.product,
    required this.language,
    this.onAdd,
  });
  final PreviewProduct product;
  final Widget language;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => ShopPage(
    title: tr(context, 'تفاصيل المنتج', 'Product Details'),
    language: language,
    body: CenteredContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (product.image case final bytes?) ...[
            Image.memory(
              bytes,
              height: 160,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.broken_image_outlined),
            ),
            const SizedBox(height: 14),
          ],
          Text(
            product.name(context),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 31, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          Text(
            product.description.isEmpty
                ? tr(
                    context,
                    'وصف مختصر للمنتج يوضح أهم المميزات.',
                    'A short description of the product and its key features.',
                  )
                : product.description,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, color: catalogMuted),
          ),
          const SizedBox(height: 32),
          Text(
            priceLabel(product.price),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: product.stock == 0
                ? null
                : () {
                    if (onAdd != null) {
                      onAdd!();
                      Navigator.pop(context);
                    } else {
                      Navigator.pushReplacementNamed(
                        context,
                        '/preview/cart',
                        arguments: product,
                      );
                    }
                  },
            child: Text(
              product.stock == 0
                  ? tr(context, 'نفد المخزون', 'Out of stock')
                  : tr(context, 'أضف للسلة', 'Add to Cart'),
            ),
          ),
        ],
      ),
    ),
  );
}
