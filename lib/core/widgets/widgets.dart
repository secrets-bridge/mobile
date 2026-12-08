// Small shared pieces, matching the console's kit: status as a square
// glyph plus the exact word, banners, empty and error states.

import 'package:flutter/material.dart';

import '../api/api_error.dart';
import '../theme/tokens.dart';

enum Tone { ok, warn, bad, info, accent, neutral }

extension ToneColors on Tone {
  Color fg(SbColors c) => switch (this) {
    Tone.ok => c.ok,
    Tone.warn => c.warn,
    Tone.bad => c.bad,
    Tone.info => c.info,
    Tone.accent => c.accentInk,
    Tone.neutral => c.edge,
  };
  Color bg(SbColors c) => switch (this) {
    Tone.ok => c.okBg,
    Tone.warn => c.warnBg,
    Tone.bad => c.badBg,
    Tone.info => c.infoBg,
    Tone.accent => c.accentSoft,
    Tone.neutral => c.sunken,
  };
  Color line(SbColors c) => switch (this) {
    Tone.ok => c.okLine,
    Tone.warn => c.warnLine,
    Tone.bad => c.badLine,
    Tone.info => c.infoLine,
    Tone.accent => c.accentLine,
    Tone.neutral => c.border,
  };
}

/// A square glyph in the tone's colour, then the status word. Hollow
/// for states still in motion (pending) or set aside (cancelled), solid
/// for outcomes, as in the console.
class StatusWord extends StatelessWidget {
  const StatusWord(this.word, this.tone, {super.key, this.hollow = false});
  final String word;
  final Tone tone;
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    final c = context.sb;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: hollow ? null : tone.fg(c),
            border: hollow ? Border.all(color: tone.fg(c), width: 2) : null,
          ),
        ),
        const SizedBox(width: 6),
        Text(word, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

/// A full-width notice: a tinted box with a left rule.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.tone, this.title, required this.child});
  final Tone tone;
  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.sb;
    final t = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tone.bg(c),
        border: Border(left: BorderSide(color: tone.fg(c), width: 3)),
        borderRadius: BorderRadius.circular(Sb.radiusSm),
      ),
      child: DefaultTextStyle(
        style: t.bodyMedium!,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[Text(title!, style: t.titleSmall), const SizedBox(height: 2)],
            child,
          ],
        ),
      ),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.error, {super.key, this.title});
  final Object error;
  final String? title;

  @override
  Widget build(BuildContext context) =>
      Notice(tone: Tone.bad, title: title, child: Text(error is ApiError ? (error as ApiError).display : '$error'));
}

/// Shown in place of a list or page that failed to load.
class ErrorView extends StatelessWidget {
  const ErrorView(this.error, {super.key, required this.onRetry, this.what = 'this'});
  final Object error;
  final VoidCallback onRetry;
  final String what;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(Sb.pad),
    children: [
      ErrorBanner(error, title: 'Couldn\'t load $what.'),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      ),
    ],
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.body});
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sb.pad, 48, Sb.pad, Sb.pad),
      children: [
        Text(title, style: t.titleMedium, textAlign: TextAlign.center),
        if (body != null) ...[const SizedBox(height: 6), Text(body!, style: t.bodySmall, textAlign: TextAlign.center)],
      ],
    );
  }
}

/// A small uppercase label above a group of rows.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Sb.pad, 20, Sb.pad, 8),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall!.copyWith(letterSpacing: 0.6, color: context.sb.muted),
    ),
  );
}

/// Monospace text for keys, paths and ids.
class Mono extends StatelessWidget {
  const Mono(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: (style ?? Theme.of(context).textTheme.bodyMedium)!.copyWith(fontFamily: Sb.mono, fontSize: 14));
}
