import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;

import '../core/network/session_client.dart'
    if (dart.library.js_interop) '../core/network/session_client_web.dart';
import '../features/account/account_settings.dart';
import '../features/admin/preview_admin.dart';
import '../features/auth/auth_api.dart';
import '../features/auth/sign_in_page.dart';
import '../features/cart/cart_state.dart';
import '../features/catalog/products_api.dart';
import '../features/catalog/products_page.dart';
import '../features/catalog/shop_preview.dart';
import '../features/checkout/checkout_preview.dart';
import '../features/orders/order_history.dart';
import '../shared/theme/shop_theme.dart';
import '../shared/widgets/preview_ui.dart';

class StoreApp extends StatefulWidget {
  const StoreApp({super.key, this.productsClient});

  final http.Client? productsClient;

  @override
  State<StoreApp> createState() => _StoreAppState();
}

class _StoreAppState extends State<StoreApp> {
  static const adminOrdersRoute = '/preview/admin-orders';
  static const adminAccountRoute = '/preview/admin-account';
  static const customerOrdersRoute = '/preview/orders';
  static const storePreviewRoute = '/preview/store';

  Locale locale = const Locale('ar');
  late final client = widget.productsClient ?? createSessionClient();
  late final productsApi = ProductsApi(client);
  late final authApi = AuthApi(client);
  GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  ShopUser? user;
  final profilePhoto = ValueNotifier<Uint8List?>(null);
  CustomerCart? customerCart;
  int adminCatalogRevision = 0;
  bool useHomeRoute = false;
  bool restoring = true;
  bool restoreFailed = false;
  bool signingOut = false;

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      await setSession(await authApi.currentUser());
    } catch (_) {
      if (mounted) {
        setState(() {
          restoring = false;
          restoreFailed = true;
          navigatorKey = GlobalKey<NavigatorState>();
        });
      }
    }
  }

  Future<void> setSession(ShopUser? account, {bool goHome = false}) async {
    final cart = account == null || account.isAdmin
        ? null
        : await CustomerCart.load(account);
    if (!mounted) return;
    profilePhoto.value = account?.photo;
    setState(() {
      user = account;
      customerCart = cart;
      useHomeRoute = goHome;
      restoring = false;
      restoreFailed = false;
      navigatorKey = GlobalKey<NavigatorState>();
    });
  }

  Future<void> signOut(BuildContext context) async {
    if (signingOut) return;
    signingOut = true;
    try {
      await authApi.signOut();
      await setSession(null, goHome: true);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'تعذر تسجيل الخروج. حاول مجددًا.',
                'Could not sign out. Try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      signingOut = false;
    }
  }

  @override
  void dispose() {
    profilePhoto.dispose();
    if (widget.productsClient == null) client.close();
    super.dispose();
  }

  void toggleLanguage() => setState(() {
    locale = Locale(locale.languageCode == 'ar' ? 'en' : 'ar');
  });

  Widget get language => LanguageButton(onPressed: toggleLanguage);

  Future<ShopTab?> openAccount(BuildContext context) =>
      Navigator.of(context).push<ShopTab>(
        MaterialPageRoute<ShopTab>(
          builder: (pageContext) => accountPage(
            pageContext,
            (enabled) => CustomerShopFooter(
              selected: ShopTab.account,
              cartCount: customerCart?.itemCount ?? 0,
              onSelected: enabled
                  ? (tab) => Navigator.pop(pageContext, tab)
                  : null,
            ),
          ),
        ),
      );

  Widget accountPage(BuildContext context, Widget Function(bool) buildFooter) =>
      AccountSettings(
        api: authApi,
        language: language,
        onPhotoChanged: (photo) => profilePhoto.value = photo,
        onSessionEnded: () => setSession(null, goHome: true),
        onSignOut: () => signOut(context),
        buildFooter: buildFooter,
      );

  void goToAdminTab(AdminTab tab) {
    final navigator = navigatorKey.currentState!;
    navigator.popUntil((route) => route.isFirst);
    switch (tab) {
      case AdminTab.products:
        break;
      case AdminTab.orders:
        navigator.pushNamed(adminOrdersRoute);
      case AdminTab.preview:
        navigator.pushNamed(storePreviewRoute);
      case AdminTab.account:
        navigator.pushNamed(adminAccountRoute);
    }
  }

  Widget adminFooter(AdminTab? selected, {bool enabled = true}) =>
      AdminProductFooter(
        selected: selected,
        onSelected: enabled ? goToAdminTab : null,
      );

  Future<void> goToCustomerTab(ShopTab tab) async {
    final navigator = navigatorKey.currentState!;
    if (tab == ShopTab.account) {
      final selected = await openAccount(navigator.context);
      if (mounted && selected != null) await goToCustomerTab(selected);
      return;
    }
    final route = switch (tab) {
      ShopTab.store || ShopTab.account => '/',
      ShopTab.cart => '/preview/cart',
      ShopTab.orders => customerOrdersRoute,
    };
    navigator.pushNamedAndRemoveUntil(route, (_) => false);
  }

  Widget checkoutFooter(bool enabled) {
    final cart = customerCart!;
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) => CustomerShopFooter(
        selected: null,
        cartCount: cart.itemCount,
        onSelected: enabled ? goToCustomerTab : null,
      ),
    );
  }

  Widget accountAvatar(VoidCallback onPressed, {bool admin = false}) =>
      ValueListenableBuilder(
        valueListenable: profilePhoto,
        builder: (context, photo, _) => IconButton(
          tooltip: tr(context, 'إعدادات الحساب', 'Account Settings'),
          icon: ProfileAvatar(
            photo: photo,
            size: admin ? 46 : 36,
            iconColor: admin ? const Color(0xff161212) : catalogPrimary,
          ),
          onPressed: onPressed,
        ),
      );

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: navigatorKey,
    initialRoute: useHomeRoute ? '/' : null,
    onGenerateTitle: (context) => tr(context, 'المتجر', 'Store'),
    debugShowCheckedModeBanner: false,
    locale: locale,
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildShopTheme(locale),
    home: Builder(builder: (context) => openPage(context, '/')),
    routes: {
      for (final route in [
        storePreviewRoute,
        '/preview/cart',
        '/preview/product-management',
        adminOrdersRoute,
        adminAccountRoute,
        customerOrdersRoute,
        CheckoutPreview.route,
        CheckoutPreview.shopRoute,
      ])
        route: (context) => openPage(context, route),
    },
  );

  Widget openPage(BuildContext context, String route) {
    if (restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (restoreFailed) {
      return ShopPage(
        title: tr(context, 'المتجر', 'Store'),
        language: language,
        body: Center(
          child: TextButton(
            onPressed: () {
              setState(() {
                restoring = true;
                navigatorKey = GlobalKey<NavigatorState>();
              });
              restore();
            },
            child: Text(
              tr(
                context,
                'تعذر تحميل الجلسة. أعد المحاولة',
                'Could not load session. Retry',
              ),
            ),
          ),
        ),
      );
    }
    final account = user;
    if (account == null) {
      return SignInPage(
        onToggleLanguage: toggleLanguage,
        api: authApi,
        onAuthenticated: (account) => setSession(account, goHome: true),
      );
    }
    if (account.isAdmin && route != storePreviewRoute) {
      return switch (route) {
        adminOrdersRoute => ShopPage(
          title: tr(context, 'إدارة الطلبات', 'Order Management'),
          language: language,
          footer: adminFooter(AdminTab.orders),
          body: OrderHistory(
            api: productsApi,
            admin: true,
            onChanged: () => setState(() => adminCatalogRevision++),
          ),
        ),
        adminAccountRoute => accountPage(
          context,
          (enabled) => adminFooter(AdminTab.account, enabled: enabled),
        ),
        _ => ProductsPage(
          key: ValueKey(adminCatalogRevision),
          language: language,
          profileAvatar: accountAvatar(
            () => goToAdminTab(AdminTab.account),
            admin: true,
          ),
          footer: adminFooter(AdminTab.products),
          buildEditorFooter: (enabled) => adminFooter(null, enabled: enabled),
          api: productsApi,
        ),
      };
    }

    final arguments = ModalRoute.of(context)?.settings.arguments;
    return switch (route) {
      CheckoutPreview.route || CheckoutPreview.shopRoute => CheckoutPreview(
        languageButton: language,
        draft: arguments is CheckoutDraft ? arguments : null,
        cart: customerCart!,
        api: productsApi,
        buildFooter: checkoutFooter,
        onViewOrders: () => goToCustomerTab(ShopTab.orders),
      ),
      _ => ShopPreview(
        customerCart: customerCart,
        language: language,
        profileAvatar: (onPressed) => accountAvatar(onPressed),
        api: productsApi,
        onAccount: () => openAccount(context),
        loadProducts: productsApi.list,
        loadCategories: productsApi.categories,
        back: route == storePreviewRoute,
        initialTab: switch (route) {
          '/preview/cart' => ShopTab.cart,
          customerOrdersRoute => ShopTab.orders,
          _ => ShopTab.store,
        },
        buildPreviewFooter: account.isAdmin
            ? (details) => adminFooter(details ? null : AdminTab.preview)
            : null,
      ),
    };
  }
}
