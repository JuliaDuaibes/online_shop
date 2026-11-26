import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oline_shop/account_settings.dart';
import 'package:oline_shop/main.dart';
import 'package:oline_shop/shop_preview.dart';
import 'package:oline_shop/store_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

const demoProducts = [
  PreviewProduct('قميص قطني', 'Cotton shirt', '', 9500, 24, 'clothing'),
  PreviewProduct('بنطال جينز', 'Jeans', '', 12000, 12, 'clothing'),
  PreviewProduct('حذاء رياضي', 'Sneakers', '', 21000, 8, 'shoes'),
  PreviewProduct('حقيبة ظهر', 'Backpack', '', 15000, 15, 'accessories'),
];

http.Client previewProductsClient({
  List<PreviewProduct> products = demoProducts,
  String? role = 'customer',
  String loginRole = 'customer',
  void Function(Map<String, dynamic>)? onOrder,
  void Function(Map<String, dynamic>)? onProductSave,
}) {
  var sessionRole = role;
  var profile = {'email': 'tester@example.test', 'full_name': '', 'phone': ''};
  final rows = [
    for (final (index, product) in products.indexed)
      <String, dynamic>{
        'id': index + 1,
        'ar': product.ar,
        'en': product.en,
        'description': product.description,
        'price_minor': product.price,
        'stock': product.stock,
        'category': product.category,
        'available_for_sale': product.availableForSale,
      },
  ];
  final categories = [
    {'id': 'clothing', 'ar': 'ملابس', 'en': 'Clothing'},
    {'id': 'shoes', 'ar': 'أحذية', 'en': 'Shoes'},
    {'id': 'accessories', 'ar': 'إكسسوارات', 'en': 'Accessories'},
  ];
  return MockClient((request) async {
    const headers = {'content-type': 'application/json; charset=utf-8'};
    switch (request.url.path) {
      case '/orders':
        expect(request.method, 'POST');
        onOrder!(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          '{"id":1,"payment_status":"unpaid"}',
          200,
          headers: headers,
        );
      case '/categories':
        if (request.method == 'POST') {
          final names = jsonDecode(request.body) as Map<String, dynamic>;
          final row = {
            'id': 'scarves',
            'ar': names['ar'] as String,
            'en': names['en'] as String,
          };
          categories.add(row);
          return http.Response(jsonEncode(row), 201, headers: headers);
        }
        return http.Response(jsonEncode(categories), 200, headers: headers);
      case '/auth/me':
        if (sessionRole == null) return http.Response('', 401);
        return http.Response(
          jsonEncode({
            'email': 'tester@example.test',
            'role': sessionRole,
            'photo': profile['photo'],
          }),
          200,
          headers: headers,
        );
      case '/auth/login':
        sessionRole = loginRole;
        return http.Response('', 204);
      case '/auth/profile':
        if (sessionRole == null) return http.Response('', 401);
        if (request.method == 'PUT') {
          profile = {
            ...profile,
            ...Map<String, String>.from(jsonDecode(request.body) as Map),
          };
        }
        return http.Response(jsonEncode(profile), 200, headers: headers);
      case '/auth/logout':
        sessionRole = null;
        return http.Response('', 204);
    }
    if (request.method == 'GET') {
      expect(request.url.path, anyOf('/products', '/admin/products'));
      if (request.url.path == '/admin/products') expect(sessionRole, 'admin');
      return http.Response(
        jsonEncode(rows.where((row) => row['deleted'] != true).toList()),
        200,
        headers: headers,
      );
    }
    if (request.method == 'DELETE') {
      expect(sessionRole, 'admin');
      final id = int.parse(request.url.pathSegments.last);
      rows.singleWhere((row) => row['id'] == id)['deleted'] = true;
      return http.Response('', 204);
    }
    final creating = request.method == 'POST';
    expect(request.method, creating ? 'POST' : 'PUT');
    final id = creating
        ? rows.length + 1
        : int.parse(request.url.pathSegments.last);
    final row = {...jsonDecode(request.body) as Map<String, dynamic>, 'id': id};
    onProductSave?.call(row);
    if (creating) {
      expect(request.url.path, '/products');
      rows.add(row);
    } else {
      expect(request.url.path, '/products/$id');
      rows[rows.indexWhere((row) => row['id'] == id)] = row;
    }
    return http.Response(
      jsonEncode(row),
      creating ? 201 : 200,
      headers: headers,
    );
  });
}

void previewRoute(WidgetTester tester, String route) {
  tester.binding.platformDispatcher.defaultRouteNameTestValue = route;
  addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final role in ['admin', 'customer']) {
    testWidgets('$role can save and reload account settings', (tester) async {
      await tester.binding.setSurfaceSize(const Size(850, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = previewProductsClient(role: role);
      addTearDown(client.close);
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPY'
        '6JIJAAMIAV/f/KW/AAAAAElFTkSuQmCC',
      );
      final directory = Directory.systemTemp.createTempSync('shop-avatar-');
      final photo = File('${directory.path}/avatar.png')
        ..writeAsBytesSync(bytes);
      addTearDown(() {
        photo.deleteSync();
        directory.deleteSync();
      });
      const selector = MethodChannel('plugins.flutter.io/file_selector');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(selector, (call) async {
        expect(call.method, 'openFile');
        return [photo.path];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(selector, null));

      Future<void> openSettings() async {
        await tester.pumpWidget(StoreApp(productsClient: client));
        await tester.pumpAndSettle();
        await tap(tester, find.byTooltip('إعدادات الحساب'));
        final title = find.text('إعدادات الحساب');
        expect(Directionality.of(tester.element(title)), TextDirection.rtl);
        await tap(tester, find.text('English'));
        expect(
          Directionality.of(tester.element(find.text('Account Settings'))),
          TextDirection.ltr,
        );
      }

      Finder field(String label) => find.widgetWithText(TextField, label);
      final avatar = find.byType(ProfileAvatar);
      await openSettings();
      expect(tester.widget<ProfileAvatar>(avatar).photo, isNull);
      expect(tester.widget<TextField>(field('Email')).readOnly, isTrue);
      await tester.enterText(field('Full Name'), 'Updated Name');
      await tester.enterText(field('Phone Number'), '+970 555 123');
      await tester.runAsync(() async {
        await tester.tap(find.text('Change Photo'));
        for (var attempt = 0; attempt < 100; attempt++) {
          await tester.pump();
          if (tester.widget<ProfileAvatar>(avatar).photo != null) return;
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
      await tap(tester, find.text('Save Changes'));
      expect(find.text('Changes saved'), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      expect(find.byTooltip('Account Settings'), findsOneWidget);
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
      expect(
        find.text(role == 'admin' ? 'Product Management' : 'Store'),
        findsWidgets,
      );
      if (role == 'customer') expect(find.byTooltip('Cart'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(StoreApp(productsClient: client));
      await tester.pumpAndSettle();
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
      await openSettings();
      expect(find.text('Updated Name'), findsOneWidget);
      expect(find.text('+970 555 123'), findsOneWidget);
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
    });
  }

  testWidgets('product management preview opens the shared add and edit form', (
    tester,
  ) async {
    previewRoute(tester, '/preview/product-management');
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(role: 'admin')),
    );
    await tester.pumpAndSettle();

    final heading = find.text('إدارة المنتجات');
    expect(Directionality.of(tester.element(heading)), TextDirection.rtl);
    await tap(tester, find.text('EN'));
    expect(
      Directionality.of(tester.element(find.text('Product Management'))),
      TextDirection.ltr,
    );
    expect(find.text('Cotton shirt'), findsOneWidget);

    await tap(tester, find.text('Add Product'));
    expect(find.text('Product name'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    await tap(tester, find.byTooltip('Product options').first);
    await tap(tester, find.text('Edit'));
    expect(find.text('Edit Product'), findsOneWidget);
    expect(find.text('Cotton shirt'), findsOneWidget);
  });

  testWidgets(
    'customer preview shows products added and edited in management',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      previewRoute(tester, '/preview/product-management');
      await tester.pumpWidget(
        StoreApp(productsClient: previewProductsClient(role: 'admin')),
      );
      await tester.pumpAndSettle();
      expect(find.text('معاينة كزبون'), findsNothing);
      await tap(tester, find.text('EN'));
      await tap(tester, find.text('Add Product'));

      Future<void> enter(String hint, String value) async {
        final field = find.widgetWithText(TextFormField, hint);
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }

      await tap(tester, find.text('Product details'));
      await enter('Enter Arabic name', 'وشاح');
      await enter('Enter English name', 'Linen scarf');
      await enter('Enter price', '64.25');
      await enter('Enter quantity', '5');
      await tap(tester, find.byType(DropdownButtonFormField<String>));
      await tap(tester, find.text('Add category').last);
      final dialog = find.byType(AlertDialog);
      final categoryFields = find.descendant(
        of: dialog,
        matching: find.byType(TextFormField),
      );
      await tester.enterText(categoryFields.first, 'أوشحة');
      await tester.enterText(categoryFields.last, 'Scarves');
      await tap(
        tester,
        find.descendant(of: dialog, matching: find.text('Save')),
      );
      expect(find.text('Scarves'), findsOneWidget);
      expect(find.text('Linen scarf'), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, 'Add Product'));

      Future<void> verifyPreview(String name, String price) async {
        Navigator.of(tester.element(find.text('Product Management')))
            .pushNamed('/preview/store');
        await tester.pumpAndSettle();
        await tap(tester, find.byTooltip('Filter products'));
        await tap(tester, find.byType(DropdownButtonFormField<String>));
        await tap(tester, find.text('Scarves').last);
        await tap(tester, find.text('Apply filters'));
        expect(find.text(name), findsOneWidget);
        expect(find.text(price), findsOneWidget);
        expect(find.text('Cotton shirt'), findsNothing);
        await tap(tester, find.byType(BackButton));
      }

      await verifyPreview('Linen scarf', '₪64.25');
      final productRow = find.widgetWithText(Card, 'Linen scarf');
      await tester.scrollUntilVisible(productRow, 220);
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: productRow,
          matching: find.byTooltip('Product options'),
        ),
      );
      await tap(tester, find.text('Edit'));
      await enter('Enter English name', 'Silk scarf');
      await enter('Enter price', '75.50');
      await tap(tester, find.text('Save Changes'));
      await verifyPreview('Silk scarf', '₪75.50');

      Navigator.of(tester.element(find.text('Product Management'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Product Management'), findsOneWidget);
    },
  );

  testWidgets('sale status retains stock and deletion requires confirmation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Map<String, dynamic>? saved;
    await tester.pumpWidget(
      StoreApp(
        productsClient: previewProductsClient(
          role: 'admin',
          products: demoProducts.take(1).toList(),
          onProductSave: (fields) => saved = fields,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('خيارات المنتج'));
    await tap(tester, find.text('تعديل'));
    expect(find.text('إيقاف البيع لا يغيّر المخزون'), findsOneWidget);
    await tap(tester, find.byType(Switch));
    await tap(tester, find.text('حفظ التغييرات'));
    expect(saved?['available_for_sale'], isFalse);
    expect(saved?['stock'], 24);
    expect(saved?['expected_stock'], 24);
    expect(find.text('غير متوفر للبيع'), findsOneWidget);

    for (final confirm in [false, true]) {
      await tap(tester, find.byTooltip('خيارات المنتج'));
      await tap(tester, find.text('حذف'));
      expect(find.text('حذف المنتج؟'), findsOneWidget);
      await tap(tester, find.text(confirm ? 'حذف' : 'إلغاء'));
      expect(find.text('قميص قطني'), confirm ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('empty storefront switches between Arabic RTL and English LTR', (
    tester,
  ) async {
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(products: [])),
    );
    await tester.pumpAndSettle();

    final arabic = find.text('لا توجد منتجات بعد');
    expect(Directionality.of(tester.element(arabic)), TextDirection.rtl);
    await tap(tester, find.text('English'));
    final english = find.text('No products yet');
    expect(Directionality.of(tester.element(english)), TextDirection.ltr);
    await tap(tester, find.text('العربية'));
    expect(Directionality.of(tester.element(arabic)), TextDirection.rtl);
  });

  testWidgets('cart opens and returns to the storefront in both languages', (
    tester,
  ) async {
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(products: [])),
    );
    await tester.pumpAndSettle();

    for (final (cart, emptyCart, store, emptyStore, direction) in [
      (
        'السلة',
        'سلتك فارغة',
        'المتجر',
        'لا توجد منتجات بعد',
        TextDirection.rtl,
      ),
      (
        'Cart',
        'Your cart is empty',
        'Store',
        'No products yet',
        TextDirection.ltr,
      ),
    ]) {
      await tap(tester, find.byTooltip(cart));
      expect(
        Directionality.of(tester.element(find.text(emptyCart))),
        direction,
      );
      expect(find.text(emptyStore), findsNothing);

      await tap(tester, find.byTooltip(store));
      expect(find.text(emptyStore), findsOneWidget);
      expect(find.text(emptyCart), findsNothing);
      if (direction == TextDirection.rtl) {
        await tap(tester, find.text('English'));
      }
    }
  });

  for (final arabic in [false, true]) {
    testWidgets(
      'mobile filters apply and clear in ${arabic ? 'Arabic' : 'English'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 700);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetViewInsets);
        previewRoute(tester, '/preview/store');
        await tester.pumpWidget(
          StoreApp(productsClient: previewProductsClient()),
        );
        await tester.pumpAndSettle();
        if (!arabic) await tap(tester, find.text('English'));

        final open = find.byTooltip(
          arabic ? 'تصفية المنتجات' : 'Filter products',
        );
        final apply = find.text(arabic ? 'تطبيق الفلاتر' : 'Apply filters');
        final clear = find.text(arabic ? 'مسح الفلاتر' : 'Clear filters');
        await tap(tester, open);
        final prices = find.byType(TextFormField);
        final min = prices.first;
        final max = prices.last;
        expect(
          Directionality.of(tester.element(min)),
          arabic ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(tester.getCenter(min).dx < tester.getCenter(max).dx, !arabic);

        await tester.enterText(min, '١٢٠');
        await tester.enterText(max, '100');
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        await tester.ensureVisible(apply);
        expect(tester.getBottomRight(apply).dy, lessThanOrEqualTo(420));
        await tap(tester, apply);
        expect(
          find.text(arabic ? 'أقل من الحد الأدنى' : 'Below minimum'),
          findsOneWidget,
        );

        await tester.ensureVisible(max);
        await tester.enterText(max, '');
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await tester.ensureVisible(apply);
        await tap(tester, apply);
        final cotton = find.text(arabic ? 'قميص قطني' : 'Cotton shirt');
        expect(cotton, findsNothing);

        await tap(tester, open);
        expect(tester.widget<TextFormField>(min).controller!.text, '120');
        await tap(tester, clear);
        expect(cotton, findsOneWidget);
      },
    );
  }

  testWidgets('only confirming payment simulation submits an unpaid order', (
    tester,
  ) async {
    final orders = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(onOrder: orders.add)),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('English'));
    await tap(tester, find.text('Jeans'));
    await tap(tester, find.text('Add to Cart'));
    expect(find.text('Jeans'), findsOneWidget);
    await tap(tester, find.byTooltip('Store'));
    await tap(tester, find.byTooltip('Add Jeans to cart'));
    await tap(tester, find.byTooltip('Cart'));
    await tap(tester, find.text('Checkout'));
    await tap(tester, find.text('Choose delivery location'));
    expect(find.text('Delivery location'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    await tester.enterText(find.byType(TextField).at(0), 'Test customer');
    await tester.enterText(find.byType(TextField).at(1), '0591234567');
    await tester.enterText(find.byType(TextField).at(2), 'Test address');
    await tap(tester, find.text('Try Payment'));
    expect(find.text('Payment Simulation'), findsOneWidget);
    expect(find.text('₪240'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(orders, isEmpty);
    final button = find.text('Confirm order');
    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(orders, hasLength(1));
    expect(orders.single['items'], [
      {'product_id': 2, 'quantity': 2, 'price_minor': 12000},
    ]);
    expect(find.text('Order #1 saved · Unpaid'), findsOneWidget);
    await tap(tester, find.text('Back to cart'));
    expect(find.text('Your cart is empty'), findsOneWidget);
    await tap(tester, find.byTooltip('Store'));
    expect(find.text('Cotton shirt'), findsOneWidget);
  });

  testWidgets(
    'mobile basket button adds only the chosen product in both languages',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 585));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        StoreApp(productsClient: previewProductsClient()),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getCenter(find.text('قميص قطني')).dx,
        greaterThan(tester.getCenter(find.text('بنطال جينز')).dx),
      );
      await tap(tester, find.byTooltip('أضف بنطال جينز للسلة'));
      expect(find.text('تفاصيل المنتج'), findsNothing);
      await tap(tester, find.byTooltip('السلة'));
      expect(find.text('بنطال جينز'), findsOneWidget);
      expect(find.text('قميص قطني'), findsNothing);

      await tap(tester, find.text('English'));
      await tap(tester, find.byTooltip('Store'));
      expect(
        tester.getCenter(find.text('Cotton shirt')).dx,
        lessThan(tester.getCenter(find.text('Jeans')).dx),
      );
      final backpack = find.byTooltip('Add Backpack to cart');
      await Scrollable.ensureVisible(tester.element(backpack), alignment: 0.5);
      await tester.pumpAndSettle();
      await tap(tester, backpack);
      expect(find.text('Product Details'), findsNothing);
      await tap(tester, find.byTooltip('Cart'));
      expect(find.text('Jeans'), findsOneWidget);
      expect(find.text('Backpack'), findsOneWidget);
      expect(find.text('Cotton shirt'), findsNothing);
    },
  );

  testWidgets('checkout keeps manual entry available without a Maps key', (
    tester,
  ) async {
    previewRoute(tester, '/preview/checkout');
    await tester.pumpWidget(StoreApp(productsClient: previewProductsClient()));
    await tester.pumpAndSettle();

    final arabicButton = find.text('حدّد موقع التوصيل');
    expect(Directionality.of(tester.element(arabicButton)), TextDirection.rtl);
    await tap(tester, find.text('English'));
    final mapButton = find.text('Choose delivery location');
    expect(Directionality.of(tester.element(mapButton)), TextDirection.ltr);

    final fields = {
      'Name': 'Demo customer',
      'Phone number': '0591234567',
      'Manual delivery address': 'Building 5, floor 2, Hebron',
    };
    for (final entry in fields.entries) {
      final field = find.widgetWithText(TextField, entry.key);
      await tester.ensureVisible(field);
      await tester.enterText(field, entry.value);
    }
    await tester.ensureVisible(mapButton);
    await tester.pumpAndSettle();
    await tap(tester, mapButton);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('OpenStreetMap contributors'), findsOneWidget);
    expect(
      find.widgetWithText(TextField, 'Search city or address'),
      findsOneWidget,
    );
    await tap(tester, find.byTooltip('Enter address manually'));
    final addressField = find.widgetWithText(TextField, 'Delivery address');
    await tester.enterText(addressField, 'An unconfirmed address');
    await tap(tester, find.byType(BackButton));
    expect(find.text('Checkout'), findsOneWidget);
    final checkoutFields = tester.widgetList<TextField>(find.byType(TextField));
    expect(
      checkoutFields.map((field) => field.controller!.text),
      fields.values,
    );
    expect(find.text('Building 5, floor 2, Hebron'), findsOneWidget);
    await tap(tester, find.text('Try Payment'));
    expect(find.text('Payment Simulation'), findsOneWidget);
  });

  testWidgets('the old management route follows customer login and logout', (
    tester,
  ) async {
    previewRoute(tester, '/preview/product-management');
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(role: null)),
    );
    await tester.pumpAndSettle();

    final arabicLogin = find.text('تسجيل الدخول').first;
    expect(Directionality.of(tester.element(arabicLogin)), TextDirection.rtl);
    await tap(tester, find.text('English'));
    final signIn = find.widgetWithText(FilledButton, 'Sign in');
    expect(Directionality.of(tester.element(signIn)), TextDirection.ltr);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'tester@example.test',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'test password',
    );
    await tap(tester, signIn);
    expect(find.text('Cotton shirt'), findsOneWidget);
    expect(find.text('Product Management'), findsNothing);

    final navigation = Navigator.of(tester.element(find.text('Cotton shirt')));
    navigation.pushNamed('/preview/product-management');
    await tester.pumpAndSettle();
    expect(find.text('Cotton shirt'), findsOneWidget);
    expect(find.text('Add Product'), findsNothing);
    await tap(tester, find.byTooltip('Add Cotton shirt to cart'));
    await tap(tester, find.byTooltip('Sign out'));
    expect(signIn, findsOneWidget);
    expect(find.text('Cotton shirt'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'tester@example.test',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'test password',
    );
    await tap(tester, signIn);
    await tap(tester, find.byTooltip('Cart'));
    expect(find.text('Cotton shirt'), findsOneWidget);
    expect(find.textContaining('Quantity: 1'), findsOneWidget);
  });

  testWidgets('Arabic sign-in stays usable above the keyboard', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(role: null)),
    );
    await tester.pumpAndSettle();

    final password = find.widgetWithText(TextFormField, 'كلمة المرور');
    final editor = find.descendant(
      of: password,
      matching: find.byType(EditableText),
    );
    final showPassword = find.byTooltip('إظهار كلمة المرور');
    expect(
      tester.getCenter(find.byIcon(Icons.lock_outline_rounded)).dx,
      greaterThan(tester.getCenter(showPassword).dx),
    );
    expect(tester.widget<EditableText>(editor).obscureText, isTrue);
    await tap(tester, showPassword);
    expect(tester.widget<EditableText>(editor).obscureText, isFalse);

    await tester.showKeyboard(password);
    tester.view.viewInsets = const FakeViewPadding(bottom: 270);
    await tester.pumpAndSettle();

    final signIn = find.widgetWithText(FilledButton, 'تسجيل الدخول');
    await tester.ensureVisible(signIn);
    expect(tester.getBottomRight(signIn).dy, lessThanOrEqualTo(370));
    await tap(tester, signIn);
    expect(find.text('أدخل بريدًا إلكترونيًا صالحًا'), findsOneWidget);
    expect(find.text('أدخل كلمة المرور'), findsOneWidget);
  });

  for (final role in ['customer', 'admin']) {
    testWidgets('home opens sign-in and routes a signed-in $role', (
      tester,
    ) async {
      await tester.pumpWidget(
        StoreApp(
          productsClient: previewProductsClient(role: null, loginRole: role),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('English'));

      expect(find.text('Register'), findsNothing);
      expect(find.text('Create account'), findsNothing);
      expect(find.byType(TextFormField), findsNWidgets(2));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'tester@example.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'test password',
      );
      await tap(tester, find.widgetWithText(FilledButton, 'Sign in'));
      expect(
        find.text('Product Management'),
        role == 'admin' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Add Product'),
        role == 'admin' ? findsOneWidget : findsNothing,
      );
      expect(find.text('Cotton shirt'), findsOneWidget);
    });
  }

  test('prices use integer minor units and accept Arabic digits', () {
    expect(parsePrice('١٢٫٣٤'), 1234);
    expect(parsePrice('۱۲.۳'), 1230);
    expect(parsePrice('12.345'), isNull);
    expect(parsePrice('0'), isNull);
    expect(money(1234), '₪ 12.34');
  });
}
