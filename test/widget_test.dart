import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oline_shop/app/store_app.dart';
import 'package:oline_shop/features/account/account_settings.dart';
import 'package:oline_shop/features/catalog/product_options.dart';
import 'package:oline_shop/features/catalog/products_api.dart';
import 'package:oline_shop/features/catalog/shop_preview.dart';
import 'package:oline_shop/shared/theme/shop_theme.dart';
import 'package:oline_shop/shared/utils/price_input.dart';
import 'package:oline_shop/shared/widgets/preview_ui.dart';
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
  int Function(Map<String, dynamic>)? onRegister,
  void Function(Map<String, dynamic>)? onOrder,
  VoidCallback? onCancelOrder,
  void Function(Map<String, dynamic>)? onProductSave,
  void Function(Map<String, dynamic>)? onAvailability,
  bool withOrder = false,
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
        'description_ar': product.descriptionAr,
        'description_en': product.descriptionEn,
        'price_minor': product.price,
        'stock': product.stock,
        'category': product.category,
        'available_for_sale': product.availableForSale,
        'options': {
          'gallery': product.options.gallery
              .map(ProductsApi.encodePhoto)
              .toList(),
          'colors': product.options.colors
              .map(ProductsApi.encodeColor)
              .toList(),
          'sizes': product.options.sizes,
        },
      },
  ];
  final categories = [
    {'id': 'clothing', 'ar': 'ملابس', 'en': 'Clothing'},
    {'id': 'shoes', 'ar': 'أحذية', 'en': 'Shoes'},
    {'id': 'accessories', 'ar': 'إكسسوارات', 'en': 'Accessories'},
  ];
  final savedOrders = <Map<String, dynamic>>[];
  Map<String, dynamic> orderRow() => {
    'id': 1,
    'status': 'new',
    'payment_status': 'simulated_paid',
    'created_at': '2026-11-27T10:00:00',
    'delivery_name': 'Test customer',
    'delivery_phone': '0591234567',
    'delivery_address': 'Test address',
    'total_minor': 24000,
    'items': [
      {'ar': 'بنطال جينز', 'en': 'Jeans', 'quantity': 2, 'price_minor': 12000},
    ],
  };
  if (withOrder) savedOrders.add(orderRow());
  return MockClient((request) async {
    const headers = {'content-type': 'application/json; charset=utf-8'};
    switch (request.url.path) {
      case '/orders':
        expect(sessionRole, 'customer');
        if (request.method == 'GET') {
          return http.Response(jsonEncode(savedOrders), 200, headers: headers);
        }
        expect(request.method, 'POST');
        onOrder!(jsonDecode(request.body) as Map<String, dynamic>);
        savedOrders.add(orderRow());
        return http.Response(
          '{"id":1,"payment_status":"simulated_paid"}',
          200,
          headers: headers,
        );
      case '/admin/orders':
        expect(sessionRole, 'admin');
        expect(request.method, 'GET');
        return http.Response(jsonEncode(savedOrders), 200, headers: headers);
      case '/orders/1/cancel':
        expect(sessionRole, 'customer');
        expect(request.method, 'PATCH');
        onCancelOrder?.call();
        savedOrders.single['status'] = 'cancelled';
        return http.Response('', 204);
      case '/admin/orders/1':
        expect(sessionRole, 'admin');
        expect(request.method, 'PATCH');
        savedOrders.single['status'] =
            (jsonDecode(request.body) as Map)['status'];
        return http.Response('', 204);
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
      case '/auth/register':
        expect(request.method, 'POST');
        final status = onRegister!(
          jsonDecode(request.body) as Map<String, dynamic>,
        );
        if (status == 201) sessionRole = 'customer';
        return http.Response('{}', status);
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
    if (request.method == 'PATCH' &&
        request.url.path.endsWith('/availability')) {
      expect(sessionRole, 'admin');
      final id = int.parse(request.url.pathSegments[1]);
      final update = jsonDecode(request.body) as Map<String, dynamic>;
      onAvailability?.call(update);
      rows.singleWhere((row) => row['id'] == id)['available_for_sale'] =
          update['available_for_sale'];
      return http.Response('', 204);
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
    final row = {
      if (!creating) ...rows.firstWhere((row) => row['id'] == id),
      ...jsonDecode(request.body) as Map<String, dynamic>,
      'id': id,
    };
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

// The SDK finder does not recognize standalone Material tooltips that exclude semantics.
Finder findTooltip(String message) => find.byWidgetPredicate(
  (widget) =>
      widget is Tooltip &&
      (widget.message ?? widget.richMessage?.toPlainText()) == message,
  description: 'tooltip "$message"',
);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('customer signup validates, handles duplicates and signs in', (
    tester,
  ) async {
    final requests = <Map<String, dynamic>>[];
    final client = previewProductsClient(
      role: null,
      onRegister: (body) {
        requests.add(body);
        return requests.length == 1 ? 409 : 201;
      },
    );
    addTearDown(client.close);
    await tester.pumpWidget(StoreApp(productsClient: client));
    await tester.pumpAndSettle();
    await tap(tester, find.text('ليس لديك حساب؟ أنشئ حسابًا'));
    await tap(tester, find.text('EN'));
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(5));
    const values = [
      'Sam',
      '0123',
      'tester@example.test',
      'my password 123',
      'wrong',
    ];
    for (var i = 0; i < values.length; i++) {
      await tester.enterText(fields.at(i), values[i]);
    }
    final submit = find.widgetWithText(FilledButton, 'Create account');
    await tap(tester, submit);
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(requests, isEmpty);
    await tester.enterText(fields.last, values[3]);
    await tap(tester, submit);
    expect(find.textContaining('already registered'), findsOneWidget);
    expect(requests.single, {
      'full_name': values[0],
      'phone': values[1],
      'email': values[2],
      'password': values[3],
      'confirm_password': values[3],
    });
    await tap(tester, submit);
    expect(requests, hasLength(2));
    expect(submit, findsNothing);
    expect(find.text('Sign In'), findsNothing);
  });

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
        await tap(tester, findTooltip('إعدادات الحساب'));
        final title = find.text('حسابي').first;
        expect(Directionality.of(tester.element(title)), TextDirection.rtl);
        await tap(tester, find.text('EN'));
        expect(
          Directionality.of(tester.element(find.text('My account'))),
          TextDirection.ltr,
        );
      }

      final avatar = find.byType(ProfileAvatar);
      await openSettings();
      expect(tester.widget<ProfileAvatar>(avatar).photo, isNull);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('profile-email')),
                matching: find.byType(TextField),
              ),
            )
            .readOnly,
        isTrue,
      );
      await tester.enterText(
        find.byKey(const ValueKey('profile-name')),
        'Updated Name',
      );
      await tester.enterText(
        find.byKey(const ValueKey('profile-phone')),
        '+970 555 123',
      );
      await tester.runAsync(() async {
        await tester.tap(findTooltip('Change Photo'));
        for (var attempt = 0; attempt < 100; attempt++) {
          await tester.pump();
          if (tester.widget<ProfileAvatar>(avatar).photo != null) return;
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
      await tap(tester, find.text('Save Changes'));
      expect(find.text('Changes saved'), findsOneWidget);
      await tap(tester, findTooltip(role == 'admin' ? 'Products' : 'Store'));
      expect(findTooltip('Account Settings'), findsOneWidget);
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
      expect(
        find.text(role == 'admin' ? 'Product Management' : 'Store'),
        findsWidgets,
      );
      if (role == 'customer') expect(findTooltip('Cart'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(StoreApp(productsClient: client));
      await tester.pumpAndSettle();
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
      await openSettings();
      expect(find.text('Updated Name'), findsOneWidget);
      expect(find.text('+970 555 123'), findsOneWidget);
      expect(tester.widget<ProfileAvatar>(avatar).photo, bytes);
      final signOut = find.widgetWithText(OutlinedButton, 'Sign out');
      await tester.ensureVisible(signOut);
      await tap(tester, signOut);
      expect(find.widgetWithText(FilledButton, 'Sign In'), findsOneWidget);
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
    expect(
      tester.widget<Text>(heading).style?.fontSize,
      ShopFontSize.pageTitle,
    );
    expect(Directionality.of(tester.element(heading)), TextDirection.rtl);
    await tap(tester, find.text('EN'));
    expect(
      Directionality.of(tester.element(find.text('Product Management'))),
      TextDirection.ltr,
    );
    expect(find.text('Cotton shirt'), findsOneWidget);
    final search = find.widgetWithText(TextField, 'Search products');
    await tester.enterText(search, 'جِينْز');
    await tester.pumpAndSettle();
    expect(find.text('Cotton shirt'), findsNothing);
    expect(find.widgetWithText(Card, 'Jeans'), findsOneWidget);
    await tap(tester, findTooltip('Clear search'));
    expect(findTooltip('Order Management'), findsOneWidget);
    expect(findTooltip('Store preview'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpAndSettle();
    final managementFooter = tester.widget<ShopFooter>(find.byType(ShopFooter));
    await tap(tester, find.text('Add Product'));
    final editorFooter = tester.widget<ShopFooter>(find.byType(ShopFooter));
    expect(editorFooter.flush, managementFooter.flush);
    expect(editorFooter.inPanel, managementFooter.inPanel);
    expect(
      editorFooter.children.map((item) => (item.icon as Icon).icon),
      managementFooter.children.map((item) => (item.icon as Icon).icon),
    );
    expect(
      editorFooter.children.singleWhere((item) => item.selected).label,
      'Products',
    );
    expect(
      tester.widget<Text>(find.text('Add product').first).style?.fontSize,
      ShopFontSize.pageTitle,
    );
    expect(find.widgetWithText(TextFormField, 'Product name'), findsOneWidget);
    expect(find.text('Product information'), findsOneWidget);
    expect(find.text('Photos & options'), findsOneWidget);
    expect(find.text('Arabic name'), findsNothing);
    final price = find.widgetWithText(TextFormField, 'Price');
    final stock = find.widgetWithText(TextFormField, 'Stock');
    expect(tester.getTopLeft(price).dy, tester.getTopLeft(stock).dy);
    expect(tester.getCenter(price).dx, lessThan(tester.getCenter(stock).dx));
    await tap(tester, find.text('عربي'));
    expect(find.text('معلومات المنتج'), findsOneWidget);
    await tap(tester, find.text('EN'));
    expect(findTooltip('Order Management'), findsOneWidget);
    await tap(tester, findTooltip('Products'));
    await tap(tester, findTooltip('Product options').first);
    await tap(tester, find.text('Edit'));
    expect(find.text('Edit Product'), findsOneWidget);
    expect(find.text('Cotton shirt'), findsOneWidget);
  });

  testWidgets(
    'customer preview shows products added and edited in management',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final photos = Directory.systemTemp.createTempSync(
        'shop-product-photos-',
      );
      addTearDown(() => photos.deleteSync(recursive: true));
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPY'
        '6JIJAAMIAV/f/KW/AAAAAElFTkSuQmCC',
      );
      String photo(String name) => (File(
        '${photos.path}${Platform.pathSeparator}$name',
      )..writeAsBytesSync(png)).path;
      final front = photo('front.png');
      final detail = photo('detail.png');
      final stone = photo('stone.png');
      final ivory = photo('ivory.png');
      var colorPhoto = 0;
      const selector = MethodChannel('plugins.flutter.io/file_selector');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(selector, (call) async {
        expect(call.method, 'openFile');
        return (call.arguments as Map)['multiple'] == true
            ? [front, detail]
            : [colorPhoto++ == 0 ? stone : ivory];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(selector, null));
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
      await enter('Product name', 'Linen scarf');
      await enter('Enter the Arabic description', 'وشاح خفيف من الكتان');
      await enter('Enter the English description', 'A lightweight linen scarf');
      await enter('Price', '64.25');
      await enter('Stock', '5');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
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

      Future<void> pick(Finder button, Finder added, {int count = 1}) async {
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(button);
          for (var attempt = 0; attempt < 100; attempt++) {
            await tester.pump();
            if (added.evaluate().length == count) return;
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        expect(added, findsNWidgets(count));
      }

      await pick(
        find.text('Add product photos'),
        findTooltip('Remove detail.png'),
      );
      expect(findTooltip('Remove front.png'), findsOneWidget);
      await tap(tester, find.text('Add color'));
      await tap(tester, find.text('Add another color'));
      final arColorFields = find.widgetWithText(
        TextFormField,
        'Arabic color name',
      );
      final colorFields = find.widgetWithText(
        TextFormField,
        'English color name',
      );
      await tester.enterText(arColorFields.first, 'حجري');
      await tester.enterText(arColorFields.last, 'عاجي');
      await tester.enterText(colorFields.first, 'Stone');
      await tester.enterText(colorFields.last, 'Ivory');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final changeColorPhoto = find.text('Change color photo');
      final chooseColorPhoto = find.text('Choose color photo');
      await pick(chooseColorPhoto.first, changeColorPhoto);
      await pick(chooseColorPhoto, changeColorPhoto, count: 2);
      await tap(tester, find.text('Add sizes'));
      final sizeInput = find.widgetWithText(TextField, 'Example: S, M, L');
      await tester.ensureVisible(sizeInput);
      await tester.enterText(sizeInput, 'S, M، L, M');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Add sizes'));
      await tap(tester, find.widgetWithText(FilledButton, 'Add product'));

      Future<void> verifyPreview(String name, String price) async {
        Navigator.of(tester.element(find.text('Product Management')))
            .pushNamed('/preview/store');
        await tester.pumpAndSettle();
        await tap(tester, findTooltip('Filter products'));
        await tap(tester, find.byType(DropdownButtonFormField<String>));
        await tap(tester, find.text('Scarves').last);
        await tap(tester, find.text('Apply filters'));
        expect(find.text(name), findsOneWidget);
        expect(find.text(price), findsOneWidget);
        expect(find.text('Cotton shirt'), findsNothing);
        expect(findTooltip('Cart'), findsNothing);
        expect(findTooltip('Store preview'), findsOneWidget);
        expect(findTooltip('Add $name to cart'), findsNothing);
        await tap(tester, find.text(name));
        expect(find.text('Product Details'), findsOneWidget);
        expect(findTooltip('Photo 2'), findsOneWidget);
        expect(find.text('Stone'), findsOneWidget);
        expect(find.text('Ivory'), findsOneWidget);
        expect(find.text('A lightweight linen scarf'), findsOneWidget);
        await tap(tester, find.text('عربي'));
        expect(find.text('وشاح خفيف من الكتان'), findsOneWidget);
        expect(find.text('حجري'), findsOneWidget);
        expect(find.text('عاجي'), findsOneWidget);
        await tap(tester, find.text('EN'));
        for (final size in ['S', 'M', 'L']) {
          expect(find.widgetWithText(ChoiceChip, size), findsOneWidget);
        }
        expect(find.text('Add to Cart'), findsNothing);
        expect(findTooltip('Products'), findsOneWidget);
        await tap(tester, find.byType(BackButton));
        await tap(tester, find.byType(BackButton));
      }

      await verifyPreview('Linen scarf', '₪64.25');
      final productRow = find.widgetWithText(Card, 'Linen scarf');
      await tester.scrollUntilVisible(
        productRow,
        220,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: productRow,
          matching: findTooltip('Product options'),
        ),
      );
      await tap(tester, find.text('Edit'));
      await enter('Product name', 'Silk scarf');
      await enter('Price', '75.50');
      await tap(tester, find.text('Save Changes'));
      await verifyPreview('Silk scarf', '₪75.50');

      Navigator.of(tester.element(find.text('Product Management'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Product Management'), findsOneWidget);
    },
  );

  testWidgets('admin links to shopping routes open product management', (
    tester,
  ) async {
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(role: 'admin')),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('EN'));
    final heading = find.text('Product Management');
    final navigator = Navigator.of(tester.element(heading));

    for (final route in ['/preview/cart', '/preview/checkout', '/checkout']) {
      navigator.pushNamed(route);
      await tester.pumpAndSettle();
      expect(heading, findsOneWidget);
      expect(findTooltip('Cart'), findsNothing);
      navigator.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('sale status retains stock and deletion requires confirmation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Map<String, dynamic>? saved;
    final availability = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      StoreApp(
        productsClient: previewProductsClient(
          role: 'admin',
          products: demoProducts.take(1).toList(),
          onProductSave: (fields) => saved = fields,
          onAvailability: availability.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byType(Switch));
    expect(find.text('غير متوفر للبيع'), findsOneWidget);
    await tap(tester, find.byType(Switch));
    expect(availability, [
      {'available_for_sale': false},
      {'available_for_sale': true},
    ]);
    expect(find.text('المخزون 24'), findsOneWidget);
    await tap(tester, findTooltip('خيارات المنتج'));
    await tap(tester, find.text('تعديل'));
    expect(find.text('إيقاف البيع لا يغيّر المخزون'), findsOneWidget);
    await tap(tester, find.byType(Switch));
    await tap(tester, find.text('حفظ التغييرات'));
    expect(saved?['available_for_sale'], isFalse);
    expect(saved?['stock'], 24);
    expect(saved?['expected_stock'], 24);
    expect(find.text('غير متوفر للبيع'), findsOneWidget);

    for (final confirm in [false, true]) {
      await tap(tester, findTooltip('خيارات المنتج'));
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
    await tap(tester, find.text('EN'));
    final english = find.text('No products yet');
    expect(Directionality.of(tester.element(english)), TextDirection.ltr);
    await tap(tester, find.text('عربي'));
    expect(Directionality.of(tester.element(arabic)), TextDirection.rtl);
  });

  testWidgets('cart opens and returns to the storefront in both languages', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 585));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(products: [])),
    );
    await tester.pumpAndSettle();

    for (final (cart, emptyCart, browse, emptyStore, direction) in [
      (
        'السلة',
        'سلتك فارغة',
        'تصفّح المتجر',
        'لا توجد منتجات بعد',
        TextDirection.rtl,
      ),
      (
        'Cart',
        'Your cart is empty',
        'Browse store',
        'No products yet',
        TextDirection.ltr,
      ),
    ]) {
      await tap(tester, findTooltip(cart));
      expect(
        Directionality.of(tester.element(find.text(emptyCart))),
        direction,
      );
      expect(find.text(emptyStore), findsNothing);

      await tap(tester, find.text(browse));
      expect(find.text(emptyStore), findsOneWidget);
      expect(find.text(emptyCart), findsNothing);
      if (direction == TextDirection.rtl) {
        await tap(tester, find.text('EN'));
      }
    }
  });

  testWidgets('resizing fills the viewport and reflows the product grid', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(StoreApp(productsClient: previewProductsClient()));
    await tester.pumpAndSettle();
    await tap(tester, find.text('EN'));

    final first = find.text('Backpack');
    final third = find.text('Jeans');
    final footer = find.byType(ShopFooter);
    expect(
      tester.getTopLeft(third).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
    expect(tester.getSize(footer).width, 390);

    await tap(tester, find.byKey(const ValueKey('store-category-shoes')));
    expect(find.text('Sneakers'), findsOneWidget);
    expect(first, findsNothing);
    await tap(tester, find.byKey(const ValueKey('store-category-all')));
    expect(first, findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(1280, 800));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(third).dy, tester.getTopLeft(first).dy);
    expect(tester.getSize(footer).width, greaterThan(1200));

    await tap(tester, findTooltip('Cart'));
    expect(find.text('Your cart is empty'), findsOneWidget);
    expect(tester.getSize(footer).width, greaterThan(1200));
    await tester.binding.setSurfaceSize(const Size(390, 740));
    await tester.pumpAndSettle();
    expect(tester.getSize(footer).width, greaterThan(350));
    expect(tester.getSize(footer).width, lessThan(390));
  });

  testWidgets(
    'product color changes the photo and saves separate size choices',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPY'
        '6JIJAAMIAV/f/KW/AAAAAElFTkSuQmCC',
      );
      final product = PreviewProduct(
        'تيشيرت',
        'Cotton tee',
        '',
        7900,
        4,
        'clothing',
        options: ProductOptions(
          gallery: [
            ProductPhoto('front.png', png),
            ProductPhoto('detail.png', png),
          ],
          colors: [
            ProductColor(
              'black-key',
              ProductPhoto('black.png', png),
              ar: 'أسود',
              en: 'Black',
            ),
            ProductColor(
              'ivory-key',
              ProductPhoto('ivory.png', png),
              ar: 'عاجي',
              en: 'Ivory',
            ),
          ],
          sizes: ['M', 'L'],
        ),
      );
      final client = previewProductsClient(products: [product]);
      addTearDown(client.close);
      await tester.pumpWidget(StoreApp(productsClient: client));
      await tester.pumpAndSettle();
      await tap(tester, find.text('EN'));
      await tap(tester, findTooltip('Add Cotton tee to cart'));
      expect(findTooltip('Photo 2'), findsOneWidget);
      final initialPhoto = tester
          .widget<CatalogPhoto>(find.byType(CatalogPhoto).first)
          .bytes;
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Choose product options'),
                matching: find.byWidgetPredicate(
                  (widget) => widget is FilledButton,
                ),
              ),
            )
            .onPressed,
        isNull,
      );
      await tap(tester, find.text('Black'));
      expect(
        tester.widget<CatalogPhoto>(find.byType(CatalogPhoto).first).bytes,
        isNot(same(initialPhoto)),
      );
      await tap(tester, find.text('M'));
      await tap(tester, find.text('Add to Cart'));
      expect(find.textContaining('Black · M'), findsOneWidget);

      await tap(tester, findTooltip('Store'));
      await tap(tester, find.text('Cotton tee'));
      await tap(tester, find.text('Ivory'));
      await tap(tester, find.text('L'));
      await tap(tester, find.text('Add to Cart'));
      expect(find.textContaining('Black · M'), findsOneWidget);
      expect(find.textContaining('Ivory · L'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(StoreApp(productsClient: client));
      await tester.pumpAndSettle();
      await tap(tester, findTooltip('السلة'));
      expect(find.textContaining('أسود · M'), findsOneWidget);
      expect(find.textContaining('عاجي · L'), findsOneWidget);
    },
  );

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
        if (!arabic) await tap(tester, find.text('EN'));

        final open = findTooltip(arabic ? 'تصفية المنتجات' : 'Filter products');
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

  testWidgets(
    'customers can recover from search and adjust their cart in place',
    (tester) async {
      await tester.pumpWidget(
        StoreApp(productsClient: previewProductsClient()),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('EN'));
      final search = find.widgetWithText(TextField, 'Search products');
      await tester.enterText(search, 'قُمِيص');
      await tester.pumpAndSettle();
      expect(find.text('Cotton shirt'), findsOneWidget);
      expect(find.text('Jeans'), findsNothing);
      await tap(tester, findTooltip('Clear search'));
      expect(find.text('Jeans'), findsOneWidget);
      await tester.enterText(search, 'no such product');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Show all products'));
      final addShirt = findTooltip('Add Cotton shirt to cart');
      await tester.ensureVisible(addShirt);
      await tester.pumpAndSettle();
      await tap(tester, addShirt);
      expect(find.text('Cotton shirt added to cart'), findsOneWidget);
      await tap(tester, find.text('View cart'));
      final total = find.widgetWithText(ListTile, 'Cart total');
      expect(
        find.descendant(of: total, matching: find.text('₪95')),
        findsOneWidget,
      );
      await tap(tester, findTooltip('Increase quantity'));
      expect(
        find.descendant(of: total, matching: find.text('₪190')),
        findsOneWidget,
      );
      await tap(tester, findTooltip('Decrease quantity'));
      expect(
        find.descendant(of: total, matching: find.text('₪95')),
        findsOneWidget,
      );
      await tap(tester, findTooltip('Remove product'));
      expect(find.text('Your cart is empty'), findsOneWidget);
    },
  );

  testWidgets('only confirming the Visa simulation submits the order', (
    tester,
  ) async {
    final orders = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      StoreApp(productsClient: previewProductsClient(onOrder: orders.add)),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('EN'));
    await tap(tester, find.text('Jeans'));
    expect(findTooltip('Cart'), findsOneWidget);
    await tap(tester, find.text('Add to Cart'));
    expect(find.text('Jeans'), findsOneWidget);
    await tap(tester, findTooltip('Store'));
    await tap(tester, findTooltip('Add Jeans to cart'));
    await tap(tester, findTooltip('Cart'));
    await tap(tester, find.text('Checkout'));
    expect(findTooltip('Cart'), findsOneWidget);
    await tap(tester, find.text('Choose delivery location'));
    expect(find.text('Delivery location'), findsOneWidget);
    expect(findTooltip('Cart'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    final continueToVisa = find.text('Continue to Visa');
    await tester.ensureVisible(continueToVisa);
    await tester.pumpAndSettle();
    await tap(tester, continueToVisa);
    expect(find.text('Enter the recipient’s name.'), findsOneWidget);
    expect(find.text('Visa Payment'), findsNothing);
    await tester.enterText(find.byType(TextField).at(0), 'Test customer');
    await tester.enterText(find.byType(TextField).at(1), '0591234567');
    await tester.enterText(find.byType(TextField).at(2), 'Test address');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(continueToVisa);
    await tester.pumpAndSettle();
    await tap(tester, continueToVisa);
    expect(find.text('Visa Payment'), findsOneWidget);
    expect(find.text('VISA'), findsNothing);
    expect(findTooltip('Cart'), findsOneWidget);
    expect(find.text('₪240'), findsOneWidget);
    final cardFields = find.byType(TextField);
    expect(cardFields, findsNWidgets(4));
    expect(tester.widget<TextField>(cardFields.last).obscureText, isTrue);
    expect(orders, isEmpty);
    final button = find.text('Confirm simulated payment');
    await tap(tester, button);
    expect(find.text('Enter a 16-digit card number'), findsOneWidget);
    expect(orders, isEmpty);
    await tester.ensureVisible(cardFields.at(0));
    await tester.enterText(cardFields.at(0), 'Demo customer');
    await tester.ensureVisible(cardFields.at(1));
    await tester.enterText(cardFields.at(1), '1111111111111111');
    await tester.pump();
    expect(
      tester.widget<TextField>(cardFields.at(1)).controller!.text,
      '1111 1111 1111 1111',
    );
    await tester.ensureVisible(cardFields.at(2));
    await tester.enterText(cardFields.at(2), '12/3');
    await tester.ensureVisible(cardFields.at(3));
    await tester.enterText(cardFields.at(3), '456');
    await tap(tester, button);
    expect(find.text('Enter MM/YY'), findsOneWidget);
    expect(orders, isEmpty);
    await tester.ensureVisible(cardFields.at(2));
    await tester.enterText(cardFields.at(2), '١١٣٩');
    expect(
      tester.widget<TextField>(cardFields.at(2)).controller!.text,
      '11/39',
    );
    expect(orders, isEmpty);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(orders, hasLength(1));
    expect(orders.single['payment_method'], 'visa_demo');
    expect(
      orders.single.keys,
      unorderedEquals([
        'request_key',
        'payment_method',
        'name',
        'phone',
        'address',
        'items',
      ]),
    );
    expect(orders.single['items'], [
      {'product_id': 2, 'quantity': 2, 'price_minor': 12000},
    ]);
    expect(find.text('Order #1 saved · Visa simulation'), findsOneWidget);
    expect(find.text('Back to cart'), findsOneWidget);
    await tap(tester, find.text('View my orders'));
    expect(find.text('Order #1'), findsOneWidget);
    await tap(tester, findTooltip('Cart'));
    expect(find.text('Your cart is empty'), findsOneWidget);
    await tap(tester, findTooltip('Store'));
    expect(find.text('Cotton shirt'), findsOneWidget);
    await tap(tester, findTooltip('My orders'));
    expect(find.text('New'), findsOneWidget);
    await tap(tester, find.text('Order #1'));
    expect(find.text('Jeans × 2'), findsOneWidget);
    expect(find.text('Visa simulation'), findsOneWidget);
  });

  testWidgets('customer confirms a cancellation from My orders', (
    tester,
  ) async {
    var cancellations = 0;
    await tester.pumpWidget(
      StoreApp(
        productsClient: previewProductsClient(
          withOrder: true,
          onCancelOrder: () => cancellations++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('EN'));
    await tap(tester, findTooltip('My orders'));
    await tap(tester, find.text('Order #1'));
    await tap(tester, find.text('Cancel order'));
    expect(find.text('Cancel this order?'), findsOneWidget);
    await tap(tester, find.text('Back'));
    expect(cancellations, 0);
    expect(find.text('New'), findsOneWidget);

    await tap(tester, find.text('Cancel order'));
    await tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel order'),
      ),
    );
    expect(cancellations, 1);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Cancel order'), findsNothing);
  });

  testWidgets('administrator updates fulfillment from order management', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(558, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      StoreApp(
        productsClient: previewProductsClient(role: 'admin', withOrder: true),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('EN'));
    await tap(tester, findTooltip('Order Management'));
    expect(
      tester.widget<Text>(find.text('Order Management')).style?.fontSize,
      ShopFontSize.pageTitle,
    );
    final footer = find.byType(ShopFooter);
    expect(tester.getSize(footer).width, greaterThan(480));
    expect(tester.getBottomLeft(footer).dy, greaterThan(790));
    expect(findTooltip('Cart'), findsNothing);
    await tap(tester, find.text('Order #1'));
    await tap(tester, find.text('Update status'));
    await tap(tester, find.text('Preparing'));
    expect(find.textContaining('· Preparing'), findsOneWidget);
    final orderCard = find.widgetWithText(Card, 'Order #1');
    expect(
      tester.widget<Card>(orderCard).color,
      Color.lerp(catalogSurface, const Color(0xffd4ead8), .55),
    );
    if (find.text('Update status').evaluate().isEmpty) {
      await tap(tester, find.text('Order #1'));
    }
    await tap(tester, find.text('Update status'));
    await tap(tester, find.text('Cancelled'));
    await tap(tester, find.text('Cancel order'));
    final colors = Theme.of(tester.element(orderCard)).colorScheme;
    expect(
      tester.widget<Card>(orderCard).color,
      Color.lerp(catalogSurface, colors.errorContainer, .55),
    );
    expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    await tap(tester, findTooltip('Store preview'));
    expect(findTooltip('Filter products'), findsOneWidget);
    expect(tester.getSize(footer).width, greaterThan(480));
    expect(tester.getBottomLeft(footer).dy, greaterThan(790));
    expect(findTooltip('Cart'), findsNothing);
    await tap(tester, findTooltip('Products'));
    expect(find.text('Product Management'), findsOneWidget);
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
        lessThan(tester.getCenter(find.text('بنطال جينز')).dx),
      );
      final addJeans = findTooltip('أضف بنطال جينز للسلة');
      await Scrollable.ensureVisible(tester.element(addJeans), alignment: 0.5);
      await tester.pumpAndSettle();
      await tap(tester, addJeans);
      expect(find.text('تفاصيل المنتج'), findsNothing);
      await tap(tester, findTooltip('السلة'));
      expect(find.text('بنطال جينز'), findsOneWidget);
      expect(find.text('قميص قطني'), findsNothing);

      await tap(tester, find.text('EN'));
      await tap(tester, findTooltip('Store'));
      expect(
        tester.getCenter(find.text('Cotton shirt')).dx,
        greaterThan(tester.getCenter(find.text('Jeans')).dx),
      );
      final backpack = findTooltip('Add Backpack to cart');
      await Scrollable.ensureVisible(tester.element(backpack), alignment: 0.5);
      await tester.pumpAndSettle();
      await tap(tester, backpack);
      expect(find.text('Product Details'), findsNothing);
      await tap(tester, findTooltip('Cart'));
      expect(find.text('Jeans'), findsOneWidget);
      expect(find.text('Backpack'), findsOneWidget);
      expect(find.text('Cotton shirt'), findsNothing);
    },
  );

  testWidgets('checkout keeps manual entry available without a Maps key', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    previewRoute(tester, '/preview/checkout');
    await tester.pumpWidget(StoreApp(productsClient: previewProductsClient()));
    await tester.pumpAndSettle();

    final arabicButton = find.text('حدّد موقع التوصيل');
    expect(Directionality.of(tester.element(arabicButton)), TextDirection.rtl);
    await tap(tester, find.text('EN'));
    final mapButton = find.text('Choose delivery location');
    expect(
      tester.widget<Text>(find.text('Checkout')).style?.fontSize,
      ShopFontSize.pageTitle,
    );
    expect(Directionality.of(tester.element(mapButton)), TextDirection.ltr);
    expect(find.widgetWithText(Card, 'Delivery details'), findsOneWidget);
    expect(find.widgetWithText(Card, 'Total'), findsOneWidget);

    final fields = {
      'checkout-name': 'Demo customer',
      'checkout-phone': '0591234567',
      'checkout-address': 'Building 5, floor 2, Hebron',
    };
    for (final entry in fields.entries) {
      final field = find.byKey(ValueKey(entry.key));
      await tester.ensureVisible(field);
      await tester.enterText(field, entry.value);
    }
    await tester.ensureVisible(mapButton);
    await tester.pumpAndSettle();
    await tap(tester, mapButton);
    expect(
      tester.widget<Text>(find.text('Delivery location')).style?.fontSize,
      ShopFontSize.pageTitle,
    );
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('OpenStreetMap contributors'), findsOneWidget);
    expect(
      find.widgetWithText(TextField, 'Search city or address'),
      findsOneWidget,
    );
    await tap(tester, findTooltip('Enter address manually'));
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
    await tap(tester, find.text('Continue to Visa'));
    expect(find.text('Visa Payment'), findsOneWidget);
    await tap(tester, findTooltip('Account'));
    expect(find.text('My account'), findsOneWidget);
    await tap(tester, findTooltip('Cart'));
    expect(find.text('Your cart is empty'), findsOneWidget);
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
    await tap(tester, find.text('EN'));
    final signIn = find.widgetWithText(FilledButton, 'Sign In');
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
    final addShirt = findTooltip('Add Cotton shirt to cart');
    await tester.ensureVisible(addShirt);
    await tester.pumpAndSettle();
    await tap(tester, addShirt);
    expect(find.text('Sign out'), findsNothing);
    expect(findTooltip('Sign out'), findsNothing);
    await tap(tester, findTooltip('Account'));
    expect(find.text('My account'), findsOneWidget);
    await tap(tester, findTooltip('Cart'));
    expect(find.textContaining('Quantity: 1'), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);
    await tap(tester, findTooltip('Account'));
    final signOut = find.widgetWithText(OutlinedButton, 'Sign out');
    await tester.ensureVisible(signOut);
    await tap(tester, signOut);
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
    await tap(tester, findTooltip('Cart'));
    expect(find.text('Cotton shirt'), findsOneWidget);
    expect(find.textContaining('Quantity: 1'), findsOneWidget);
  });

  testWidgets('sign-in stays centered and bounded across screen sizes', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = previewProductsClient(role: null);
    addTearDown(client.close);
    await tester.pumpWidget(StoreApp(productsClient: client));
    await tester.pumpAndSettle();
    await tap(tester, find.text('EN'));
    for (final size in const [
      Size(375, 812),
      Size(768, 1024),
      Size(1440, 900),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Sign In');
      expect(tester.getCenter(button).dx, closeTo(size.width / 2, 1));
      expect(tester.getSize(button).width, lessThanOrEqualTo(490));
      expect(
        tester.getCenter(find.text('Welcome Back')).dx,
        closeTo(size.width / 2, 1),
      );
      expect(
        tester.getCenter(find.byIcon(Icons.language_rounded)).dx,
        greaterThan(size.width / 2),
      );
      expect(tester.takeException(), isNull);
    }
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
    final showPassword = findTooltip('إظهار كلمة المرور');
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
      await tap(tester, find.text('EN'));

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
      await tap(tester, find.widgetWithText(FilledButton, 'Sign In'));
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
    expect(priceLabel(1234), '₪12.34');
  });
}
