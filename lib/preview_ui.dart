import 'dart:typed_data';

import 'package:flutter/material.dart';

const catalogSurface = Color(0xfffffbf7);
const catalogPrimary = Color(0xff671c32);
const catalogTint = Color(0xfff2d7d6);
const catalogBorder = Color(0xffd9cabe);
const catalogText = Color(0xff2c1d1c);
const catalogMuted = Color(0xff6d5d56);
const catalogNeutral = Color(0xffefe1d6);
const catalogPaper = Color(0xfffaf5ef);

abstract final class ShopFontSize {
  static const pageTitle = 28.0;
  static const sectionTitle = 20.0;
  static const body = 16.0;
  static const caption = 13.0;
}

const shopTextTheme = TextTheme(
  displayLarge: TextStyle(fontSize: ShopFontSize.pageTitle),
  displayMedium: TextStyle(fontSize: ShopFontSize.pageTitle),
  displaySmall: TextStyle(fontSize: ShopFontSize.pageTitle),
  headlineLarge: TextStyle(fontSize: ShopFontSize.pageTitle),
  headlineMedium: TextStyle(fontSize: ShopFontSize.pageTitle),
  headlineSmall: TextStyle(fontSize: ShopFontSize.pageTitle),
  titleLarge: TextStyle(fontSize: ShopFontSize.sectionTitle),
  titleMedium: TextStyle(fontSize: ShopFontSize.body),
  titleSmall: TextStyle(fontSize: ShopFontSize.body),
  bodyLarge: TextStyle(fontSize: ShopFontSize.body),
  bodyMedium: TextStyle(fontSize: ShopFontSize.body),
  bodySmall: TextStyle(fontSize: ShopFontSize.caption),
  labelLarge: TextStyle(fontSize: ShopFontSize.body),
  labelMedium: TextStyle(fontSize: ShopFontSize.caption),
  labelSmall: TextStyle(fontSize: ShopFontSize.caption),
);

RoundedRectangleBorder catalogShape(double radius) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(radius),
  side: const BorderSide(color: catalogBorder),
);

const catalogPriceStyle = TextStyle(
  color: catalogPrimary,
  fontWeight: FontWeight.bold,
  fontSize: ShopFontSize.body,
);

class CatalogPhoto extends StatelessWidget {
  const CatalogPhoto({super.key, required this.bytes, required this.radius});

  final Uint8List? bytes;
  final double radius;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
      color: catalogNeutral,
      child: Center(
        child: Icon(Icons.image_outlined, color: catalogMuted, size: 26),
      ),
    );
    final image = bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: image == null
          ? placeholder
          : Image.memory(
              image,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

enum ShopLayout { standard, storefront, productDetails, customerPanel }

String tr(BuildContext context, String ar, String en) =>
    Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

class ShopCartIcon extends StatelessWidget {
  const ShopCartIcon({super.key, this.size, this.add = false});

  final double? size;
  final bool add;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final color = theme.color ?? catalogPrimary;
    return SizedBox.square(
      dimension: size ?? theme.size ?? 24,
      child: CustomPaint(
        painter: _ShopCartPainter(
          color.withValues(alpha: color.a * (theme.opacity ?? 1)),
          add,
        ),
      ),
    );
  }
}

class _ShopCartPainter extends CustomPainter {
  const _ShopCartPainter(this.color, this.add);

  final Color color;
  final bool add;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final frame = Path()
      ..moveTo(1.8, 3.5)
      ..lineTo(4.3, 3.5)
      ..quadraticBezierTo(5.1, 3.5, 5.4, 4.5)
      ..lineTo(8.5, 16.8)
      ..quadraticBezierTo(8.8, 17.7, 9.8, 17.7)
      ..lineTo(19.4, 17.7);
    final basket = Path()
      ..moveTo(6.0, 7)
      ..lineTo(21.2, 7)
      ..quadraticBezierTo(22.1, 7, 21.8, 8)
      ..lineTo(19.6, 15.4)
      ..quadraticBezierTo(19.3, 16.4, 18.3, 16.4)
      ..lineTo(8.5, 16.4);
    canvas.drawPath(frame, pen);
    canvas.drawPath(basket, pen);
    canvas.drawCircle(const Offset(9.8, 20.5), 1.4, pen);
    canvas.drawCircle(const Offset(18.5, 20.5), 1.4, pen);
    if (add) {
      canvas.drawLine(const Offset(11.8, 11.8), const Offset(16, 11.8), pen);
      canvas.drawLine(const Offset(13.9, 9.7), const Offset(13.9, 13.9), pen);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShopCartPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.add != add;
}

class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: catalogPrimary,
        backgroundColor: catalogSurface,
        side: const BorderSide(color: catalogBorder),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 38),
        textStyle: const TextStyle(
          fontSize: ShopFontSize.body,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.language_rounded, size: 18),
          const SizedBox(width: 6),
          Text(tr(context, 'EN', 'عر')),
        ],
      ),
    );
  }
}

class ShopTrustFooter extends StatelessWidget {
  const ShopTrustFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        const Icon(Icons.shield_outlined),
        tr(context, 'الحساب', 'Account'),
        tr(context, 'دخول بكلمة مرور', 'Password sign-in'),
      ),
      (
        const ShopCartIcon(),
        tr(context, 'الشراء', 'Shopping'),
        tr(context, 'مراجعة السلة', 'Review your cart'),
      ),
      (
        const Icon(Icons.local_shipping_outlined),
        tr(context, 'الطلبات', 'Orders'),
        tr(context, 'متابعة التوصيل', 'Track delivery'),
      ),
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: catalogSurface,
        border: Border(top: BorderSide(color: catalogBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: IntrinsicHeight(
          child: Row(
            children: [
              for (final (index, item) in items.indexed) ...[
                if (index != 0)
                  const VerticalDivider(width: 1, color: catalogBorder),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Row(
                      children: [
                        IconTheme.merge(
                          data: const IconThemeData(
                            size: 18,
                            color: catalogPrimary,
                          ),
                          child: item.$1,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.$2,
                                style: const TextStyle(
                                  fontSize: ShopFontSize.caption,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                item.$3,
                                style: const TextStyle(
                                  fontSize: ShopFontSize.caption,
                                  color: catalogMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum ShopTab { store, cart, orders, account }

class CustomerShopFooter extends StatelessWidget {
  const CustomerShopFooter({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.cartCount,
  });

  final ShopTab? selected;
  final ValueChanged<ShopTab>? onSelected;
  final int cartCount;

  @override
  Widget build(BuildContext context) {
    final inPanel = selected != ShopTab.store;
    final items = [
      (
        ShopTab.store,
        tr(context, 'المتجر', 'Store'),
        const Icon(Icons.storefront_outlined),
      ),
      (ShopTab.cart, tr(context, 'السلة', 'Cart'), const ShopCartIcon()),
      (
        ShopTab.orders,
        tr(context, 'طلباتي', 'My orders'),
        const Icon(Icons.receipt_long_outlined),
      ),
      (
        ShopTab.account,
        tr(context, 'حسابي', 'Account'),
        const Icon(Icons.person_outline_rounded),
      ),
    ];
    return ShopFooter(
      inPanel: inPanel,
      flush: !inPanel,
      children: [
        for (final (tab, label, icon) in items)
          ShopFooterDestination(
            label: label,
            icon: icon,
            selected: selected == tab,
            inPanel: true,
            onPressed: selected == tab || onSelected == null
                ? null
                : () => onSelected!(tab),
            count: tab == ShopTab.cart ? cartCount : 0,
          ),
      ],
    );
  }
}

class ShopFooter extends StatelessWidget {
  const ShopFooter({
    super.key,
    required this.children,
    this.inPanel = false,
    this.flush = false,
  });

  final List<ShopFooterDestination> children;
  final bool inPanel;
  final bool flush;

  @override
  Widget build(BuildContext context) => Container(
    margin: flush
        ? EdgeInsets.zero
        : inPanel
        ? const EdgeInsets.only(top: 8)
        : const EdgeInsets.fromLTRB(12, 8, 12, 8),
    padding: flush
        ? const EdgeInsets.fromLTRB(8, 4, 8, 4)
        : const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
    decoration: BoxDecoration(
      color: catalogSurface,
      borderRadius: flush ? null : BorderRadius.circular(inPanel ? 24 : 34),
      border: flush
          ? const Border(top: BorderSide(color: catalogBorder))
          : Border.all(color: catalogBorder),
      boxShadow: flush || inPanel
          ? null
          : const [
              BoxShadow(
                color: Color(0x20671c32),
                blurRadius: 20,
                offset: Offset(0, 7),
              ),
            ],
    ),
    child: Row(children: [for (final item in children) Expanded(child: item)]),
  );
}

class ShopFooterDestination extends StatelessWidget {
  const ShopFooterDestination({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.selected = false,
    this.count = 0,
    this.tooltip,
    this.inPanel = false,
  });

  final String label;
  final Widget icon;
  final VoidCallback? onPressed;
  final bool selected;
  final int count;
  final String? tooltip;
  final bool inPanel;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? catalogPrimary
        : (inPanel ? catalogText : catalogMuted);
    final background = selected ? catalogTint : Colors.transparent;
    return Semantics(
      selected: selected,
      child: Tooltip(
        message: tooltip ?? label,
        excludeFromSemantics: true,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: color,
            disabledForegroundColor: color,
            backgroundColor: background,
            disabledBackgroundColor: background,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
            minimumSize: const Size(0, 54),
            shape: inPanel
                ? RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(19),
                  )
                : const StadiumBorder(),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Badge.count(
                count: count,
                isLabelVisible: count > 0,
                backgroundColor: catalogPrimary,
                child: IconTheme.merge(
                  data: const IconThemeData(size: 22),
                  child: icon,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: ShopFontSize.caption,
                  fontWeight: inPanel && !selected
                      ? FontWeight.w600
                      : FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String priceLabel(int minor) =>
    '₪${minor % 100 == 0 ? minor ~/ 100 : (minor / 100).toStringAsFixed(2)}';

class ShopPage extends StatelessWidget {
  const ShopPage({
    super.key,
    required this.title,
    required this.body,
    this.language,
    this.profileAvatar,
    this.footer,
    this.backgroundColor,
    this.contentPadding,
    this.back = true,
    this.layout = ShopLayout.standard,
  });

  final String title;
  final Widget body;
  final Widget? language, footer, profileAvatar;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? contentPadding;
  final bool back;
  final ShopLayout layout;

  @override
  Widget build(BuildContext context) {
    final catalog = layout != ShopLayout.standard;
    final storefront = layout == ShopLayout.storefront;
    final details = layout == ShopLayout.productDetails;
    final panel = layout == ShopLayout.customerPanel;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final heading = Text(
      title,
      style: TextStyle(
        color: catalog ? catalogText : null,
        fontSize: ShopFontSize.pageTitle,
        height: catalog ? 1.15 : null,
        fontWeight: FontWeight.bold,
      ),
    );
    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Container(
          margin: panel ? const EdgeInsets.all(8) : EdgeInsets.zero,
          decoration: panel
              ? BoxDecoration(
                  border: Border.all(color: catalogBorder),
                  borderRadius: BorderRadius.circular(20),
                )
              : null,
          padding:
              contentPadding ??
              switch (layout) {
                ShopLayout.storefront => EdgeInsets.zero,
                ShopLayout.customerPanel => const EdgeInsets.all(10),
                ShopLayout.productDetails => const EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  20,
                ),
                ShopLayout.standard => const EdgeInsets.fromLTRB(
                  22,
                  16,
                  22,
                  20,
                ),
              },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: storefront
                    ? const EdgeInsets.fromLTRB(16, 14, 16, 14)
                    : EdgeInsets.zero,
                child: Row(
                  children: [
                    if (rtl && profileAvatar != null) profileAvatar!,
                    if (back && Navigator.of(context).canPop())
                      const BackButton(),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: details || panel
                            ? FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: heading,
                              )
                            : heading,
                      ),
                    ),
                    ?language,
                    if (!rtl && profileAvatar != null) profileAvatar!,
                  ],
                ),
              ),
              SizedBox(
                height: details || panel
                    ? 22
                    : storefront
                    ? 0
                    : catalog
                    ? 5
                    : 18,
              ),
              Expanded(child: body),
              ?footer,
            ],
          ),
        ),
      ),
    );
  }
}

class ResponsivePair extends StatelessWidget {
  const ResponsivePair({
    super.key,
    required this.first,
    required this.second,
    this.breakpoint = 900,
    this.firstFlex = 1,
    this.secondFlex = 1,
    this.spacing = 16,
  });

  final Widget first, second;
  final double breakpoint, spacing;
  final int firstFlex, secondFlex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= breakpoint;
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: wide
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.stretch,
        children: [
          Flexible(
            flex: wide ? firstFlex : 0,
            fit: FlexFit.tight,
            child: first,
          ),
          SizedBox(width: spacing, height: spacing),
          Flexible(
            flex: wide ? secondFlex : 0,
            fit: FlexFit.tight,
            child: second,
          ),
        ],
      );
    },
  );
}

class ShopIllustration extends StatelessWidget {
  const ShopIllustration(this.icon, {super.key});
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 194,
    height: 158,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          bottom: 8,
          child: Container(
            width: 152,
            height: 23,
            decoration: const ShapeDecoration(
              color: catalogNeutral,
              shape: OvalBorder(),
            ),
          ),
        ),
        Transform.rotate(
          angle: -.24,
          child: Container(
            width: 168,
            height: 127,
            decoration: const BoxDecoration(
              color: catalogTint,
              borderRadius: BorderRadius.only(
                topLeft: Radius.elliptical(85, 75),
                topRight: Radius.elliptical(100, 86),
                bottomLeft: Radius.elliptical(82, 50),
                bottomRight: Radius.elliptical(76, 41),
              ),
            ),
          ),
        ),
        const Positioned(
          right: 16,
          top: 4,
          child: Icon(Icons.auto_awesome, size: 27, color: catalogPrimary),
        ),
        Icon(icon, size: 98, color: catalogPrimary),
      ],
    ),
  );
}

class CenteredContent extends StatelessWidget {
  const CenteredContent({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}
