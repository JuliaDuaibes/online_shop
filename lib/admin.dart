import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'store_data.dart';
import 'store_widgets.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.data});
  final StoreData? data;

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  StreamSubscription<AuthState>? _subscription;
  User? _user;
  Future<bool>? _access;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    final data = widget.data;
    if (data == null) return;
    _user = data.client.auth.currentUser;
    if (_user != null) _access = data.isAdmin();
    _subscription = data.client.auth.onAuthStateChange.listen(
      (change) {
        final user = change.session?.user;
        if (user?.id == _user?.id) return;
        setState(() {
          _user = user;
          _access = user == null ? null : data.isAdmin();
        });
      },
      onError: (Object _) {
        if (mounted && _user != null) setState(() => _access = data.isAdmin());
      },
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await widget.data!.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تسجيل الخروج. حاول مجدداً.')),
        );
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة المتجر'),
        actions: [
          if (_user != null)
            IconButton(
              onPressed: _signingOut ? null : _signOut,
              icon: const Icon(Icons.logout),
              tooltip: 'تسجيل الخروج',
            ),
        ],
      ),
      body: data == null
          ? const StoreBody(
              children: [
                EmptyState('يتطلب تسجيل الدخول ربط المتجر بقاعدة البيانات.'),
              ],
            )
          : _user == null
          ? AdminSignIn(data: data)
          : FutureBuilder<bool>(
              future: _access,
              builder: (_, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return StoreBody(
                    children: [
                      RetryMessage(
                        message: 'تعذر التحقق من صلاحية الإدارة.',
                        retry: () => setState(() => _access = data.isAdmin()),
                      ),
                    ],
                  );
                }
                if (snapshot.data != true) {
                  return const StoreBody(
                    children: [
                      EmptyState('هذا الحساب لا يملك صلاحية الإدارة.'),
                    ],
                  );
                }
                return AdminWorkspace(key: ValueKey(_user!.id), data: data);
              },
            ),
    );
  }
}

class AdminSignIn extends StatefulWidget {
  const AdminSignIn({super.key, required this.data});
  final StoreData data;

  @override
  State<AdminSignIn> createState() => _AdminSignInState();
}

class _AdminSignInState extends State<AdminSignIn> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.data.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: StoreBody(
      children: [
        Text(
          'تسجيل دخول الإدارة',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        StoreField(
          controller: _email,
          label: 'البريد الإلكتروني',
          keyboard: TextInputType.emailAddress,
          direction: TextDirection.ltr,
          enabled: !_busy,
        ),
        StoreField(
          controller: _password,
          label: 'كلمة المرور',
          enabled: !_busy,
          secret: true,
        ),
        if (_failed)
          const Text('تعذر تسجيل الدخول. تحقق من بيانات الحساب وحاول مجدداً.'),
        FilledButton(
          onPressed: _busy ? null : _signIn,
          child: Text(_busy ? 'جارٍ تسجيل الدخول…' : 'تسجيل الدخول'),
        ),
      ],
    ),
  );
}

enum AdminSection { products, categories, orders }

const orderStatuses = {
  'new': 'جديد',
  'confirmed': 'مؤكد',
  'delivered': 'تم التسليم',
  'cancelled': 'ملغى',
};

class AdminWorkspace extends StatefulWidget {
  const AdminWorkspace({super.key, required this.data});
  final StoreData data;

  @override
  State<AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<AdminWorkspace> {
  AdminSection _section = AdminSection.products;
  late Future<Catalog> _catalog;
  Future<List<RowData>>? _orders;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _catalog = widget.data.catalog(admin: true);
  }

  void _reloadCatalog() =>
      setState(() => _catalog = widget.data.catalog(admin: true));
  void _reloadOrders() => setState(() => _orders = widget.data.orders());

  void _select(AdminSection section) => setState(() {
    _section = section;
    if (section == AdminSection.orders) _orders = widget.data.orders();
  });

  Future<void> _editCategory([RowData? category]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryEditor(data: widget.data, category: category),
      ),
    );
    if (mounted && saved == true) _reloadCatalog();
  }

  Future<void> _editProduct(Catalog catalog, [Product? product]) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ProductEditor(
          data: widget.data,
          categories: catalog.categories,
          product: product,
        ),
      ),
    );
    if (mounted && changed == true) _reloadCatalog();
  }

  Future<void> _updateStatus(RowData order, String status) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('تغيير الحالة إلى ${orderStatuses[status]}؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _updating) return;
    setState(() => _updating = true);
    try {
      await widget.data.updateStatus(order['id'] as String, status);
      if (!mounted) return;
      _reloadOrders();
      _reloadCatalog();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذر تعديل حالة الطلب.')));
        _reloadOrders();
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  List<Widget> _catalogContents(Catalog catalog) {
    if (_section == AdminSection.categories) {
      return [
        FilledButton.icon(
          onPressed: _editCategory,
          icon: const Icon(Icons.add),
          label: const Text('إضافة فئة'),
        ),
        if (catalog.categories.isEmpty) const EmptyState('لا توجد فئات.'),
        for (final category in catalog.categories)
          Card(
            child: ListTile(
              title: Text(category['name'] as String),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editCategory(category),
            ),
          ),
      ];
    }
    return [
      FilledButton.icon(
        onPressed: () => _editProduct(catalog),
        icon: const Icon(Icons.add),
        label: const Text('إضافة منتج'),
      ),
      if (catalog.products.isEmpty) const EmptyState('لا توجد منتجات.'),
      for (final product in catalog.products)
        Card(
          child: ListTile(
            title: Text(product.name),
            subtitle: Text(
              '${product.published ? 'منشور' : 'مسودة'} · المخزون: ${product.stock}',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editProduct(catalog, product),
          ),
        ),
    ];
  }

  List<Widget> _orderContents(List<RowData> orders) => [
    OutlinedButton.icon(
      onPressed: _updating ? null : _reloadOrders,
      icon: const Icon(Icons.refresh),
      label: const Text('تحديث الطلبات'),
    ),
    if (orders.isEmpty) const EmptyState('لا توجد طلبات.'),
    for (final order in orders) _orderCard(order),
  ];

  Widget _orderCard(RowData order) {
    final status = order['status'] as String;
    final actions = switch (status) {
      'new' => ['confirmed', 'cancelled'],
      'confirmed' => ['delivered', 'cancelled'],
      _ => <String>[],
    };
    final date = DateTime.parse(order['created_at'] as String).toLocal();
    final formattedDate = MaterialLocalizations.of(context)
        .formatShortDate(date);
    return Card(
      child: ExpansionTile(
        title: Text(order['customer_name'] as String),
        subtitle: Text('$formattedDate · ${orderStatuses[status]}'),
        trailing: PriceText(order['total_minor'] as int),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('رقم الطلب'),
          SelectableText(
            order['id'] as String,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.end,
          ),
          const SizedBox(height: 8),
          const Text('رقم الهاتف'),
          SelectableText(
            order['phone'] as String,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.end,
          ),
          Text('المدينة: ${order['city']}'),
          Text('عنوان التوصيل: ${order['address']}'),
          const Text('الدفع عند الاستلام'),
          const Divider(),
          for (final item in (order['order_items'] as List).cast<RowData>())
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item['product_name'] as String),
              subtitle: Text('الكمية: ${item['quantity']}'),
              trailing: PriceText(item['unit_price_minor'] as int),
            ),
          if (actions.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final action in actions)
                  OutlinedButton(
                    onPressed: _updating
                        ? null
                        : () => _updateStatus(order, action),
                    child: Text(switch (action) {
                      'confirmed' => 'تأكيد الطلب',
                      'delivered' => 'تسجيل التسليم',
                      _ => 'إلغاء الطلب',
                    }),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _sectionBody<T>(
    Future<T> future,
    List<Widget> Function(T) contents,
    VoidCallback retry,
  ) {
    return FutureBuilder<T>(
      future: future,
      builder: (_, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return RetryMessage(message: 'تعذر تحميل البيانات.', retry: retry);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: contents(snapshot.data!),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => StoreBody(
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final tab in const {
            AdminSection.products: 'المنتجات',
            AdminSection.categories: 'الفئات',
            AdminSection.orders: 'الطلبات',
          }.entries)
            ChoiceChip(
              label: Text(tab.value),
              selected: _section == tab.key,
              onSelected: (selected) {
                if (selected) _select(tab.key);
              },
            ),
        ],
      ),
      if (_section == AdminSection.orders)
        _sectionBody(_orders!, _orderContents, _reloadOrders)
      else
        _sectionBody(_catalog, _catalogContents, _reloadCatalog),
    ],
  );
}

class CategoryEditor extends StatefulWidget {
  const CategoryEditor({super.key, required this.data, this.category});

  final StoreData data;
  final RowData? category;

  @override
  State<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<CategoryEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.category?['name'] as String?,
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.data.saveCategory(
        widget.category?['id'] as String?,
        _name.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (error) {
      if (mounted)
        setState(
          () => _error = error.code == '23505'
              ? 'اسم الفئة مستخدم بالفعل.'
              : 'تعذر حفظ الفئة.',
        );
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر حفظ الفئة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.category == null ? 'إضافة فئة' : 'تعديل الفئة'),
      ),
      body: Form(
        key: _form,
        child: StoreBody(
          children: [
            StoreField(
              controller: _name,
              label: 'اسم الفئة',
              limit: 100,
              enabled: !_busy,
            ),
            if (_error != null) Text(_error!),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ الفئة'),
            ),
          ],
        ),
      ),
    ),
  );
}

class ProductEditor extends StatefulWidget {
  const ProductEditor({
    super.key,
    required this.data,
    required this.categories,
    this.product,
  });

  final StoreData data;
  final Product? product;
  final List<RowData> categories;

  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product?.name);
  late final _description = TextEditingController(
    text: widget.product?.description,
  );
  late final _price = TextEditingController(
    text: widget.product == null
        ? ''
        : money(widget.product!.price).substring(2),
  );
  late final _stock = TextEditingController(
    text: (widget.product?.stock ?? 0).toString(),
  );
  late final _photos = [...?widget.product?.photos];
  late String? _category = widget.product?.categoryId;
  late bool _published = widget.product?.published ?? false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final field in [_name, _description, _price, _stock]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'صور المنتجات',
            extensions: ['jpg', 'jpeg', 'png', 'webp'],
            mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      final path = await widget.data.uploadPhoto(file);
      if (mounted) setState(() => _photos.add(path));
    } on FormatException {
      if (mounted)
        setState(
          () => _error =
              'اختر صورة بصيغة JPEG أو PNG أو WebP بحجم أقصاه ٥ ميغابايت.',
        );
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر رفع الصورة. حاول مجدداً.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.data.saveProduct(widget.product, {
        'name': _name.text.trim(),
        'description': _description.text.trim(),
        'price_minor': parsePrice(_price.text),
        'stock': int.parse(latinDigits(_stock.text.trim())),
        'category_id': _category,
        'photos': _photos,
        'published': _published,
      });
      if (mounted) Navigator.pop(context, true);
    } on StateError {
      if (mounted) {
        setState(
          () => _error =
              'تغيّر المخزون أثناء التعديل. أعد فتح المنتج لتحديث الكمية.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر حفظ المنتج. حاول مجدداً.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'إضافة منتج' : 'تعديل المنتج'),
      ),
      body: Form(
        key: _form,
        child: StoreBody(
          children: [
            StoreField(
              controller: _name,
              label: 'اسم المنتج',
              limit: 150,
              enabled: !_busy,
            ),
            StoreField(
              controller: _description,
              label: 'الوصف',
              limit: 5000,
              lines: 4,
              enabled: !_busy,
            ),
            StoreField(
              controller: _price,
              label: 'السعر بالشيكل (₪)',
              enabled: !_busy,
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              validator: (value) => parsePrice(value ?? '') == null
                  ? 'أدخل سعراً صالحاً بمنزلتين عشريتين كحد أقصى'
                  : null,
            ),
            StoreField(
              controller: _stock,
              label: 'كمية المخزون',
              enabled: !_busy,
              keyboard: TextInputType.number,
              validator: (value) {
                final quantity = int.tryParse(latinDigits(value?.trim() ?? ''));
                return quantity == null || quantity < 0 || quantity > 1000000
                    ? 'أدخل كمية من ٠ إلى ١٬٠٠٠٬٠٠٠'
                    : null;
              },
            ),
            DropdownButtonFormField<String>(
              initialValue: _category ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الفئة'),
              items: [
                const DropdownMenuItem(value: '', child: Text('بدون فئة')),
                for (final category in widget.categories)
                  DropdownMenuItem(
                    value: category['id'] as String,
                    child: Text(category['name'] as String),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) =>
                        setState(() => _category = value == '' ? null : value),
            ),
            SwitchListTile(
              value: _published,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _published = value),
              title: Text(_published ? 'منشور' : 'مسودة'),
              subtitle: const Text('عرض المنتج في المتجر'),
            ),
            for (final path in _photos)
              Card(
                key: ValueKey(path),
                child: Column(
                  children: [
                    ProductPhoto(data: widget.data, path: path, height: 144),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _photos.remove(path)),
                      child: const Text('إزالة الصورة'),
                    ),
                  ],
                ),
              ),
            OutlinedButton.icon(
              onPressed: _busy || _photos.length >= 8 ? null : _addPhoto,
              icon: const Icon(Icons.upload),
              label: Text('رفع صورة (${_photos.length}/8)'),
            ),
            if (_error != null) Text(_error!),
            if (_busy) const LinearProgressIndicator(),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('حفظ المنتج'),
            ),
          ],
        ),
      ),
    ),
  );
}
