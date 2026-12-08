import 'package:flutter/widgets.dart';

import '../../shared/localization/shop_localizations.dart';
import 'catalog_models.dart';
import 'product_options.dart';

String? localizedProductText(
  BuildContext context,
  String? ar,
  String? en,
  String? fallback,
) {
  final preferred = selectLocalizedText(context, ar, en);
  if (preferred != null && preferred.isNotEmpty) return preferred;
  return [
    ar,
    en,
    fallback,
  ].whereType<String>().where((text) => text.isNotEmpty).firstOrNull;
}

extension LocalizedCategory on Category {
  String label(BuildContext context) => selectLocalizedText(context, ar, en);
}

extension LocalizedProduct on PreviewProduct {
  String name(BuildContext context) => selectLocalizedText(context, ar, en);

  String descriptionFor(BuildContext context) =>
      localizedProductText(
        context,
        descriptionAr,
        descriptionEn,
        description,
      ) ??
      '';
}

extension LocalizedProductColor on ProductColor {
  String label(BuildContext context) =>
      localizedProductText(context, ar, en, name)!;
}
