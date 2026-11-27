import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;

import 'auth_api.dart';
import 'account_settings.dart';
import 'customer_cart.dart';
import 'checkout_preview.dart';
import 'order_history.dart';
import 'preview_admin.dart';
import 'preview_ui.dart';
import 'products_api.dart';
import 'session_client.dart'
    if (dart.library.js_interop) 'session_client_web.dart';
import 'shop_preview.dart';
import 'sign_in_page.dart';

void main() => runApp(const StoreApp());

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
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: catalogPrimary).copyWith(
        primary: catalogPrimary,
        onPrimary: catalogSurface,
        primaryContainer: catalogTint,
        onPrimaryContainer: catalogPrimary,
        secondaryContainer: catalogTint,
        onSecondaryContainer: catalogPrimary,
        surface: catalogSurface,
        surfaceContainerLow: catalogSurface,
        surfaceContainer: catalogSurface,
        surfaceContainerHighest: catalogNeutral,
        onSurface: catalogText,
        onSurfaceVariant: catalogMuted,
        outline: catalogMuted,
        outlineVariant: catalogBorder,
      ),
      fontFamily: locale.languageCode == 'ar' ? 'Cairo' : 'Inter',
      fontFamilyFallback: const ['Cairo', 'Inter'],
      textTheme: shopTextTheme,
      scaffoldBackgroundColor: catalogPaper,
      iconTheme: const IconThemeData(color: catalogPrimary),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: catalogPrimary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: catalogPaper,
        surfaceTintColor: Colors.transparent,
        foregroundColor: catalogText,
        iconTheme: IconThemeData(color: catalogPrimary),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: catalogBorder),
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: catalogPrimary,
        selectionColor: catalogTint,
        selectionHandleColor: catalogPrimary,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        modalBackgroundColor: catalogSurface,
        dragHandleColor: catalogMuted,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: catalogSurface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: catalogText,
          fontSize: ShopFontSize.sectionTitle,
          fontWeight: FontWeight.bold,
        ),
        contentTextStyle: TextStyle(
          color: catalogText,
          fontSize: ShopFontSize.body,
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: catalogPrimary,
        contentTextStyle: TextStyle(
          color: catalogSurface,
          fontSize: ShopFontSize.body,
        ),
        actionTextColor: catalogTint,
        closeIconColor: catalogSurface,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: const TextStyle(color: catalogMuted),
        filled: true,
        fillColor: catalogSurface,
        prefixIconColor: catalogPrimary,
        suffixIconColor: catalogPrimary,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: catalogBorder),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          textStyle: const TextStyle(
            fontSize: ShopFontSize.body,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(
            fontSize: ShopFontSize.body,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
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
        footer: const ShopTrustFooter(),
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
        _ => _ProductsPage(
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

class _ProductsPage extends StatefulWidget {
  const _ProductsPage({
    super.key,
    required this.language,
    required this.profileAvatar,
    required this.footer,
    required this.buildEditorFooter,
    required this.api,
  });

  final Widget language;
  final Widget profileAvatar, footer;
  final Widget Function(bool enabled) buildEditorFooter;
  final ProductsApi api;

  @override
  State<_ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<_ProductsPage> {
  late Future<List<PreviewProduct>> products = widget.api.list(admin: true);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: products,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return PreviewAdmin(
          language: widget.language,
          profileAvatar: widget.profileAvatar,
          products: snapshot.data!,
          api: widget.api,
          footer: widget.footer,
          buildEditorFooter: widget.buildEditorFooter,
        );
      }
      return AdminProductPage(
        title: tr(context, 'إدارة المنتجات', 'Product Management'),
        language: widget.language,
        leading: widget.profileAvatar,
        footer: widget.footer,
        body: Center(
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
                        products = widget.api.list(admin: true);
                      }),
                      child: Text(tr(context, 'إعادة المحاولة', 'Retry')),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}
