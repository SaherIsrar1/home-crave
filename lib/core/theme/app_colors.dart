import 'package:material_ui/material_ui.dart';

/// HomeCrave colours (from the requirements document, section 18).
class AppColors {
  AppColors._();

  static const cream = Color(0xFFFFF8EE); // screen backgrounds
  static const terracotta = Color(0xFFD96B3B); // buttons, highlights, selected nav
  static const herbGreen = Color(0xFF527A52); // available, success
  static const brown = Color(0xFF302B27); // headings and text
  static const white = Color(0xFFFFFFFF); // cards, inputs

  // Support tints in the same family
  static const terracottaTint = Color(0xFFFBE9E1);
  static const terracottaDark = Color(0xFFB9552B);
  static const greenTint = Color(0xFFE6EEE6);
  static const border = Color(0xFFEADFCF);
  static const muted = Color(0xFF7A6F66);
  static const hint = Color(0xFFA89C90);
  static const sand = Color(0xFFF4E8D6);
  static const warning = Color(0xFFC98A1B);
  static const warningTint = Color(0xFFFBF0D9);
  static const error = Color(0xFFB3402A);
  static const errorTint = Color(0xFFF8E1DB);
}
