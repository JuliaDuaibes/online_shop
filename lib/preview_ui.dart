import 'dart:typed_data';

import 'package:flutter/material.dart';

const catalogSurface = Colors.white;
const catalogBurgundy = Color(0xff671c32);
const catalogBlush = Color(0xfff2d7d6);
const catalogBorder = Color(0xffd9cabe);
const catalogText = Color(0xff2c1d1c);
const catalogMuted = Color(0xff6d5d56);
const catalogBeige = Color(0xffefe1d6);

RoundedRectangleBorder catalogShape(double radius) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(radius),
  side: const BorderSide(color: catalogBorder),
);

const catalogPriceStyle = TextStyle(
  color: catalogBurgundy,
  fontWeight: FontWeight.bold,
  fontSize: 17,
);

class CatalogPhoto extends StatelessWidget {
  const CatalogPhoto({super.key, required this.bytes, required this.radius});

  final Uint8List? bytes;
  final double radius;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
      color: catalogBeige,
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

enum ShopLayout { standard, storefront, management }

String tr(BuildContext context, String ar, String en) =>
    Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

class LanguageButton extends StatelessWidget {
  const LanguageButton({
    super.key,
    required this.onPressed,
    this.compact = false,
  });

  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: compact ? const Color(0xff161212) : catalogBurgundy,
        side: compact
            ? const BorderSide(color: Color(0xffa89b91))
            : const BorderSide(color: catalogBurgundy, width: 1.2),
        shape: const StadiumBorder(),
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
        minimumSize: Size(0, compact ? 32 : 38),
        visualDensity: VisualDensity.standard,
        textStyle: TextStyle(
          fontSize: compact ? 15 : 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) const Icon(Icons.language, size: 21),
          if (!compact) const SizedBox(width: 8),
          Text(
            tr(context, compact ? 'EN' : 'English', compact ? 'AR' : 'العربية'),
          ),
          if (compact) const SizedBox(width: 6),
          if (compact) const Icon(Icons.language, size: 18),
        ],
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
    this.back = true,
    this.layout = ShopLayout.standard,
  });

  final String title;
  final Widget body;
  final Widget? language, footer, profileAvatar;
  final bool back;
  final ShopLayout layout;

  @override
  Widget build(BuildContext context) {
    final catalog = layout != ShopLayout.standard;
    final management = layout == ShopLayout.management;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SafeArea(
            child: Padding(
              padding: switch (layout) {
                ShopLayout.storefront => const EdgeInsets.fromLTRB(8, 8, 8, 7),
                ShopLayout.management => const EdgeInsets.fromLTRB(
                  11,
                  15,
                  11,
                  8,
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
                  Row(
                    children: [
                      if (rtl && profileAvatar != null) profileAvatar!,
                      if (back && Navigator.of(context).canPop())
                        const BackButton(),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: TextStyle(
                              color: catalog
                                  ? (management ? catalogBurgundy : catalogText)
                                  : null,
                              fontSize: catalog ? 25 : 30,
                              height: catalog ? 1.15 : null,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      if (language != null) language!,
                      if (!rtl && profileAvatar != null) profileAvatar!,
                    ],
                  ),
                  SizedBox(
                    height: management
                        ? 10
                        : catalog
                        ? 5
                        : 18,
                  ),
                  Expanded(child: body),
                  if (footer != null) footer!,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
              color: catalogBeige,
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
              color: catalogBlush,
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
          child: Icon(Icons.auto_awesome, size: 27, color: catalogBurgundy),
        ),
        Icon(icon, size: 98, color: catalogBurgundy),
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
