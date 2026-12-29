// Switchboard colours, the same values as the console's src/index.css,
// except two that are this app's own: `sunken` (inset backgrounds; the
// console has no such token) and `onAccentInk` (text on an `accentInk`
// fill). Lime (`accent`) is a fill only, with `onAccent` on it. Anything
// thin (text, borders, focus, progress) uses `accentInk`: olive on light,
// where lime would disappear, and lime on dark. Status colours appear
// only as a square glyph next to the status word.

import 'package:flutter/material.dart';

@immutable
class SbColors extends ThemeExtension<SbColors> {
  const SbColors({
    required this.bg,
    required this.surface,
    required this.sunken,
    required this.ink,
    required this.muted,
    required this.border,
    required this.rule,
    required this.edge,
    required this.side,
    required this.accent,
    required this.accentInk,
    required this.accentEdge,
    required this.onAccent,
    required this.onAccentInk,
    required this.accentSoft,
    required this.accentLine,
    required this.ok,
    required this.okBg,
    required this.okLine,
    required this.warn,
    required this.warnBg,
    required this.warnLine,
    required this.bad,
    required this.badBg,
    required this.badLine,
    required this.info,
    required this.infoBg,
    required this.infoLine,
  });

  final Color bg, side, surface, sunken, ink, muted, border, rule, edge;
  final Color accent, accentInk, accentEdge, onAccent, onAccentInk, accentSoft, accentLine;
  final Color ok, okBg, okLine, warn, warnBg, warnLine;
  final Color bad, badBg, badLine, info, infoBg, infoLine;

  static const light = SbColors(
    bg: Color(0xFFF5F4EF),
    side: Color(0xFFEDECE6),
    surface: Color(0xFFFFFFFF),
    sunken: Color(0xFFEFEEE8),
    ink: Color(0xFF161614),
    muted: Color(0xFF5E5C55),
    border: Color(0xFFDCDAD2),
    rule: Color(0xFFE8E6DF),
    edge: Color(0xFF85837B),
    accent: Color(0xFFD4F24C),
    accentInk: Color(0xFF4A6600),
    accentEdge: Color(0xFF7E9420),
    onAccent: Color(0xFF161614),
    onAccentInk: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFF1F8D6),
    accentLine: Color(0xFFB9CF6A),
    ok: Color(0xFF1F6FB8),
    okBg: Color(0xFFE7F1FB),
    okLine: Color(0xFFA9CBEC),
    warn: Color(0xFF9A5A00),
    warnBg: Color(0xFFFFF2DE),
    warnLine: Color(0xFFEBC58C),
    bad: Color(0xFFB42318),
    badBg: Color(0xFFFDECEA),
    badLine: Color(0xFFF1B8B3),
    info: Color(0xFF4A4943),
    infoBg: Color(0xFFF0EFEA),
    infoLine: Color(0xFFD6D4CC),
  );

  static const dark = SbColors(
    bg: Color(0xFF111110),
    side: Color(0xFF0D0D0C),
    surface: Color(0xFF1A1A18),
    sunken: Color(0xFF1E1E1C),
    ink: Color(0xFFF4F2EA),
    muted: Color(0xFFADABA1),
    border: Color(0xFF2A2A27),
    rule: Color(0xFF222220),
    edge: Color(0xFF76756D),
    accent: Color(0xFFD4F24C),
    accentInk: Color(0xFFD4F24C),
    accentEdge: Color(0x00000000),
    onAccent: Color(0xFF111110),
    onAccentInk: Color(0xFF111110),
    accentSoft: Color(0xFF20260F),
    accentLine: Color(0xFF4B5A1A),
    ok: Color(0xFF72BBFF),
    okBg: Color(0xFF0F1E2C),
    okLine: Color(0xFF24476A),
    warn: Color(0xFFFFAE52),
    warnBg: Color(0xFF2A1E0E),
    warnLine: Color(0xFF5A3F1C),
    bad: Color(0xFFFF7070),
    badBg: Color(0xFF2C1414),
    badLine: Color(0xFF5E2828),
    info: Color(0xFFCAC8BE),
    infoBg: Color(0xFF1C1C1A),
    infoLine: Color(0xFF34342F),
  );

  @override
  SbColors copyWith() => this;

  @override
  SbColors lerp(ThemeExtension<SbColors>? other, double t) => t < 0.5 ? this : (other as SbColors? ?? this);
}

/// Spacing and shape. Corners stay square: 4 px at most.
abstract final class Sb {
  static const radius = 4.0;
  static const radiusSm = 3.0;
  static const gap = 8.0;
  static const pad = 16.0;
  static const sans = 'IBM Plex Sans';
  static const mono = 'IBM Plex Mono';
}

extension SbTheme on BuildContext {
  SbColors get sb => Theme.of(this).extension<SbColors>()!;
}
