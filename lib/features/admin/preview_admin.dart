import 'dart:math';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../shared/theme/shop_theme.dart';
import '../../shared/utils/price_input.dart';
import '../../shared/widgets/preview_ui.dart';
import '../catalog/product_options.dart';
import '../catalog/products_api.dart';
import '../catalog/shop_preview.dart';

const _ink = Color(0xff161212);
const _border = Color(0xffb9aba0);
const _stockBackground = Color(0xfff4ebe1);

ButtonStyle _adminButtonStyle({Size minimumSize = const Size(0, 48)}) =>
    FilledButton.styleFrom(
      backgroundColor: catalogPrimary,
      foregroundColor: Colors.white,
      minimumSize: minimumSize,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontSize: ShopFontSize.body,
        fontWeight: FontWeight.w700,
      ),
    );

class AdminProductPage extends StatelessWidget {
  const AdminProductPage({
    super.key,
    required this.title,
    required this.language,
    required this.body,
    this.leading,
    this.footer,
  });

  final String title;
  final Widget language, body;
  final Widget? leading, footer;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Row(
              children: [
                leading ?? const BackButton(color: _ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: FittedBox(
                      alignment: AlignmentDirectional.centerStart,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: ShopFontSize.pageTitle,
                          height: 1.12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                language,
              ],
            ),
          ),
          Expanded(child: body),
          ?footer,
        ],
      ),
    ),
  );
}

class PreviewAdmin extends StatefulWidget {
  const PreviewAdmin({
    super.key,
    required this.language,
    required this.profileAvatar,
    required this.products,
    required this.api,
    required this.footer,
    required this.buildEditorFooter,
  });
  final Widget language;
  final Widget profileAvatar;
  final List<PreviewProduct> products;
  final ProductsApi api;
  final Widget footer;
  final Widget Function(bool enabled) buildEditorFooter;

  @override
  State<PreviewAdmin> createState() => _PreviewAdminState();
}

class _PreviewAdminState extends State<PreviewAdmin> {
  final deleting = <int>{};
  final updating = <int>{};
  final search = TextEditingController();
  List<PreviewProduct> get products => widget.products;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> edit([PreviewProduct? current]) async {
    final product = await Navigator.push<PreviewProduct>(
      context,
      MaterialPageRoute(
        builder: (_) => _ProductEditor(
          language: widget.language,
          api: widget.api,
          product: current,
          buildFooter: widget.buildEditorFooter,
        ),
      ),
    );
    if (!mounted || product == null) return;
    setState(() {
      if (current == null) {
        products.add(product);
      } else {
        final index = products.indexWhere((item) => item.id == current.id);
        if (index != -1) products[index] = product;
      }
    });
  }

  Future<void> delete(PreviewProduct product) async {
    final id = product.id!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'حذف المنتج؟', 'Delete product?')),
        content: Text(product.name(context)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, 'حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => deleting.add(id));
    try {
      await widget.api.delete(id);
      if (mounted) {
        setState(() => products.removeWhere((item) => item.id == id));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(context, 'تعذّر حذف المنتج', 'Could not delete product'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => deleting.remove(id));
    }
  }

  Future<void> changeAvailability(
    PreviewProduct product,
    bool available,
  ) async {
    final id = product.id!;
    setState(() => updating.add(id));
    try {
      await widget.api.setAvailability(id, available);
      if (!mounted) return;
      final index = products.indexWhere((item) => item.id == id);
      if (index != -1) {
        setState(
          () => products[index] = products[index].withAvailability(available),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'تعذّر تحديث حالة البيع',
                'Could not update sale availability',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => updating.remove(id));
    }
  }

  Widget productMenu(PreviewProduct product) => PopupMenuButton<bool>(
    tooltip: tr(context, 'خيارات المنتج', 'Product options'),
    icon: const Icon(Icons.more_vert, color: catalogPrimary),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      backgroundColor: _stockBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    enabled: !deleting.contains(product.id) && !updating.contains(product.id),
    onSelected: (remove) => remove ? delete(product) : edit(product),
    itemBuilder: (context) => [
      PopupMenuItem(value: false, child: Text(tr(context, 'تعديل', 'Edit'))),
      PopupMenuItem(value: true, child: Text(tr(context, 'حذف', 'Delete'))),
    ],
  );

  Widget productCard(PreviewProduct product) {
    final available = product.published && product.availableForSale;
    final status = !product.published
        ? tr(context, 'غير منشور', 'Unpublished')
        : available
        ? tr(context, 'متوفر للبيع', 'Available for sale')
        : tr(context, 'غير متوفر للبيع', 'Unavailable for sale');
    return Card.outlined(
      key: ValueKey(product.id),
      margin: EdgeInsets.zero,
      color: catalogSurface,
      shape: catalogShape(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: (constraints.maxWidth * .31).clamp(0.0, 200.0),
                child: AspectRatio(
                  aspectRatio: .8,
                  child: CatalogPhoto(bytes: product.coverImage, radius: 12),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.name(context),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: ShopFontSize.body,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                priceLabel(product.price),
                                textDirection: TextDirection.ltr,
                                style: catalogPriceStyle,
                              ),
                            ],
                          ),
                        ),
                        productMenu(product),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.inventory_2_outlined,
                          size: 19,
                          color: catalogMuted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            tr(
                              context,
                              'المخزون ${product.stock}',
                              'Stock ${product.stock}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16, color: catalogBorder),
                    Row(
                      children: [
                        Expanded(child: Text(status)),
                        Semantics(
                          label: status,
                          child: Switch(
                            value: available,
                            activeTrackColor: catalogPrimary,
                            activeThumbColor: catalogSurface,
                            onChanged:
                                product.id == null ||
                                    !product.published ||
                                    updating.contains(product.id) ||
                                    deleting.contains(product.id)
                                ? null
                                : (value) => changeAvailability(product, value),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget toolbar() {
    final searchField = TextField(
      controller: search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: tr(context, 'ابحث عن منتج…', 'Search products'),
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: search.text.isEmpty
            ? null
            : IconButton(
                tooltip: tr(context, 'مسح البحث', 'Clear search'),
                onPressed: () => setState(search.clear),
                icon: const Icon(Icons.close),
              ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _border),
        ),
      ),
    );
    final add = FilledButton.icon(
      onPressed: () => edit(),
      icon: const Icon(Icons.add, size: 23),
      label: Text(tr(context, 'إضافة منتج', 'Add Product')),
      style: _adminButtonStyle(),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(16) > 22) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [searchField, const SizedBox(height: 8), add],
          );
        }
        return Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: 10),
            add,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = catalogSearchTerms(search.text);
    final active = products
        .where((product) => !product.deleted && product.matchesSearch(query))
        .toList();
    return AdminProductPage(
      title: tr(context, 'إدارة المنتجات', 'Product Management'),
      language: widget.language,
      leading: widget.profileAvatar,
      footer: widget.footer,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        child: Column(
          children: [
            toolbar(),
            const SizedBox(height: 18),
            Expanded(
              child: active.isEmpty
                  ? CenteredContent(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            query.isEmpty
                                ? tr(
                                    context,
                                    'لا توجد منتجات بعد',
                                    'No products yet',
                                  )
                                : tr(
                                    context,
                                    'لا توجد نتائج مطابقة',
                                    'No matching products',
                                  ),
                          ),
                          if (query.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                FocusScope.of(context).unfocus();
                                setState(search.clear);
                              },
                              child: Text(
                                tr(
                                  context,
                                  'عرض كل المنتجات',
                                  'Show all products',
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = (constraints.maxWidth / 480)
                            .floor()
                            .clamp(1, 4);
                        return ListView.separated(
                          padding: const EdgeInsets.only(bottom: 10),
                          itemCount: (active.length / columns).ceil(),
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 14),
                          itemBuilder: (_, row) => Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (
                                var column = 0;
                                column < columns;
                                column++
                              ) ...[
                                if (column > 0) const SizedBox(width: 14),
                                Expanded(
                                  child: row * columns + column < active.length
                                      ? productCard(
                                          active[row * columns + column],
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

enum AdminTab { products, orders, preview, account }

class AdminProductFooter extends StatelessWidget {
  const AdminProductFooter({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final AdminTab? selected;
  final ValueChanged<AdminTab>? onSelected;

  VoidCallback? action(AdminTab tab) {
    final select = onSelected;
    return select == null || selected == tab ? null : () => select(tab);
  }

  @override
  Widget build(BuildContext context) => ShopFooter(
    children: [
      ShopFooterDestination(
        label: tr(context, 'المنتجات', 'Products'),
        icon: const Icon(Icons.inventory_2_outlined),
        onPressed: action(AdminTab.products),
        selected: selected == AdminTab.products,
      ),
      ShopFooterDestination(
        label: tr(context, 'الطلبات', 'Orders'),
        tooltip: tr(context, 'إدارة الطلبات', 'Order Management'),
        icon: const Icon(Icons.receipt_long_outlined),
        onPressed: action(AdminTab.orders),
        selected: selected == AdminTab.orders,
      ),
      ShopFooterDestination(
        label: tr(context, 'المعاينة', 'Preview'),
        tooltip: tr(context, 'معاينة المتجر', 'Store preview'),
        icon: const Icon(Icons.storefront_outlined),
        onPressed: action(AdminTab.preview),
        selected: selected == AdminTab.preview,
      ),
      ShopFooterDestination(
        label: tr(context, 'حسابي', 'Account'),
        icon: const Icon(Icons.person_outline),
        onPressed: action(AdminTab.account),
        selected: selected == AdminTab.account,
      ),
    ],
  );
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({
    required this.language,
    required this.api,
    required this.buildFooter,
    this.product,
  });
  final Widget language;
  final ProductsApi api;
  final Widget Function(bool enabled) buildFooter;
  final PreviewProduct? product;

  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

final _arabicText = RegExp(r'[\u0600-\u06ff]');

class _ColorDraft {
  _ColorDraft() : id = _newColorId(), isNew = true, ar = '', en = '';

  _ColorDraft.existing(ProductColor color)
    : id = color.name,
      isNew = false,
      ar =
          color.ar ??
          (color.en == null && _arabicText.hasMatch(color.name)
              ? color.name
              : ''),
      en =
          color.en ??
          (color.ar == null && !_arabicText.hasMatch(color.name)
              ? color.name
              : ''),
      photo = color.photo;

  final String id;
  final bool isNew;
  String ar, en;
  ProductPhoto? photo;

  static String _newColorId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

class _ProductEditorState extends State<_ProductEditor> {
  final form = GlobalKey<FormState>();
  late final ar = TextEditingController(text: widget.product?.ar);
  late final en = TextEditingController(text: widget.product?.en);
  late final descriptionAr = TextEditingController(
    text: initialDescription(arabic: true),
  );
  late final descriptionEn = TextEditingController(
    text: initialDescription(arabic: false),
  );
  late final price = TextEditingController(
    text: widget.product == null
        ? null
        : priceLabel(widget.product!.price).substring(1),
  );
  late final stock = TextEditingController(
    text: widget.product?.stock.toString(),
  );
  late String? category = widget.product?.category;
  late bool availableForSale = widget.product?.availableForSale ?? true;
  late Future<List<Category>> categories = widget.api.categories();
  final addedCategories = <Category>[];
  final sizeName = TextEditingController();
  late final gallery = [...?widget.product?.options.gallery];
  late final colorRows = [
    for (final color
        in widget.product?.options.colors ?? const <ProductColor>[])
      _ColorDraft.existing(color),
  ];
  late final sizes = [...?widget.product?.options.sizes];
  bool optionsChanged = false;
  String? replacementName;
  Uint8List? replacement;
  Uint8List? get image => replacement ?? widget.product?.image;
  bool pickingImage = false;
  bool saving = false;

  String? initialDescription({required bool arabic}) {
    final product = widget.product;
    if (product == null) return null;
    if (product.descriptionAr != null || product.descriptionEn != null) {
      return arabic ? product.descriptionAr : product.descriptionEn;
    }
    return _arabicText.hasMatch(product.description) == arabic
        ? product.description
        : null;
  }

  Future<void> save() async {
    if (saving || pickingImage) return;
    if (!form.currentState!.validate() || category == null) {
      if (!showDetails &&
          ((arabic ? en : ar).text.trim().isEmpty ||
              (editing && categoryField.currentState?.hasError == true))) {
        setState(() => showDetails = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (detailsKey.currentContext case final details?) {
            Scrollable.ensureVisible(details);
          }
        });
      }
      return;
    }
    final colors = <ProductColor>[];
    final arabicNames = <String>{};
    final englishNames = <String>{};
    for (final row in colorRows) {
      final ar = row.ar.trim();
      final en = row.en.trim();
      final photo = row.photo;
      if (photo == null ||
          (row.isNew && (ar.isEmpty || en.isEmpty)) ||
          (ar.isEmpty && en.isEmpty) ||
          (ar.isNotEmpty && !arabicNames.add(ar.toLowerCase())) ||
          (en.isNotEmpty && !englishNames.add(en.toLowerCase()))) {
        showError(
          tr(
            context,
            'أدخل اسمًا فريدًا بالعربي والإنجليزي وصورة لكل لون جديد.',
            'Enter a unique Arabic and English name and a photo for each new color.',
          ),
        );
        return;
      }
      colors.add(
        ProductColor(
          row.id,
          photo,
          ar: ar.isEmpty ? null : ar,
          en: en.isEmpty ? null : en,
        ),
      );
    }
    if (sizeName.text.trim().isNotEmpty && !addSizes()) return;
    final optionPhotos = [...gallery, for (final color in colors) color.photo];
    if (optionPhotos.fold(0, (sum, photo) => sum + photo.bytes.length) >
        20 * 1024 * 1024) {
      showError(
        tr(
          context,
          'مجموع صور المنتج يجب ألا يتجاوز 20 ميغابايت.',
          'The product photos must total at most 20 MB.',
        ),
      );
      return;
    }
    setState(() => saving = true);
    final arabicDescription = descriptionAr.text.trim();
    final englishDescription = descriptionEn.text.trim();
    try {
      final product = await widget.api.save(
        PreviewProduct(
          ar.text.trim(),
          en.text.trim(),
          arabicDescription.isEmpty ? englishDescription : arabicDescription,
          parsePrice(price.text)!,
          stockValue(stock.text)!,
          category!,
          id: widget.product?.id,
          descriptionAr: arabicDescription,
          descriptionEn: englishDescription,
          availableForSale: availableForSale,
          imageName: replacementName,
          image: replacement,
        ),
        expectedStock: widget.product?.stock,
        options: optionsChanged
            ? ProductOptions(gallery: gallery, colors: colors, sizes: sizes)
            : null,
      );
      if (mounted) Navigator.pop(context, product);
    } catch (error) {
      if (!mounted) return;
      setState(() => saving = false);
      final message = replacement == null
          ? tr(context, 'تعذر حفظ المنتج', 'Could not save product')
          : tr(context, 'تعذر رفع الصورة', 'Could not upload photo');
      final detail = error is ProductsApiException ? error.detail : null;
      showError(detail == null ? message : '$message. $detail');
    }
  }

  void showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> addCategory() async {
    final added = await showDialog<Category>(
      context: context,
      builder: (_) => _AddCategoryDialog(api: widget.api),
    );
    if (!mounted || added == null) return;
    setState(() {
      addedCategories.add(added);
      category = added.id;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) categoryField.currentState?.didChange(added.id);
    });
  }

  @override
  void dispose() {
    for (final controller in [
      ar,
      en,
      descriptionAr,
      descriptionEn,
      price,
      stock,
      sizeName,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> chooseImage() async {
    setState(() => pickingImage = true);
    try {
      final file = await openFile();
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) throw const FormatException('Empty image');
      if (!mounted) return;
      setState(() {
        replacementName = file.name;
        replacement = bytes;
      });
    } catch (_) {
      if (mounted) {
        showError(
          tr(
            context,
            'تعذّر فتح الصورة. اختر ملف صورة غير فارغ.',
            'Could not open the photo. Choose a non-empty image file.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => pickingImage = false);
    }
  }

  void editOptions(VoidCallback update) => setState(() {
    optionsChanged = true;
    update();
  });

  Future<List<ProductPhoto>> pickOptionPhotos({int limit = 1}) async {
    if (pickingImage) return [];
    setState(() => pickingImage = true);
    const group = XTypeGroup(
      label: 'Images',
      extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'],
      mimeTypes: [
        'image/jpeg',
        'image/png',
        'image/webp',
        'image/gif',
        'image/bmp',
      ],
    );
    try {
      final List<XFile> files;
      if (limit == 1) {
        final file = await openFile(acceptedTypeGroups: [group]);
        files = [?file];
      } else {
        files = await openFiles(acceptedTypeGroups: [group]);
      }
      if (!mounted || files.isEmpty) return [];
      if (files.length > limit) {
        showError(
          tr(
            context,
            'يمكنك اختيار $limit صور.',
            'Choose up to $limit photos.',
          ),
        );
        return [];
      }
      final photos = <ProductPhoto>[];
      for (final file in files) {
        final length = await file.length();
        if (length == 0 || length > 5 * 1024 * 1024 || file.name.length > 255) {
          throw const FormatException('Invalid photo');
        }
        photos.add(ProductPhoto(file.name, await file.readAsBytes()));
      }
      return photos;
    } catch (_) {
      if (mounted) {
        showError(
          tr(
            context,
            'اختر صورًا غير فارغة، حتى 5 ميغابايت للصورة.',
            'Choose non-empty images up to 5 MB each.',
          ),
        );
      }
      return [];
    } finally {
      if (mounted) setState(() => pickingImage = false);
    }
  }

  Future<void> addGallery() async {
    final photos = await pickOptionPhotos(limit: 8 - gallery.length);
    if (mounted && photos.isNotEmpty) editOptions(() => gallery.addAll(photos));
  }

  Future<void> setColorPhoto(_ColorDraft row) async {
    final photos = await pickOptionPhotos();
    if (!mounted || photos.isEmpty) return;
    editOptions(() => row.photo = photos.single);
  }

  bool addSizes() {
    final known = sizes.map((name) => name.toLowerCase()).toSet();
    final added = sizeName.text
        .split(RegExp(r'[,،;؛\n]+'))
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty && known.add(name.toLowerCase()))
        .toList();
    if (added.isEmpty ||
        added.any((name) => name.length > 64) ||
        sizes.length + added.length > 24) {
      showError(
        tr(
          context,
          'أدخل مقاسات جديدة مفصولة بفواصل. الحد 24 مقاسًا.',
          'Enter new sizes separated by commas. Up to 24 sizes are supported.',
        ),
      );
      return false;
    }
    editOptions(() {
      sizes.addAll(added);
      sizeName.clear();
    });
    return true;
  }

  int? stockValue(String value) {
    final normalized = latinDigits(value.trim());
    if (!RegExp(r'^\d{1,9}$').hasMatch(normalized)) return null;
    return int.parse(normalized);
  }

  bool get editing => widget.product != null;
  bool get arabic => Localizations.localeOf(context).languageCode == 'ar';

  static const _addCategory = '+';
  static const _retryCategories = '!';
  final categoryField = GlobalKey<FormFieldState<String>>();
  final detailsKey = GlobalKey();
  bool showDetails = false;

  TextStyle get labelStyle => const TextStyle(
    color: _ink,
    fontSize: ShopFontSize.body,
    fontWeight: FontWeight.w700,
  );

  InputDecoration decoration({String? hint, String? currency}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _border),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xff766b64)),
      suffixIcon: currency == null
          ? null
          : Center(widthFactor: 1, child: Text(currency, style: labelStyle)),
      suffixIconConstraints: const BoxConstraints(minHeight: 44, minWidth: 42),
      filled: true,
      fillColor: catalogSurface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      enabledBorder: border,
      border: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: catalogPrimary, width: 1.5),
      ),
    );
  }

  Widget labeled(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: labelStyle),
      const SizedBox(height: 5),
      child,
    ],
  );

  Widget field(
    TextEditingController controller,
    String label,
    String hint, {
    int lines = 1,
    TextDirection? direction,
    TextInputType? keyboard,
    String? currency,
    FormFieldValidator<String>? validator,
  }) => labeled(
    label,
    TextFormField(
      controller: controller,
      maxLines: lines,
      textDirection: direction,
      textAlign: currency != null && editing
          ? TextAlign.end
          : arabic
          ? TextAlign.right
          : TextAlign.left,
      keyboardType: keyboard,
      style: const TextStyle(color: _ink, fontSize: ShopFontSize.body),
      decoration: decoration(hint: hint, currency: currency),
      validator:
          validator ??
          (value) => value!.trim().isEmpty
              ? tr(context, 'هذا الحقل مطلوب', 'Required')
              : null,
    ),
  );

  Widget categoryControl() => labeled(
    tr(context, 'التصنيف', 'Category'),
    FutureBuilder<List<Category>>(
      future: categories,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }
        final items = {
          for (final item in [...?snapshot.data, ...addedCategories])
            item.id: item,
        };
        final hint = tr(context, 'اختر التصنيف', 'Choose category');
        final retry = tr(context, 'إعادة تحميل التصنيفات', 'Reload categories');
        final selected = items.containsKey(category) ? category : null;
        return DropdownButtonFormField<String>(
          key: categoryField,
          initialValue: selected,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down, color: _ink),
          decoration: decoration(),
          hint: Text(hint, style: const TextStyle(color: Color(0xff766b64))),
          items: [
            for (final item in items.values)
              DropdownMenuItem(
                value: item.id,
                child: Text(item.label(context)),
              ),
            if (snapshot.hasError)
              DropdownMenuItem(value: _retryCategories, child: Text(retry)),
            DropdownMenuItem(
              value: _addCategory,
              child: Row(
                children: [
                  const Icon(Icons.add, size: 19, color: catalogPrimary),
                  const SizedBox(width: 8),
                  Text(tr(context, 'إضافة تصنيف', 'Add category')),
                ],
              ),
            ),
          ],
          onChanged: (value) {
            if (value == _addCategory) {
              categoryField.currentState?.didChange(selected);
              addCategory();
            } else if (value == _retryCategories) {
              categoryField.currentState?.didChange(selected);
              setState(() => categories = widget.api.categories());
            } else {
              category = value;
            }
          },
          validator: (value) => value == null ? hint : null,
        );
      },
    ),
  );

  Widget availability() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Text(
                tr(context, 'متوفر للبيع', 'Available for sale'),
                style: labelStyle,
              ),
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Switch(
                value: availableForSale,
                thumbColor: const WidgetStatePropertyAll(Colors.white),
                trackColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? catalogPrimary
                      : const Color(0xffd4ccc5),
                ),
                trackOutlineColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                onChanged: saving
                    ? null
                    : (value) => setState(() => availableForSale = value),
              ),
            ),
          ],
        ),
      ),
      if (editing)
        Text(
          tr(
            context,
            'إيقاف البيع لا يغيّر المخزون',
            'Turning off sales does not change stock',
          ),
          style: const TextStyle(
            color: Color(0xff766b64),
            fontSize: ShopFontSize.body,
          ),
        ),
    ],
  );

  Widget photoPreview() => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 360),
    child: AspectRatio(
      aspectRatio: 1.6,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CatalogPhoto(bytes: image, radius: 12),
          PositionedDirectional(
            end: 9,
            bottom: 9,
            child: IconButton(
              onPressed: pickingImage ? null : chooseImage,
              tooltip: tr(context, 'تغيير الصورة', 'Change photo'),
              style: IconButton.styleFrom(
                backgroundColor: catalogSurface,
                foregroundColor: _ink,
                shape: const CircleBorder(),
              ),
              icon: const Icon(Icons.edit_outlined, size: 22),
            ),
          ),
        ],
      ),
    ),
  );

  Widget photoTile(ProductPhoto photo, VoidCallback? remove) => SizedBox(
    width: 116,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            SizedBox(
              width: 116,
              height: 96,
              child: CatalogPhoto(bytes: photo.bytes, radius: 9),
            ),
            PositionedDirectional(
              end: 0,
              top: 0,
              child: IconButton(
                tooltip: tr(
                  context,
                  'إزالة ${photo.name}',
                  'Remove ${photo.name}',
                ),
                style: IconButton.styleFrom(backgroundColor: catalogSurface),
                icon: const Icon(Icons.close, size: 18),
                onPressed: remove,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget colorField(
    String value,
    String hint,
    TextDirection direction,
    ValueChanged<String> onChanged,
  ) => TextFormField(
    initialValue: value,
    enabled: !pickingImage,
    maxLength: 64,
    textDirection: direction,
    decoration: InputDecoration(hintText: hint, counterText: ''),
    onChanged: (value) {
      onChanged(value);
      optionsChanged = true;
    },
  );

  Widget colorEditor(_ColorDraft row) => Card.outlined(
    key: ObjectKey(row),
    margin: const EdgeInsets.only(bottom: 8),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ResponsivePair(
                  spacing: 8,
                  first: colorField(
                    row.ar,
                    tr(context, 'اسم اللون بالعربي', 'Arabic color name'),
                    TextDirection.rtl,
                    (value) => row.ar = value,
                  ),
                  second: colorField(
                    row.en,
                    tr(context, 'اسم اللون بالإنجليزي', 'English color name'),
                    TextDirection.ltr,
                    (value) => row.en = value,
                  ),
                ),
              ),
              IconButton(
                onPressed: pickingImage
                    ? null
                    : () => editOptions(() => colorRows.remove(row)),
                tooltip: tr(context, 'إزالة اللون', 'Remove color'),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (row.photo case final photo?) ...[
                SizedBox.square(
                  dimension: 46,
                  child: CatalogPhoto(bytes: photo.bytes, radius: 7),
                ),
                const SizedBox(width: 8),
              ],
              OutlinedButton.icon(
                onPressed: pickingImage ? null : () => setColorPhoto(row),
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(
                  row.photo == null
                      ? tr(context, 'اختيار صورة اللون', 'Choose color photo')
                      : tr(context, 'تغيير صورة اللون', 'Change color photo'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget productOptions() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      labeled(
        tr(context, 'صور المنتج', 'Product photos'),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: pickingImage || gallery.length >= 8
                  ? null
                  : addGallery,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(tr(context, 'إضافة عدة صور', 'Add multiple photos')),
            ),
            for (final (index, photo) in gallery.indexed)
              photoTile(
                photo,
                pickingImage
                    ? null
                    : () => editOptions(() => gallery.removeAt(index)),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      labeled(
        tr(context, 'الألوان وصورها', 'Colors and photos'),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in colorRows) colorEditor(row),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: pickingImage || colorRows.length >= 12
                    ? null
                    : () => editOptions(() => colorRows.add(_ColorDraft())),
                icon: const Icon(Icons.add),
                label: Text(
                  colorRows.isEmpty
                      ? tr(context, 'إضافة لون', 'Add color')
                      : tr(context, 'إضافة لون آخر', 'Add another color'),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      labeled(
        tr(context, 'المقاسات', 'Sizes'),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sizes.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final size in sizes)
                    InputChip(
                      label: Text(size),
                      onDeleted: pickingImage
                          ? null
                          : () => editOptions(() => sizes.remove(size)),
                    ),
                ],
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: sizeName,
                    enabled: !pickingImage && sizes.length < 24,
                    decoration: InputDecoration(
                      hintText: tr(
                        context,
                        'مثال: S, M, L',
                        'Example: S, M, L',
                      ),
                    ),
                    onSubmitted: (_) => addSizes(),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: pickingImage || sizes.length >= 24
                      ? null
                      : addSizes,
                  icon: const Icon(Icons.add),
                  label: Text(tr(context, 'إضافة المقاسات', 'Add sizes')),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );

  Widget details() => Column(
    key: detailsKey,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextButton(
        onPressed: () => setState(() => showDetails = !showDetails),
        style: TextButton.styleFrom(
          foregroundColor: _ink,
          padding: EdgeInsets.zero,
          alignment: AlignmentDirectional.centerStart,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(tr(context, 'تفاصيل المنتج', 'Product details')),
            ),
            Icon(showDetails ? Icons.expand_less : Icons.expand_more),
          ],
        ),
      ),
      Visibility(
        visible: showDetails,
        maintainState: true,
        child: Column(
          children: [
            if (editing) ...[categoryControl(), const SizedBox(height: 12)],
            field(
              arabic ? en : ar,
              arabic ? 'الاسم بالإنجليزي' : 'Arabic name',
              arabic ? 'أدخل الاسم بالإنجليزي' : 'Enter Arabic name',
              direction: arabic ? TextDirection.ltr : TextDirection.rtl,
            ),
            const SizedBox(height: 12),
            ResponsivePair(
              first: field(
                descriptionAr,
                tr(context, 'الوصف بالعربي', 'Arabic description'),
                tr(
                  context,
                  'أدخل وصف المنتج بالعربي',
                  'Enter the Arabic description',
                ),
                direction: TextDirection.rtl,
                lines: 3,
                validator: (_) => null,
              ),
              second: field(
                descriptionEn,
                tr(context, 'الوصف بالإنجليزي', 'English description'),
                tr(
                  context,
                  'أدخل وصف المنتج بالإنجليزي',
                  'Enter the English description',
                ),
                direction: TextDirection.ltr,
                lines: 3,
                validator: (_) => null,
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => AdminProductPage(
    title: editing
        ? tr(context, 'تعديل المنتج', 'Edit Product')
        : tr(context, 'إضافة منتج', 'Add Product'),
    language: widget.language,
    footer: widget.buildFooter(!saving),
    body: PopScope(
      canPop: !saving,
      child: IgnorePointer(
        ignoring: saving,
        child: ColoredBox(
          color: catalogSurface,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (editing && image != null) ...[
                    photoPreview(),
                    const SizedBox(height: 14),
                  ],
                  field(
                    arabic ? ar : en,
                    tr(context, 'اسم المنتج', 'Product name'),
                    tr(context, 'أدخل اسم المنتج', 'Enter English name'),
                  ),
                  const SizedBox(height: 12),
                  if (!editing) ...[
                    categoryControl(),
                    const SizedBox(height: 12),
                  ],
                  field(
                    price,
                    tr(context, 'السعر', 'Price'),
                    tr(context, 'أدخل السعر', 'Enter price'),
                    currency: '₪',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) => parsePrice(value!) == null
                        ? tr(context, 'سعر غير صالح', 'Invalid price')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  field(
                    stock,
                    tr(context, 'كمية المخزون', 'Stock quantity'),
                    tr(context, 'أدخل كمية المخزون', 'Enter quantity'),
                    keyboard: TextInputType.number,
                    validator: (value) => stockValue(value!) == null
                        ? tr(context, 'عدد غير صالح', 'Invalid quantity')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  availability(),
                  const Divider(color: catalogBorder, height: 22),
                  productOptions(),
                  const Divider(color: catalogBorder, height: 22),
                  details(),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: saving || pickingImage ? null : save,
                    style: _adminButtonStyle(),
                    child: Text(
                      saving
                          ? tr(context, 'جارٍ الحفظ…', 'Saving…')
                          : editing
                          ? tr(context, 'حفظ التغييرات', 'Save Changes')
                          : tr(context, 'إضافة المنتج', 'Add Product'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog({required this.api});

  final ProductsApi api;

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final form = GlobalKey<FormState>();
  final ar = TextEditingController();
  final en = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    ar.dispose();
    en.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final category = await widget.api.addCategory(
        ar.text.trim(),
        en.text.trim(),
      );
      if (mounted) Navigator.pop(context, category);
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = failure is ProductsApiException && failure.status == 409
            ? tr(
                context,
                'يوجد تصنيف بهذا الاسم العربي أو الإنجليزي.',
                'A category already uses that Arabic or English name.',
              )
            : tr(
                context,
                'تعذر حفظ التصنيف. أعد المحاولة.',
                'Could not save category. Try again.',
              );
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: Text(tr(context, 'إضافة تصنيف', 'Add category')),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (controller, label, direction) in [
              (
                ar,
                tr(context, 'الاسم بالعربي', 'Arabic name'),
                TextDirection.rtl,
              ),
              (
                en,
                tr(context, 'الاسم بالإنجليزي', 'English name'),
                TextDirection.ltr,
              ),
            ])
              TextFormField(
                controller: controller,
                enabled: !saving,
                textDirection: direction,
                maxLength: 255,
                decoration: InputDecoration(labelText: label),
                validator: (value) => value!.trim().isEmpty
                    ? tr(context, 'هذا الحقل مطلوب', 'Required')
                    : null,
              ),
            if (error case final message?)
              Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(tr(context, 'إلغاء', 'Cancel')),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(
            saving
                ? tr(context, 'جارٍ الحفظ…', 'Saving…')
                : tr(context, 'حفظ', 'Save'),
          ),
        ),
      ],
    ),
  );
}
