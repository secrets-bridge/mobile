// Brand tokens from the October handoff, the same values as the
// console's src/index.css. Ultramarine is the only accent; status
// colours appear only as a square glyph next to the status word.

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
    required this.accent,
    required this.onAccent,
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

  final Color bg, surface, sunken, ink, muted, border, rule, edge;
  final Color accent, onAccent, accentSoft, accentLine;
  final Color ok, okBg, okLine, warn, warnBg, warnLine;
  final Color bad, badBg, badLine, info, infoBg, infoLine;

  static const light = SbColors(
    bg: Color(0xFFF6F5F1),
    surface: Color(0xFFFFFFFF),
    sunken: Color(0xFFEFEEE9),
    ink: Color(0xFF15171C),
    muted: Color(0xFF5B606B),
    border: Color(0xFFDDDBD4),
    rule: Color(0xFFE8E6E0),
    edge: Color(0xFF7E838D),
    accent: Color(0xFF3141C8),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE9EBFB),
    accentLine: Color(0xFFBFC5F3),
    ok: Color(0xFF1E7A46),
    okBg: Color(0xFFE6F4EC),
    okLine: Color(0xFFA7D7BA),
    warn: Color(0xFF7A5200),
    warnBg: Color(0xFFFFF3D6),
    warnLine: Color(0xFFEACB86),
    bad: Color(0xFFB3261E),
    badBg: Color(0xFFFDECEA),
    badLine: Color(0xFFF1B8B3),
    info: Color(0xFF3E4A5C),
    infoBg: Color(0xFFEEF0F3),
    infoLine: Color(0xFFC9CED8),
  );

  static const dark = SbColors(
    bg: Color(0xFF0F1013),
    surface: Color(0xFF17191E),
    sunken: Color(0xFF1D1F25),
    ink: Color(0xFFECECEE),
    muted: Color(0xFFA2A6AF),
    border: Color(0xFF2B2E36),
    rule: Color(0xFF22252B),
    edge: Color(0xFF686D7A),
    accent: Color(0xFF9AA3FF),
    onAccent: Color(0xFF0F1013),
    accentSoft: Color(0xFF1D2140),
    accentLine: Color(0xFF3A4285),
    ok: Color(0xFF6FCF97),
    okBg: Color(0xFF132219),
    okLine: Color(0xFF24432F),
    warn: Color(0xFFF2C14E),
    warnBg: Color(0xFF2A2210),
    warnLine: Color(0xFF4E4024),
    bad: Color(0xFFFF8A80),
    badBg: Color(0xFF2C1513),
    badLine: Color(0xFF4E2522),
    info: Color(0xFFB7C0CF),
    infoBg: Color(0xFF1B1F27),
    infoLine: Color(0xFF323846),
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
