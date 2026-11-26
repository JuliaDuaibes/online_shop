import 'package:flutter/material.dart';

import 'preview_ui.dart';

class CheckoutSurface extends StatelessWidget {
  const CheckoutSurface({
    super.key,
    required this.title,
    required this.language,
    required this.body,
  });

  final String title;
  final Widget language;
  final Widget body;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Material(
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            elevation: 2,
            color: catalogSurface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: catalogSurface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 18,
                    ),
                    child: Row(
                      children: [
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                            end: MediaQuery.sizeOf(context).width >= 500
                                ? 56
                                : 0,
                          ),
                          child: const BackButton(color: catalogBurgundy),
                        ),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: catalogText,
                                    fontSize: 29,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: language,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

InputDecoration checkoutField(
  String label, {
  Widget? icon,
  Color fill = catalogSurface,
}) => InputDecoration(
  labelText: label,
  floatingLabelBehavior: FloatingLabelBehavior.never,
  labelStyle: const TextStyle(color: catalogText, fontSize: 18),
  prefixIcon: icon,
  filled: true,
  fillColor: fill,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 23),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: catalogBorder, width: 1.4),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: catalogBurgundy, width: 1.6),
  ),
);

final checkoutActionStyle = FilledButton.styleFrom(
  backgroundColor: catalogBurgundy,
  foregroundColor: Colors.white,
  textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
  minimumSize: const Size.fromHeight(64),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
);
