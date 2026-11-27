import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'checkout_preview.dart';
import 'customer_cart.dart';
import 'product_options.dart';
import 'order_history.dart';
import 'preview_ui.dart';
import 'products_api.dart';
import 'price_input.dart';

class Category {
  const Category(this.id, this.ar, this.en);

  final String id, ar, en;
  String label(BuildContext context) => tr(context, ar, en);
}

String _normalizeSearch(String value) => latinDigits(value.toLowerCase())
    .replaceAll(RegExp(r'[\u0610-\u061a\u0640\u064b-\u065f\u0670]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه');

List<String> catalogSearchTerms(String value) => _normalizeSearch(
  value,
).trim().split(RegExp(r'\s+')).where((term) => term.isNotEmpty).toList();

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
    this.descriptionAr,
    this.descriptionEn,
    this.options = const ProductOptions(),
    this.availableForSale = true,
    this.published = true,
    this.deleted = false,
  });

  final String ar, en, description;
  final String? descriptionAr, descriptionEn;
  final int? id;
  final int price, stock;
  final String category;
  final String? imageName;
  final Uint8List? image;
  final ProductOptions options;
  final bool availableForSale, published, deleted;

  String name(BuildContext context) => tr(context, ar, en);
  bool matchesSearch(List<String> terms) {
    if (terms.isEmpty) return true;
    final searchable = _normalizeSearch(
      [
        ar,
        en,
        description,
        ?descriptionAr,
        ?descriptionEn,
        for (final color in options.colors) ...[
          ?color.ar,
          ?color.en,
          if (color.ar == null && color.en == null) color.name,
        ],
      ].join(' '),
    );
    return terms.every(searchable.contains);
  }

  String descriptionFor(BuildContext context) =>
      localizedProductText(
        context,
        descriptionAr,
        descriptionEn,
        description,
      ) ??
      '';
  Uint8List? get coverImage =>
      image ??
      options.gallery.firstOrNull?.bytes ??
      options.colors.firstOrNull?.photo.bytes;

  PreviewProduct withAvailability(bool available) => PreviewProduct(
    ar,
    en,
    description,
    price,
    stock,
    category,
    id: id,
    imageName: imageName,
    image: image,
    descriptionAr: descriptionAr,
    descriptionEn: descriptionEn,
    options: options,
    availableForSale: available,
    published: published,
    deleted: deleted,
  );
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
    required this.api,
    required this.onAccount,
    this.initialTab = ShopTab.store,
    this.buildPreviewFooter,
    this.back = false,
  });

  final Widget language;
  final Widget Function(VoidCallback) profileAvatar;
  final Future<List<PreviewProduct>> Function() loadProducts;
  final Future<List<Category>> Function() loadCategories;
  final CustomerCart? customerCart;
  final ProductsApi api;
  final Future<ShopTab?> Function() onAccount;
  final ShopTab initialTab;
  final Widget Function(bool details)? buildPreviewFooter;
  final bool back;

  @override
  State<ShopPreview> createState() => _ShopPreviewState();
}

class _ShopPreviewState extends State<ShopPreview> {
  CustomerCart get cart => widget.customerCart!;

  late ShopTab selection = widget.initialTab;
  late Future<List<PreviewProduct>> products = widget.loadProducts();
  late Future<List<Category>> storeCategories = widget.loadCategories();
  final search = TextEditingController();
  Filters filters = noFilters;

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

  Future<bool> changeCartQuantity(CartLine line, int quantity) async {
    if (cart.pendingOrder != null) {
      showCartMessage(
        tr(
          context,
          'أكمِل تأكيد الطلب قبل تعديل السلة.',
          'Finish confirming your order before changing the cart.',
        ),
      );
      return false;
    }
    try {
      await cart.changeQuantity(line, quantity);
      return true;
    } catch (_) {
      if (mounted) {
        showCartMessage(
          tr(context, 'تعذر حفظ السلة', 'Could not save the cart'),
        );
      }
      return false;
    }
  }

  void showCartMessage(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(
            12,
            0,
            12,
            86 + MediaQuery.paddingOf(context).bottom,
          ),
          content: Text(message),
          action: action,
        ),
      );
  }

  Future<bool> addProduct(
    PreviewProduct product, {
    ProductChoice choice = (color: null, size: null),
    bool notify = false,
  }) async {
    final id = product.id;
    if (id == null ||
        !product.options.supports(choice) ||
        cart.productQuantity(id) >= product.stock) {
      return false;
    }
    final line = (id: id, color: choice.color, size: choice.size);
    if (!await changeCartQuantity(line, cart.quantity(line) + 1)) return false;
    if (mounted && notify) {
      FocusScope.of(context).unfocus();
      showCartMessage(
        tr(
          context,
          'أُضيف ${product.name(context)} للسلة',
          '${product.name(context)} added to cart',
        ),
        action: SnackBarAction(
          label: tr(context, 'عرض السلة', 'View cart'),
          onPressed: () => select(ShopTab.cart),
        ),
      );
    }
    return true;
  }

  void openProduct(PreviewProduct product) {
    final customerCart = widget.customerCart;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (pageContext) => ProductDetails(
          product: product,
          language: widget.language,
          remainingStock:
              product.stock - (customerCart?.productQuantity(product.id) ?? 0),
          navigationFooter: customerCart == null
              ? widget.buildPreviewFooter?.call(true)
              : ListenableBuilder(
                  listenable: customerCart,
                  builder: (context, _) => CustomerShopFooter(
                    selected: null,
                    cartCount: customerCart.itemCount,
                    onSelected: (tab) {
                      Navigator.pop(pageContext);
                      select(tab);
                    },
                  ),
                ),
          onAdd: customerCart != null
              ? (choice) async {
                  final added = await addProduct(product, choice: choice);
                  if (mounted && added) select(ShopTab.cart);
                  return added;
                }
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customerCart = widget.customerCart;
    if (customerCart == null) return buildPage(context);
    return ListenableBuilder(
      listenable: customerCart,
      builder: (context, _) => buildPage(context),
    );
  }

  void select(ShopTab tab) {
    if (tab == selection) return;
    ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
    if (tab == ShopTab.account) {
      openAccount();
      return;
    }
    setState(() {
      if (tab != ShopTab.orders) products = widget.loadProducts();
      if (tab == ShopTab.store) storeCategories = widget.loadCategories();
      selection = tab;
    });
  }

  Widget buildPage(BuildContext context) {
    final customerCart = widget.customerCart;
    final storeLabel = tr(context, 'المتجر', 'Store');
    final cartLabel = tr(context, 'السلة', 'Cart');
    final ordersLabel = tr(context, 'طلباتي', 'My orders');
    final inPanel = selection != ShopTab.store;
    final emptyCart =
        selection == ShopTab.cart &&
        cart.quantities.isEmpty &&
        cart.pendingOrder == null;
    return ShopPage(
      title: switch (selection) {
        ShopTab.store => storeLabel,
        ShopTab.cart => cartLabel,
        ShopTab.orders => ordersLabel,
        ShopTab.account => storeLabel,
      },
      language: widget.language,
      profileAvatar:
          inPanel ||
              customerCart == null ||
              MediaQuery.sizeOf(context).width < 720
          ? null
          : widget.profileAvatar(openAccount),
      layout: inPanel ? ShopLayout.customerPanel : ShopLayout.storefront,
      back: widget.back,
      body: selection == ShopTab.orders
          ? OrderHistory(api: widget.api)
          : emptyCart
          ? buildEmptyCart(context)
          : FutureBuilder(
              future: products,
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  final catalog = snapshot.data!;
                  return selection == ShopTab.cart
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
                              onPressed: () => setState(() {
                                products = widget.loadProducts();
                              }),
                              child: Text(
                                tr(context, 'إعادة المحاولة', 'Retry'),
                              ),
                            ),
                          ],
                        )
                      : const CircularProgressIndicator(),
                );
              },
            ),
      footer: customerCart == null
          ? widget.buildPreviewFooter?.call(false)
          : CustomerShopFooter(
              selected: selection,
              onSelected: select,
              cartCount: customerCart.itemCount,
            ),
    );
  }

  Future<void> openAccount() async {
    final tab = await widget.onAccount();
    if (mounted && tab != null) select(tab);
  }

  Widget buildStore(BuildContext context, List<PreviewProduct> products) {
    final query = catalogSearchTerms(search.text);
    final hasAdvancedFilters =
        filters.min != null || filters.max != null || filters.inStock;
    final results =
        products
            .where(
              (product) =>
                  product.matchesSearch(query) &&
                  (filters.category == null ||
                      filters.category == product.category) &&
                  (filters.min == null || product.price >= filters.min!) &&
                  (filters.max == null || product.price <= filters.max!) &&
                  (!filters.inStock || product.stock > 0),
            )
            .toList()
          ..sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: search,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: tr(context, 'ابحث عن منتج', 'Search products'),
                    hintStyle: const TextStyle(color: catalogMuted),
                    prefixIcon: const Icon(Icons.search, color: catalogPrimary),
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr(context, 'مسح البحث', 'Clear search'),
                            onPressed: () => setState(search.clear),
                            icon: const Icon(Icons.close),
                          ),
                    filled: true,
                    fillColor: catalogSurface,
                    isDense: true,
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: catalogBorder),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                tooltip: tr(context, 'تصفية المنتجات', 'Filter products'),
                onPressed: openFilters,
                style: IconButton.styleFrom(
                  fixedSize: const Size(48, 48),
                  backgroundColor: hasAdvancedFilters
                      ? catalogPrimary
                      : catalogTint,
                  foregroundColor: hasAdvancedFilters
                      ? catalogSurface
                      : catalogPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.tune),
              ),
            ],
          ),
        ),
        if (products.isNotEmpty) categoryStrip(products),
        if (hasAdvancedFilters && results.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => filters = noFilters),
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: Text(
                tr(context, 'إزالة الفلاتر النشطة', 'Remove active filters'),
              ),
            ),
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
                  action: products.isNotEmpty
                      ? OutlinedButton(
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              search.clear();
                              filters = noFilters;
                            });
                          },
                          child: Text(
                            tr(context, 'عرض كل المنتجات', 'Show all products'),
                          ),
                        )
                      : null,
                )
              : buildProductGrid(results),
        ),
      ],
    );
  }

  Widget categoryStrip(List<PreviewProduct> products) =>
      FutureBuilder<List<Category>>(
        future: storeCategories,
        builder: (context, snapshot) {
          final stocked = products.map((product) => product.category).toSet();
          final categories = (snapshot.data ?? const <Category>[])
              .where((category) => stocked.contains(category.id))
              .toList();
          if (categories.isEmpty) return const SizedBox.shrink();

          int priority(Category category) => switch (category) {
            Category(id: 'clothing') => 0,
            Category(en: 'Bags') => 1,
            Category(id: 'shoes') => 2,
            _ => 3,
          };
          categories.sort((a, b) {
            final rank = priority(a).compareTo(priority(b));
            return rank == 0
                ? a.label(context).compareTo(b.label(context))
                : rank;
          });
          final choices = [null, ...categories];
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                const gap = 8.0;
                final visible = choices.length.clamp(1, 4);
                final width =
                    ((constraints.maxWidth - gap * (visible - 1)) / visible)
                        .clamp(60.0, 132.0);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (index, category) in choices.indexed) ...[
                        if (index > 0) const SizedBox(width: gap),
                        SizedBox(width: width, child: categoryButton(category)),
                      ],
                    ],
                  ),
                );
              },
            ),
          );
        },
      );

  Widget categoryButton(Category? category) {
    final active = filters.category == category?.id;
    final label = category?.label(context) ?? tr(context, 'الكل', 'All');
    return Semantics(
      selected: active,
      child: OutlinedButton(
        key: ValueKey('store-category-${category?.id ?? 'all'}'),
        onPressed: () {
          FocusScope.of(context).unfocus();
          setState(
            () => filters = (
              category: category?.id,
              min: filters.min,
              max: filters.max,
              inStock: filters.inStock,
            ),
          );
        },
        style: OutlinedButton.styleFrom(
          backgroundColor: active
              ? catalogPrimary
              : catalogTint.withValues(alpha: .56),
          foregroundColor: active ? catalogSurface : catalogText,
          side: BorderSide(color: active ? catalogPrimary : catalogBorder),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(0, 40),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Widget buildProductGrid(List<PreviewProduct> results) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 10.0;
      const gutter = 10.0;
      final width = constraints.maxWidth - gutter * 2;
      final columns = (width / 200).floor().clamp(2, 10);
      final tileWidth = (width - gap * (columns - 1)) / columns;
      final photoHeight = tileWidth * .94;
      final scaler = MediaQuery.textScalerOf(context);
      final textHeight =
          scaler.scale(ShopFontSize.body) +
          scaler.scale(ShopFontSize.sectionTitle);
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 10),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
          mainAxisExtent:
              photoHeight + (textHeight + 24).clamp(65.0, double.infinity),
        ),
        itemCount: results.length,
        itemBuilder: (context, index) {
          final product = results[index];
          return Card(
            margin: EdgeInsets.zero,
            color: catalogSurface,
            elevation: 1,
            shadowColor: catalogBorder.withValues(alpha: .55),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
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
                      borderRadius: BorderRadius.circular(10),
                      child: CatalogPhoto(bytes: product.coverImage, radius: 9),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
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
                                    fontSize: ShopFontSize.body,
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
                                    fontSize: ShopFontSize.sectionTitle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (widget.customerCart case final customerCart?)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 4),
                            child: IconButton(
                              tooltip: tr(
                                context,
                                'أضف ${product.name(context)} للسلة',
                                'Add ${product.name(context)} to cart',
                              ),
                              onPressed:
                                  customerCart.productQuantity(product.id) <
                                      product.stock
                                  ? () => product.options.hasChoices
                                        ? openProduct(product)
                                        : addProduct(product, notify: true)
                                  : null,
                              icon: const ShopCartIcon(size: 25, add: true),
                              style: IconButton.styleFrom(
                                foregroundColor: catalogPrimary,
                                disabledForegroundColor: catalogMuted,
                                backgroundColor: catalogTint.withValues(
                                  alpha: .66,
                                ),
                                disabledBackgroundColor: catalogNeutral,
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(40, 42),
                                padding: const EdgeInsets.all(5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  Widget buildCart(BuildContext context, List<PreviewProduct> catalog) {
    final quantities = cart.quantities;
    final pending = cart.pendingOrder != null;
    final byId = {for (final product in catalog) product.id: product};
    PreviewProduct? available(CartLine line) {
      final product = byId[line.id];
      return product != null &&
              product.options.supports((color: line.color, size: line.size))
          ? product
          : null;
    }

    final draft = CheckoutDraft([
      for (final entry in quantities.entries)
        if (available(entry.key) case final product?)
          (line: entry.key, quantity: entry.value, price: product.price),
    ]);
    final valid =
        quantities.isNotEmpty &&
        quantities.entries.every(
          (entry) =>
              cart.productQuantity(entry.key.id) <=
              (available(entry.key)?.stock ?? 0),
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
                    final line = entry.key;
                    final product = available(line);
                    final listed = byId[line.id];
                    final stock = product?.stock ?? 0;
                    final totalQuantity = cart.productQuantity(line.id);
                    final overStock = totalQuantity > stock;
                    final selectedColor = listed?.options.colorNamed(
                      line.color,
                    );
                    final photo =
                        selectedColor?.photo.bytes ?? listed?.coverImage;
                    return Card.outlined(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(
                            leading: photo == null
                                ? null
                                : SizedBox.square(
                                    dimension: 46,
                                    child: CatalogPhoto(
                                      bytes: photo,
                                      radius: 7,
                                    ),
                                  ),
                            title: Text(
                              listed?.name(context) ??
                                  tr(
                                    context,
                                    'المنتج رقم ${line.id}',
                                    'Product #${line.id}',
                                  ),
                            ),
                            subtitle: Text(
                              [
                                ?selectedColor?.label(context),
                                ?line.size,
                                if (listed != null && product == null)
                                  tr(
                                    context,
                                    'الخيار غير متاح. أزله من السلة.',
                                    'This option is unavailable. Remove it from the cart.',
                                  )
                                else if (product == null)
                                  tr(
                                    context,
                                    'المنتج غير متاح. أزله من السلة.',
                                    'Product unavailable. Remove it from your cart.',
                                  )
                                else if (overStock)
                                  tr(
                                    context,
                                    'المتوفر الآن: $stock. خفّض الكمية.',
                                    '$stock available now. Reduce the quantity.',
                                  )
                                else
                                  tr(
                                    context,
                                    'الكمية: ${entry.value} · ${priceLabel(product.price)} للقطعة',
                                    'Quantity: ${entry.value} · ${priceLabel(product.price)} each',
                                  ),
                              ].join(' · '),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              16,
                              0,
                              8,
                              6,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (product != null)
                                  Text(
                                    priceLabel(product.price * entry.value),
                                    textDirection: TextDirection.ltr,
                                    style: catalogPriceStyle,
                                  ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (product != null) ...[
                                      IconButton(
                                        tooltip: tr(
                                          context,
                                          'تقليل الكمية',
                                          'Decrease quantity',
                                        ),
                                        onPressed:
                                            pending ||
                                                (entry.value <= 1 && !overStock)
                                            ? null
                                            : () {
                                                final quantity = cart.quantity(
                                                  line,
                                                );
                                                final available =
                                                    stock -
                                                    cart.productQuantity(
                                                      line.id,
                                                    ) +
                                                    quantity;
                                                changeCartQuantity(
                                                  line,
                                                  overStock
                                                      ? available.clamp(
                                                          0,
                                                          quantity,
                                                        )
                                                      : quantity - 1,
                                                );
                                              },
                                        icon: const Icon(
                                          Icons.remove_circle_outline,
                                        ),
                                      ),
                                      Text(
                                        '${entry.value}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: tr(
                                          context,
                                          'زيادة الكمية',
                                          'Increase quantity',
                                        ),
                                        onPressed:
                                            pending || totalQuantity >= stock
                                            ? null
                                            : () {
                                                if (cart.productQuantity(
                                                      line.id,
                                                    ) <
                                                    stock) {
                                                  changeCartQuantity(
                                                    line,
                                                    cart.quantity(line) + 1,
                                                  );
                                                }
                                              },
                                        icon: const Icon(
                                          Icons.add_circle_outline,
                                        ),
                                      ),
                                    ],
                                    IconButton(
                                      tooltip: tr(
                                        context,
                                        'إزالة المنتج',
                                        'Remove product',
                                      ),
                                      onPressed: pending
                                          ? null
                                          : () => changeCartQuantity(line, 0),
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        if (valid && !pending)
          ListTile(
            title: Text(tr(context, 'إجمالي السلة', 'Cart total')),
            trailing: Text(
              priceLabel(draft.total),
              textDirection: TextDirection.ltr,
              style: catalogPriceStyle,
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

  Widget buildEmptyCart(BuildContext context) => CenteredContent(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 172,
            height: 150,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                const CircleAvatar(
                  radius: 70,
                  backgroundColor: catalogTint,
                  foregroundColor: catalogPrimary,
                  child: ShopCartIcon(size: 86),
                ),
                Positioned(
                  bottom: 0,
                  child: Container(
                    width: 132,
                    height: 18,
                    decoration: const ShapeDecoration(
                      color: catalogNeutral,
                      shape: OvalBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            tr(context, 'سلتك فارغة', 'Your cart is empty'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: ShopFontSize.sectionTitle,
              color: catalogText,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () => select(ShopTab.store),
            style: OutlinedButton.styleFrom(
              foregroundColor: catalogPrimary,
              side: const BorderSide(color: catalogPrimary),
              minimumSize: const Size(172, 46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: ShopFontSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(tr(context, 'تصفّح المتجر', 'Browse store')),
          ),
        ],
      ),
    ),
  );

  Widget empty(IconData icon, String label, {Widget? action}) =>
      CenteredContent(
        child: Column(
          children: [
            ShopIllustration(icon),
            const SizedBox(height: 16),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: ShopFontSize.sectionTitle,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 12), action],
          ],
        ),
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
      borderSide: const BorderSide(color: catalogPrimary, width: 1.5),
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
                  fontSize: ShopFontSize.sectionTitle,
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
                side: const BorderSide(color: catalogPrimary, width: 1.5),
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

class ProductDetails extends StatefulWidget {
  const ProductDetails({
    super.key,
    required this.product,
    required this.language,
    required this.remainingStock,
    this.onAdd,
    this.navigationFooter,
  });
  final PreviewProduct product;
  final Widget language;
  final int remainingStock;
  final Future<bool> Function(ProductChoice)? onAdd;
  final Widget? navigationFooter;

  @override
  State<ProductDetails> createState() => _ProductDetailsState();
}

class _ProductDetailsState extends State<ProductDetails> {
  String? color, size;
  Uint8List? selectedImage;
  bool adding = false;

  Widget choices(
    String label,
    Iterable<({String value, String label})> options,
    String? selected,
    ValueChanged<String> select,
  ) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final option in options)
              ChoiceChip(
                label: Text(option.label),
                selected: selected == option.value,
                onSelected: (_) => select(option.value),
              ),
          ],
        ),
      ],
    ),
  );

  Widget gallery(BuildContext context, PreviewProduct product) {
    final images = [
      ?product.image,
      for (final photo in product.options.gallery) photo.bytes,
      for (final color in product.options.colors) color.photo.bytes,
    ];
    final shown = selectedImage ?? product.coverImage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .58,
          ),
          child: AspectRatio(
            aspectRatio: .98,
            child: CatalogPhoto(bytes: shown, radius: 22),
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (index, image) in images.indexed)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: OutlinedButton(
                      onPressed: () => setState(() => selectedImage = image),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.all(3),
                        minimumSize: const Size(58, 58),
                        shape: catalogShape(10),
                        side: BorderSide(
                          color: identical(image, shown)
                              ? catalogPrimary
                              : catalogBorder,
                          width: 2,
                        ),
                      ),
                      child: Tooltip(
                        message: tr(
                          context,
                          'الصورة ${index + 1}',
                          'Photo ${index + 1}',
                        ),
                        child: SizedBox.square(
                          dimension: 48,
                          child: CatalogPhoto(bytes: image, radius: 6),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final addToCart = widget.onAdd;
    final choice = (color: color, size: size);
    final chosen = product.options.supports(choice);
    final canAdd =
        widget.remainingStock > 0 &&
        product.availableForSale &&
        product.published &&
        !product.deleted;
    final description = product.descriptionFor(context).trim();

    return ShopPage(
      title: tr(context, 'تفاصيل المنتج', 'Product Details'),
      language: widget.language,
      layout: ShopLayout.productDetails,
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: ResponsivePair(
          spacing: 20,
          first: gallery(context, product),
          second: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Text(
                        product.name(context),
                        style: const TextStyle(
                          color: catalogText,
                          fontSize: ShopFontSize.pageTitle,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 4,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          priceLabel(product.price),
                          textDirection: TextDirection.ltr,
                          style: catalogPriceStyle.copyWith(
                            fontSize: ShopFontSize.pageTitle,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    description,
                    style: const TextStyle(
                      color: catalogMuted,
                      fontSize: ShopFontSize.body,
                      height: 1.55,
                    ),
                  ),
                ],
                if (product.options.colors.isNotEmpty)
                  choices(
                    tr(context, 'اللون', 'Color'),
                    product.options.colors.map(
                      (item) => (value: item.name, label: item.label(context)),
                    ),
                    color,
                    (value) {
                      setState(() {
                        color = value;
                        selectedImage = product.options
                            .colorNamed(value)!
                            .photo
                            .bytes;
                      });
                    },
                  ),
                if (product.options.sizes.isNotEmpty)
                  choices(
                    tr(context, 'المقاس', 'Size'),
                    product.options.sizes.map(
                      (size) => (value: size, label: size),
                    ),
                    size,
                    (value) => setState(() => size = value),
                  ),
              ],
            ),
          ),
        ),
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (addToCart != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
              child: FilledButton.icon(
                icon: const ShopCartIcon(size: 26, add: true),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 54),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: ShopFontSize.body,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: !canAdd || !chosen || adding
                    ? null
                    : () async {
                        setState(() => adding = true);
                        final added = await addToCart(choice);
                        if (!context.mounted) return;
                        if (added) {
                          Navigator.pop(context);
                        } else {
                          setState(() => adding = false);
                        }
                      },
                label: Text(
                  product.stock <= 0
                      ? tr(context, 'نفد المخزون', 'Out of stock')
                      : widget.remainingStock <= 0
                      ? tr(
                          context,
                          'أضفت كل الكمية المتوفرة',
                          'All available stock is in your cart',
                        )
                      : canAdd && !chosen
                      ? tr(
                          context,
                          'اختر خيارات المنتج',
                          'Choose product options',
                        )
                      : canAdd
                      ? tr(context, 'أضف للسلة', 'Add to Cart')
                      : tr(context, 'غير متوفر للبيع', 'Unavailable for sale'),
                ),
              ),
            ),
          if (widget.navigationFooter != null) widget.navigationFooter!,
        ],
      ),
    );
  }
}
