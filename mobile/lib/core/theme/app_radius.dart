import 'package:flutter/material.dart';

/// Tokens de raio de curvatura de bordas do Rota Verde.
class AppRadius {
  AppRadius._();

  static const double smValue = 4.0;
  static const double mdValue = 8.0;
  static const double lgValue = 12.0;
  static const double xlValue = 16.0;
  static const double fullValue = 9999.0;

  static const BorderRadius sm = BorderRadius.all(Radius.circular(smValue));
  static const BorderRadius md = BorderRadius.all(Radius.circular(mdValue));
  static const BorderRadius lg = BorderRadius.all(Radius.circular(lgValue));
  static const BorderRadius xl = BorderRadius.all(Radius.circular(xlValue));
  static const BorderRadius full = BorderRadius.all(Radius.circular(fullValue));
}
