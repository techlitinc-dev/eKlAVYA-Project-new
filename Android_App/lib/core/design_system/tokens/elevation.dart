import 'package:material_ui/material_ui.dart';

/// Restrained luxury elevation shadow tokens mapped verbatim from `tokens.css`.
abstract final class EklavyaElevation {
  /// `--shadow-sm`: `0 2px 8px -2px rgb(109 69 198 / 0.07)`
  static const BoxShadow sm = BoxShadow(
    color: Color(0x126D45C6),
    offset: Offset(0, 2),
    blurRadius: 8.0,
    spreadRadius: -2.0,
  );

  /// `--shadow-md`: `0 6px 20px -6px rgb(109 69 198 / 0.10)`
  static const BoxShadow md = BoxShadow(
    color: Color(0x1A6D45C6),
    offset: Offset(0, 6),
    blurRadius: 20.0,
    spreadRadius: -6.0,
  );

  /// `--shadow-lg`: `0 14px 36px -12px rgb(109 69 198 / 0.15)`
  static const BoxShadow lg = BoxShadow(
    color: Color(0x266D45C6),
    offset: Offset(0, 14),
    blurRadius: 36.0,
    spreadRadius: -12.0,
  );

  /// `--shadow-xl`: `0 22px 48px -16px rgb(109 69 198 / 0.18)`
  static const BoxShadow xl = BoxShadow(
    color: Color(0x2E6D45C6),
    offset: Offset(0, 22),
    blurRadius: 48.0,
    spreadRadius: -16.0,
  );

  /// `.shadow-glow-purple`: `0 6px 22px -5px rgb(139 92 246 / 0.38)`
  static const BoxShadow glowPurple = BoxShadow(
    color: Color(0x618B5CF6),
    offset: Offset(0, 6),
    blurRadius: 22.0,
    spreadRadius: -5.0,
  );

  static const List<BoxShadow> smShadow = <BoxShadow>[sm];
  static const List<BoxShadow> mdShadow = <BoxShadow>[md];
  static const List<BoxShadow> lgShadow = <BoxShadow>[lg];
  static const List<BoxShadow> xlShadow = <BoxShadow>[xl];
  static const List<BoxShadow> glowPurpleShadow = <BoxShadow>[glowPurple];
}
