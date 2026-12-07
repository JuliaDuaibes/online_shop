import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

String shopText(
  BuildContext context,
  String key, [
  Map<String, Object> values = const {},
]) {
  final localizations = Localizations.of<ShopLocalizations>(
    context,
    ShopLocalizations,
  )!;
  return localizations._translate(key, values);
}

T selectLocalizedText<T>(BuildContext context, T ar, T en) =>
    Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

class ShopLocalizations {
  const ShopLocalizations._(this._messages);

  static const supportedLocales = [Locale('ar'), Locale('en')];
  static const LocalizationsDelegate<ShopLocalizations> delegate =
      _ShopLocalizationsDelegate();
  static final _placeholder = RegExp(r'\{(\w+)\}');

  final Map<String, String> _messages;

  String _translate(String key, Map<String, Object> values) {
    final message = _messages[key];
    assert(message != null, 'Missing translation: $key');
    return (message ?? key).replaceAllMapped(
      _placeholder,
      (match) => values[match[1]]?.toString() ?? match[0]!,
    );
  }
}

class _ShopLocalizationsDelegate
    extends LocalizationsDelegate<ShopLocalizations> {
  const _ShopLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ShopLocalizations.supportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<ShopLocalizations> load(Locale locale) =>
      rootBundle.loadStructuredData(
        'assets/translations/${locale.languageCode}.json',
        (json) async => ShopLocalizations._(
          Map<String, String>.from(jsonDecode(json) as Map),
        ),
      );

  @override
  bool shouldReload(_ShopLocalizationsDelegate old) => false;
}
