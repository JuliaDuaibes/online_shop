import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'preview_ui.dart';
import 'products_api.dart';
import 'shop_preview.dart';
import 'store_data.dart' show latinDigits, parsePrice;

const _cream = Color(0xfffaf5ef);
const _panel = Color(0xfffffbf7);
const _ink = Color(0xff161212);
const _border = Color(0xffb9aba0);
const _stockBackground = Color(0xfff4ebe1);

ButtonStyle _adminButtonStyle({Size minimumSize = const Size(0, 48)}) =>
    FilledButton.styleFrom(
      backgroundColor: catalogBurgundy,
      foregroundColor: Colors.white,
      minimumSize: minimumSize,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    );

class AdminProductPage extends StatelessWidget {
  const AdminProductPage({
    super.key,
    required this.title,
    required this.language,
    required this.body,
    this.management = false,
  });

  final String title;
  final Widget language, body;
  final bool management;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _cream,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Row(
                  children: [
                    BackButton(
                      color: _ink,
                      onPressed: management
                          ? () {
                              final navigator = Navigator.of(context);
                              if (navigator.canPop()) {
                                navigator.maybePop();
                              } else {
                                navigator.pushNamed('/preview/store');
                              }
                            }
                          : null,
                    ),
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
                              fontSize: 27,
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
            ],
          ),
        ),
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
  });
  final Widget language;
  final Widget profileAvatar;
  final List<PreviewProduct> products;
  final ProductsApi api;

  @override
  State<PreviewAdmin> createState() => _PreviewAdminState();
}

class _PreviewAdminState extends State<PreviewAdmin> {
  final deleting = <int>{};
  List<PreviewProduct> get products => widget.products;

  Future<void> edit([PreviewProduct? current]) async {
    final product = await Navigator.push<PreviewProduct>(
      context,
      MaterialPageRoute(
        builder: (_) => _ProductEditor(
          language: widget.language,
          api: widget.api,
          product: current,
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

  Widget badge(String label, Color background, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w700, height: 1.1),
    ),
  );

  Widget productCard(PreviewProduct product) {
    final available = product.published && product.availableForSale;
    return Card.outlined(
      key: ValueKey(product.id),
      margin: EdgeInsets.zero,
      color: _panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: catalogBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 22),
        child: LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 143),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: constraints.maxWidth * .32,
                  child: AspectRatio(
                    aspectRatio: .82,
                    child: CatalogPhoto(bytes: product.image, radius: 10),
                  ),
                ),
                const SizedBox(width: 12),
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
                          fontSize: 20,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '₪ ${priceLabel(product.price).substring(1)}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 17,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 13),
                      badge(
                        tr(
                          context,
                          'المخزون   ${product.stock}',
                          'Stock   ${product.stock}',
                        ),
                        _stockBackground,
                        _ink,
                      ),
                      const SizedBox(height: 10),
                      badge(
                        !product.published
                            ? tr(context, 'غير منشور', 'Unpublished')
                            : available
                            ? tr(context, 'متوفر للبيع', 'Available for sale')
                            : tr(
                                context,
                                'غير متوفر للبيع',
                                'Unavailable for sale',
                              ),
                        available
                            ? const Color(0xffdce7d6)
                            : const Color(0xfff4dede),
                        available ? const Color(0xff153e27) : catalogBurgundy,
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<bool>(
                  tooltip: tr(context, 'خيارات المنتج', 'Product options'),
                  icon: const Icon(Icons.more_horiz, color: _ink),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 120),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(40, 40),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  enabled: !deleting.contains(product.id),
                  onSelected: (remove) =>
                      remove ? delete(product) : edit(product),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: false,
                      child: Text(tr(context, 'تعديل', 'Edit')),
                    ),
                    PopupMenuItem(
                      value: true,
                      child: Text(tr(context, 'حذف', 'Delete')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = products.where((product) => !product.deleted).toList();
    return AdminProductPage(
      title: tr(context, 'إدارة المنتجات', 'Product Management'),
      language: widget.language,
      management: true,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 15, 12, 0),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  widget.profileAvatar,
                  FilledButton.icon(
                    onPressed: () => edit(),
                    icon: const Icon(Icons.add, size: 23),
                    label: Text(tr(context, 'إضافة منتج', 'Add Product')),
                    style: _adminButtonStyle(minimumSize: const Size(172, 50)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 27),
            Expanded(
              child: active.isEmpty
                  ? Center(
                      child: Text(
                        tr(context, 'لا توجد منتجات بعد', 'No products yet'),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: active.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (_, index) => productCard(active[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({
    required this.language,
    required this.api,
    this.product,
  });
  final Widget language;
  final ProductsApi api;
  final PreviewProduct? product;

  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<_ProductEditor> {
  final form = GlobalKey<FormState>();
  late final ar = TextEditingController(text: widget.product?.ar);
  late final en = TextEditingController(text: widget.product?.en);
  late final description = TextEditingController(
    text: widget.product?.description,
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
  String? replacementName;
  Uint8List? replacement;
  Uint8List? get image => replacement ?? widget.product?.image;
  bool pickingImage = false;
  bool saving = false;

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
    setState(() => saving = true);
    try {
      final product = await widget.api.save(
        PreviewProduct(
          ar.text.trim(),
          en.text.trim(),
          description.text.trim(),
          parsePrice(price.text)!,
          stockValue(stock.text)!,
          category!,
          id: widget.product?.id,
          availableForSale: availableForSale,
          imageName: replacementName,
          image: replacement,
        ),
        expectedStock: widget.product?.stock,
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
    for (final controller in [ar, en, description, price, stock]) {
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

  TextStyle get labelStyle =>
      const TextStyle(color: _ink, fontSize: 17, fontWeight: FontWeight.w700);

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
      fillColor: _panel,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      enabledBorder: border,
      border: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: catalogBurgundy, width: 1.5),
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
      style: const TextStyle(color: _ink, fontSize: 17),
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
                  const Icon(Icons.add, size: 19, color: catalogBurgundy),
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
                      ? catalogBurgundy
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
          style: const TextStyle(color: Color(0xff766b64), fontSize: 15),
        ),
    ],
  );

  Widget photoPreview() => AspectRatio(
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
              backgroundColor: _panel,
              foregroundColor: _ink,
              shape: const CircleBorder(),
            ),
            icon: const Icon(Icons.edit_outlined, size: 22),
          ),
        ),
      ],
    ),
  );

  Widget photoPicker() {
    final label = tr(context, 'إضافة صورة', 'Add photo');
    return labeled(
      label,
      SizedBox(
        height: 96,
        child: Row(
          children: [
            if (image != null) ...[
              SizedBox(
                width: 105,
                height: 96,
                child: CatalogPhoto(bytes: image, radius: 9),
              ),
              const SizedBox(width: 10),
            ],
            const Spacer(),
            SizedBox(
              width: 104,
              height: 96,
              child: CustomPaint(
                painter: const _PhotoPickerBorder(),
                child: TextButton(
                  onPressed: pickingImage ? null : chooseImage,
                  style: TextButton.styleFrom(
                    foregroundColor: _ink,
                    padding: const EdgeInsets.all(6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add, size: 26),
                      const SizedBox(height: 4),
                      Text(label, style: const TextStyle(fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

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
            field(
              description,
              tr(context, 'الوصف', 'Description'),
              tr(context, 'أدخل وصف المنتج', 'Enter product description'),
              lines: 3,
              validator: (_) => null,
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
    body: PopScope(
      canPop: !saving,
      child: IgnorePointer(
        ignoring: saving,
        child: ColoredBox(
          color: _panel,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (editing) ...[photoPreview(), const SizedBox(height: 14)],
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
                  if (!editing) ...[photoPicker(), const SizedBox(height: 8)],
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

class _PhotoPickerBorder extends CustomPainter {
  const _PhotoPickerBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          const Radius.circular(9),
        ),
      );
    final paint = Paint()
      ..color = _border
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (double start = 0; start < metric.length; start += 7) {
        canvas.drawPath(
          metric.extractPath(start, (start + 4).clamp(0, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PhotoPickerBorder oldDelegate) => false;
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
