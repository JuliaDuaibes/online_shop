import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;

import 'auth_api.dart';
import 'account_settings.dart';
import 'customer_cart.dart';
import 'checkout_preview.dart';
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
  Locale locale = const Locale('ar');
  late final client = widget.productsClient ?? createSessionClient();
  late final productsApi = ProductsApi(client);
  late final authApi = AuthApi(client);
  GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  ShopUser? user;
  final profilePhoto = ValueNotifier<Uint8List?>(null);
  CustomerCart? customerCart;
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
    final cart = account == null ? null : await CustomerCart.load(account);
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

  Widget accountAvatar({bool admin = false}) => ValueListenableBuilder(
    valueListenable: profilePhoto,
    builder: (context, photo, _) => IconButton(
      tooltip: tr(context, 'إعدادات الحساب', 'Account Settings'),
      icon: ProfileAvatar(
        photo: photo,
        size: admin ? 46 : 36,
        iconColor: admin ? const Color(0xff161212) : catalogBurgundy,
      ),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AccountSettings(
            api: authApi,
            language: language,
            onPhotoChanged: (photo) => profilePhoto.value = photo,
            onSessionEnded: () => setSession(null, goHome: true),
            onSignOut: admin ? () => signOut(context) : null,
          ),
        ),
      ),
    ),
  );

  Widget get accountActions => Builder(
    builder: (context) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        language,
        IconButton(
          tooltip: tr(context, 'تسجيل الخروج', 'Sign out'),
          onPressed: () => signOut(context),
          icon: const Icon(Icons.logout, color: catalogBurgundy, size: 22),
        ),
      ],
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
      colorScheme: ColorScheme.fromSeed(seedColor: catalogBurgundy).copyWith(
        primary: catalogBurgundy,
        onPrimary: catalogSurface,
        primaryContainer: catalogBlush,
        onPrimaryContainer: catalogBurgundy,
        secondaryContainer: catalogBlush,
        onSecondaryContainer: catalogBurgundy,
        surface: catalogSurface,
        surfaceContainerLow: catalogSurface,
        surfaceContainer: catalogSurface,
        surfaceContainerHighest: catalogBeige,
        onSurface: catalogText,
        onSurfaceVariant: catalogMuted,
        outline: catalogMuted,
        outlineVariant: catalogBorder,
      ),
      fontFamily: locale.languageCode == 'ar' ? 'Tajawal' : 'DM Sans',
      scaffoldBackgroundColor: catalogSurface,
      iconTheme: const IconThemeData(color: catalogBurgundy),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: catalogBurgundy),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: catalogSurface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: catalogText,
        iconTheme: IconThemeData(color: catalogBurgundy),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: catalogBorder),
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: catalogBurgundy,
        selectionColor: catalogBlush,
        selectionHandleColor: catalogBurgundy,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        modalBackgroundColor: catalogSurface,
        dragHandleColor: catalogMuted,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: catalogSurface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: catalogBurgundy,
        contentTextStyle: TextStyle(color: catalogSurface),
        actionTextColor: catalogBlush,
        closeIconColor: catalogSurface,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: const TextStyle(color: catalogMuted),
        filled: true,
        fillColor: catalogSurface,
        prefixIconColor: catalogBurgundy,
        suffixIconColor: catalogBurgundy,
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
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    ),
    home: Builder(builder: (context) => openPage(context, '/')),
    routes: {
      for (final route in [
        '/preview/store',
        '/preview/cart',
        '/preview/product-details',
        '/preview/product-management',
        CheckoutPreview.route,
        CheckoutPreview.shopRoute,
        PaymentPreview.route,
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
    if (account.isAdmin &&
        (route == '/' || route == '/preview/product-management')) {
      return _ProductsPage(
        language: LanguageButton(onPressed: toggleLanguage, compact: true),
        profileAvatar: accountAvatar(admin: true),
        api: productsApi,
      );
    }

    final arguments = ModalRoute.of(context)?.settings.arguments;
    return switch (route) {
      CheckoutPreview.route || CheckoutPreview.shopRoute => CheckoutPreview(
        languageButton: language,
        draft: arguments is CheckoutDraft ? arguments : null,
        cart: customerCart!,
        api: productsApi,
      ),
      PaymentPreview.route => PaymentPreview(
        language: accountActions,
        total: arguments as int? ?? 0,
      ),
      _ => ShopPreview(
        customerCart: customerCart!,
        language: accountActions,
        profileAvatar: accountAvatar(),
        loadProducts: productsApi.list,
        loadCategories: productsApi.categories,
        back: route == '/preview/store' || route == '/preview/product-details',
        startInCart: route == '/preview/cart',
        addedProduct: route == '/preview/cart'
            ? arguments as PreviewProduct?
            : null,
      ),
    };
  }
}

class _ProductsPage extends StatefulWidget {
  const _ProductsPage({
    required this.language,
    required this.profileAvatar,
    required this.api,
  });

  final Widget language;
  final Widget profileAvatar;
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
        );
      }
      return AdminProductPage(
        title: tr(context, 'إدارة المنتجات', 'Product Management'),
        language: widget.language,
        management: true,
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
