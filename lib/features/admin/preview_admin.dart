import 'dart:math';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/localization/shop_localizations.dart';
import '../../shared/theme/shop_theme.dart';
import '../../shared/utils/price_input.dart';
import '../../shared/widgets/preview_ui.dart';
import '../catalog/product_options.dart';
import '../catalog/products_api.dart';
import '../catalog/shop_preview.dart';

const _ink = Color(0xff161212);
const _border = Color(0xffb9aba0);
const _stockBackground = Color(0xfff4ebe1);
const _editorPaper = Color(0xfffaf5f1);
const _editorSurface = Color(0xfffdf9f8);
const _editorLine = Color(0xffd2c3c0);
const _editorTint = Color(0xfff6e8ea);
const _editorBurgundy = Color(0xff741b3b);
const _editorMuted = Color(0xff806f70);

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
    this.editor = false,
  });

  final String title;
  final Widget language, body;
  final Widget? leading, footer;
  final bool editor;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: editor ? _editorPaper : null,
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: editor
                ? const EdgeInsets.fromLTRB(10, 4, 10, 6)
                : const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Row(
              children: [
                leading ?? BackButton(color: editor ? _editorBurgundy : _ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: FittedBox(
                      alignment: AlignmentDirectional.centerStart,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        style: TextStyle(
                          color: editor ? _editorBurgundy : _ink,
                          fontSize: ShopFontSize.pageTitle,
                          height: 1.12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (language case LanguageButton(:final onPressed) when editor)
                  TextButton.icon(
                    onPressed: onPressed,
                    icon: const Icon(Icons.language_rounded, size: 22),
                    label: Text(shopText(context, 'common.switchLanguage')),
                    style: TextButton.styleFrom(
                      foregroundColor: _editorBurgundy,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  )
                else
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
        title: Text(shopText(context, 'admin.deleteProduct')),
        content: Text(product.name(context)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(shopText(context, 'admin.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(shopText(context, 'admin.delete')),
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
            content: Text(shopText(context, 'admin.couldNotDeleteProduct')),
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
              shopText(context, 'admin.couldNotUpdateSaleAvailability'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => updating.remove(id));
    }
  }

  Widget productMenu(PreviewProduct product) => PopupMenuButton<bool>(
    tooltip: shopText(context, 'admin.productOptions'),
    icon: const Icon(Icons.more_vert, color: catalogPrimary),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      backgroundColor: _stockBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    enabled: !deleting.contains(product.id) && !updating.contains(product.id),
    onSelected: (remove) => remove ? delete(product) : edit(product),
    itemBuilder: (context) => [
      PopupMenuItem(value: false, child: Text(shopText(context, 'admin.edit'))),
      PopupMenuItem(
        value: true,
        child: Text(shopText(context, 'admin.delete')),
      ),
    ],
  );

  Widget productCard(PreviewProduct product) {
    final available = product.published && product.availableForSale;
    final status = !product.published
        ? shopText(context, 'admin.unpublished')
        : available
        ? shopText(context, 'admin.availableForSale')
        : shopText(context, 'common.unavailableForSale');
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
                            shopText(context, 'admin.stockCount', {
                              'stock': product.stock,
                            }),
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
        hintText: shopText(context, 'admin.searchProductsHint'),
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: search.text.isEmpty
            ? null
            : IconButton(
                tooltip: shopText(context, 'common.clearSearch'),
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
      label: Text(shopText(context, 'admin.addProductAction')),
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
      title: shopText(context, 'admin.productManagement'),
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
                                ? shopText(context, 'common.noProductsYet')
                                : shopText(context, 'admin.noMatchingProducts'),
                          ),
                          if (query.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                FocusScope.of(context).unfocus();
                                setState(search.clear);
                              },
                              child: Text(
                                shopText(context, 'common.showAllProducts'),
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
    this.allowReselection = false,
  });

  final AdminTab? selected;
  final ValueChanged<AdminTab>? onSelected;
  final bool allowReselection;

  VoidCallback? action(AdminTab tab) {
    final select = onSelected;
    return select == null || (!allowReselection && selected == tab)
        ? null
        : () => select(tab);
  }

  @override
  Widget build(BuildContext context) => ShopFooter(
    children: [
      ShopFooterDestination(
        label: shopText(context, 'admin.products'),
        icon: const Icon(Icons.inventory_2_outlined),
        onPressed: action(AdminTab.products),
        selected: selected == AdminTab.products,
      ),
      ShopFooterDestination(
        label: shopText(context, 'admin.orders'),
        tooltip: shopText(context, 'common.orderManagement'),
        icon: const Icon(Icons.receipt_long_outlined),
        onPressed: action(AdminTab.orders),
        selected: selected == AdminTab.orders,
      ),
      ShopFooterDestination(
        label: shopText(context, 'admin.preview'),
        tooltip: shopText(context, 'admin.storePreview'),
        icon: const Icon(Icons.storefront_outlined),
        onPressed: action(AdminTab.preview),
        selected: selected == AdminTab.preview,
      ),
      ShopFooterDestination(
        label: shopText(context, 'common.account'),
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
      if (!showDetails && (arabic ? en : ar).text.trim().isEmpty) {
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
        showError(shopText(context, 'admin.invalidColor'));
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
      showError(shopText(context, 'admin.productPhotoSizeLimit'));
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
          ? shopText(context, 'admin.couldNotSaveProduct')
          : shopText(context, 'admin.couldNotUploadPhoto');
      final detail = error is ProductsApiException ? error.detail : null;
      showError(detail == null ? message : '$message. $detail');
    }
  }

  void showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
        showError(shopText(context, 'admin.photoOpenFailed'));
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
        showError(shopText(context, 'admin.photoCountLimit', {'limit': limit}));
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
        showError(shopText(context, 'admin.photoFileRequirements'));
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
      showError(shopText(context, 'admin.invalidSizes'));
      return false;
    }
    editOptions(() {
      sizes.addAll(added);
      sizeName.clear();
      showSizeInput = false;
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
  bool showSizeInput = false;

  TextStyle get labelStyle => const TextStyle(
    color: catalogText,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  static const _sectionStyle = TextStyle(
    color: _editorBurgundy,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  InputDecoration decoration({String? hint, String? currency}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: const BorderSide(color: _editorLine),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _editorMuted),
      prefixIcon: currency == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Text(currency, style: labelStyle),
                ),
                const SizedBox(
                  height: 22,
                  child: VerticalDivider(width: 1, color: _editorLine),
                ),
                const SizedBox(width: 10),
              ],
            ),
      prefixIconConstraints: const BoxConstraints(minHeight: 36),
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      enabledBorder: border,
      border: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _editorBurgundy, width: 1.5),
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
      textAlign: direction == TextDirection.ltr
          ? TextAlign.left
          : direction == TextDirection.rtl
          ? TextAlign.right
          : TextAlign.start,
      keyboardType: keyboard,
      style: const TextStyle(color: catalogText, fontSize: 14),
      decoration: decoration(hint: hint, currency: currency),
      validator:
          validator ??
          (value) => value!.trim().isEmpty
              ? shopText(context, 'admin.required')
              : null,
    ),
  );

  Widget categoryControl() => labeled(
    shopText(context, 'common.category'),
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
        final hint = shopText(context, 'common.category');
        final retry = shopText(context, 'admin.reloadCategories');
        final selected = items.containsKey(category) ? category : null;
        return DropdownButtonFormField<String>(
          key: categoryField,
          initialValue: selected,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down, color: catalogText),
          style: const TextStyle(color: catalogText, fontSize: 14),
          decoration: decoration(),
          hint: Text(hint, style: const TextStyle(color: _editorMuted)),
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
                  Text(shopText(context, 'admin.addCategory')),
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
          validator: (value) =>
              value == null ? shopText(context, 'admin.chooseCategory') : null,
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
                shopText(context, 'admin.availableForSale'),
                style: labelStyle,
              ),
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Switch(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                value: availableForSale,
                thumbColor: const WidgetStatePropertyAll(Colors.white),
                trackColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? _editorBurgundy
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
          shopText(context, 'admin.saleAvailabilityHint'),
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
              tooltip: shopText(context, 'admin.changePhoto'),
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
                tooltip: shopText(context, 'admin.removeNamedPhoto', {
                  'name': photo.name,
                }),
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
                    shopText(context, 'admin.arabicColorName'),
                    TextDirection.rtl,
                    (value) => row.ar = value,
                  ),
                  second: colorField(
                    row.en,
                    shopText(context, 'admin.englishColorName'),
                    TextDirection.ltr,
                    (value) => row.en = value,
                  ),
                ),
              ),
              IconButton(
                onPressed: pickingImage
                    ? null
                    : () => editOptions(() => colorRows.remove(row)),
                tooltip: shopText(context, 'admin.removeColor'),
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
                      ? shopText(context, 'admin.chooseColorPhoto')
                      : shopText(context, 'admin.changeColorPhoto'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget section(List<Widget> children, {EdgeInsetsGeometry? padding}) =>
      Container(
        padding: padding ?? const EdgeInsets.fromLTRB(13, 10, 13, 10),
        decoration: BoxDecoration(
          color: _editorSurface,
          border: Border.all(color: _editorLine),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );

  Widget sectionHeading(IconData icon, String title) => Row(
    children: [
      Icon(icon, color: _editorBurgundy, size: 23),
      const SizedBox(width: 10),
      Flexible(
        flex: 3,
        child: Semantics(
          header: true,
          child: Text(title, style: _sectionStyle),
        ),
      ),
      const SizedBox(width: 12),
      const Expanded(child: Divider(color: _editorLine)),
    ],
  );

  Widget galleryUpload() => CustomPaint(
    foregroundPainter: const _UploadOutline(),
    child: TextButton(
      onPressed: pickingImage || gallery.length >= 8 ? null : addGallery,
      style: TextButton.styleFrom(
        backgroundColor: _editorTint,
        disabledBackgroundColor: _editorTint,
        foregroundColor: _editorBurgundy,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        minimumSize: const Size(0, 98),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.image_outlined, size: 36),
          const SizedBox(height: 3),
          Text(
            shopText(context, 'admin.addProductPhotos'),
            textAlign: TextAlign.center,
            style: _sectionStyle,
          ),
          Text(
            shopText(context, 'admin.uploadMultiplePhotos'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _editorMuted,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
  );

  Widget optionButton(
    String label,
    VoidCallback? onPressed, {
    IconData icon = Icons.add,
  }) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 17),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      foregroundColor: _editorBurgundy,
      side: BorderSide(
        color: onPressed == null ? _editorLine : _editorBurgundy,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );

  Widget productOptions() => section([
    sectionHeading(
      Icons.image_outlined,
      shopText(context, 'admin.photosOptions'),
    ),
    const SizedBox(height: 12),
    if (editing && image != null) ...[
      photoPreview(),
      const SizedBox(height: 10),
    ],
    galleryUpload(),
    if (gallery.isNotEmpty) ...[
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (index, photo) in gallery.indexed)
            photoTile(
              photo,
              pickingImage
                  ? null
                  : () => editOptions(() => gallery.removeAt(index)),
            ),
        ],
      ),
    ],
    const Divider(color: _editorLine, height: 12),
    Row(
      children: [
        Expanded(
          child: Text(shopText(context, 'admin.colors'), style: labelStyle),
        ),
        Flexible(
          child: optionButton(
            colorRows.isEmpty
                ? shopText(context, 'admin.addColor')
                : shopText(context, 'admin.addAnotherColor'),
            pickingImage || colorRows.length >= 12
                ? null
                : () => editOptions(() => colorRows.add(_ColorDraft())),
          ),
        ),
      ],
    ),
    for (final row in colorRows) colorEditor(row),
    const Divider(color: _editorLine, height: 5),
    Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 9,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(shopText(context, 'admin.sizes'), style: labelStyle),
              if (sizes.isEmpty && !showSizeInput)
                Container(
                  decoration: const ShapeDecoration(
                    color: _editorTint,
                    shape: StadiumBorder(),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: const Text(
                    'S, M, L',
                    textDirection: TextDirection.ltr,
                  ),
                ),
            ],
          ),
        ),
        Flexible(
          child: optionButton(
            shopText(context, 'admin.addSizes'),
            pickingImage || sizes.length >= 24
                ? null
                : () {
                    if (showSizeInput && sizeName.text.trim().isNotEmpty) {
                      addSizes();
                    } else {
                      setState(() => showSizeInput = !showSizeInput);
                    }
                  },
            icon: showSizeInput ? Icons.check : Icons.add,
          ),
        ),
      ],
    ),
    if (showSizeInput)
      TextField(
        controller: sizeName,
        autofocus: true,
        enabled: !pickingImage,
        decoration: decoration(hint: shopText(context, 'admin.sizeExample')),
        onSubmitted: (_) => addSizes(),
      ),
    if (sizes.isNotEmpty)
      Wrap(
        spacing: 6,
        children: [
          for (final size in sizes)
            InputChip(
              label: Text(size),
              backgroundColor: _editorTint,
              onDeleted: pickingImage
                  ? null
                  : () => editOptions(() => sizes.remove(size)),
            ),
        ],
      ),
  ]);

  Widget details() => KeyedSubtree(
    key: detailsKey,
    child: section([
      TextButton(
        onPressed: () => setState(() => showDetails = !showDetails),
        style: TextButton.styleFrom(
          foregroundColor: _editorBurgundy,
          padding: EdgeInsets.zero,
          alignment: AlignmentDirectional.centerStart,
        ),
        child: Row(
          children: [
            const Icon(Icons.article_outlined, size: 23),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                shopText(context, 'admin.productDetails'),
                style: _sectionStyle,
              ),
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
            const SizedBox(height: 4),
            field(
              arabic ? en : ar,
              shopText(context, 'admin.otherLanguageName'),
              shopText(context, 'admin.enterOtherLanguageName'),
              direction: arabic ? TextDirection.ltr : TextDirection.rtl,
            ),
            const SizedBox(height: 12),
            ResponsivePair(
              first: field(
                descriptionAr,
                shopText(context, 'admin.arabicDescription'),
                shopText(context, 'admin.enterTheArabicDescription'),
                direction: TextDirection.rtl,
                lines: 3,
                validator: (_) => null,
              ),
              second: field(
                descriptionEn,
                shopText(context, 'admin.englishDescription'),
                shopText(context, 'admin.enterTheEnglishDescription'),
                direction: TextDirection.ltr,
                lines: 3,
                validator: (_) => null,
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    ], padding: const EdgeInsets.symmetric(horizontal: 13)),
  );

  Widget productInformation() => section([
    sectionHeading(
      Icons.shopping_bag_outlined,
      shopText(context, 'admin.productInformation'),
    ),
    const SizedBox(height: 9),
    field(
      arabic ? ar : en,
      shopText(context, 'admin.productName'),
      shopText(context, 'admin.productName'),
    ),
    const SizedBox(height: 8),
    categoryControl(),
    const SizedBox(height: 8),
    ResponsivePair(
      breakpoint: 235,
      spacing: 13,
      first: field(
        price,
        shopText(context, 'admin.price'),
        shopText(context, 'admin.price'),
        currency: '₪',
        keyboard: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) => parsePrice(value!) == null
            ? shopText(context, 'admin.invalidPrice')
            : null,
      ),
      second: field(
        stock,
        shopText(context, 'admin.stock'),
        shopText(context, 'admin.stock'),
        keyboard: TextInputType.number,
        validator: (value) => stockValue(value!) == null
            ? shopText(context, 'admin.invalidQuantity')
            : null,
      ),
    ),
    const SizedBox(height: 6),
    const Divider(color: _editorLine, height: 10),
    availability(),
  ]);

  @override
  Widget build(BuildContext context) => AdminProductPage(
    editor: true,
    title: editing
        ? shopText(context, 'admin.editProduct')
        : shopText(context, 'admin.addProduct'),
    language: widget.language,
    footer: widget.buildFooter(!saving),
    body: PopScope(
      canPop: !saving,
      child: IgnorePointer(
        ignoring: saving,
        child: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    productInformation(),
                    const SizedBox(height: 10),
                    productOptions(),
                    const SizedBox(height: 10),
                    details(),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: saving || pickingImage ? null : save,
                      style: _adminButtonStyle(minimumSize: const Size(0, 44))
                          .copyWith(
                            backgroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.disabled)
                                  ? null
                                  : _editorBurgundy,
                            ),
                            shape: const WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(9),
                                ),
                              ),
                            ),
                          ),
                      child: Text(
                        saving
                            ? shopText(context, 'admin.saving')
                            : editing
                            ? shopText(context, 'common.saveChanges')
                            : shopText(context, 'admin.submitProduct'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _UploadOutline extends CustomPainter {
  const _UploadOutline();

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          const Radius.circular(10),
        ),
      );
    final paint = Paint()
      ..color = _editorBurgundy.withValues(alpha: .65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final edge in outline.computeMetrics()) {
      for (var start = 0.0; start < edge.length; start += 7) {
        canvas.drawPath(edge.extractPath(start, start + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_UploadOutline oldDelegate) => false;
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
            ? shopText(context, 'admin.duplicateCategory')
            : shopText(context, 'admin.categorySaveFailed');
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: Text(shopText(context, 'admin.addCategory')),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (controller, label, direction) in [
              (ar, shopText(context, 'admin.arabicName'), TextDirection.rtl),
              (en, shopText(context, 'admin.englishName'), TextDirection.ltr),
            ])
              TextFormField(
                controller: controller,
                enabled: !saving,
                textDirection: direction,
                maxLength: 255,
                decoration: InputDecoration(labelText: label),
                validator: (value) => value!.trim().isEmpty
                    ? shopText(context, 'admin.required')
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
          child: Text(shopText(context, 'admin.cancel')),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(
            saving
                ? shopText(context, 'admin.saving')
                : shopText(context, 'admin.save'),
          ),
        ),
      ],
    ),
  );
}
