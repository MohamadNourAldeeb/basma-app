import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// `.card`
class BCard extends StatelessWidget {
  const BCard({super.key, required this.child, this.padding, this.margin});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: BasmaColors.surface,
          border: Border.all(color: BasmaColors.outline),
          borderRadius: BorderRadius.circular(BasmaRadius.md),
          boxShadow: const [BoxShadow(color: Color(0x0F15163F), blurRadius: 2, offset: Offset(0, 1))],
        ),
        child: child,
      );
}

/// A card whose children are separated by 1px outline rules (`.card > .li`).
class CardList extends StatelessWidget {
  const CardList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final out = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) out.add(const Divider(height: 1, thickness: 1, color: BasmaColors.outline));
      out.add(children[i]);
    }
    return BCard(child: Column(mainAxisSize: MainAxisSize.min, children: out));
  }
}

/// `.li`
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.minHeight = 58,
    this.titleStyle,
    this.dimmed = false,
  });
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double minHeight;
  final TextStyle? titleStyle;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    Widget row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DefaultTextStyle.merge(style: titleStyle ?? T.title, child: title),
                if (subtitle != null) DefaultTextStyle.merge(style: T.meta, child: subtitle!),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      ),
    );
    if (dimmed) row = Opacity(opacity: .55, child: row);
    if (onTap == null) return row;
    return Material(type: MaterialType.transparency, child: InkWell(onTap: onTap, child: row));
  }
}

/// `.kv`
class KvRow extends StatelessWidget {
  const KvRow({super.key, this.icon, required this.label, this.value, this.trailing, this.ltrValue = false, this.boldLabel = false});
  final BI? icon;
  final String label;
  final String? value;
  final Widget? trailing;
  final bool ltrValue;
  final bool boldLabel;

  @override
  Widget build(BuildContext context) {
    final isKey = value != null;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(children: [
          if (icon != null) ...[BIcon(icon!, size: 16, color: BasmaColors.mute), const SizedBox(width: 12)],
          Expanded(
            child: Text(label,
                style: TextStyle(
                  fontSize: 13,
                  color: isKey ? BasmaColors.mute : BasmaColors.on,
                  fontWeight: boldLabel ? FontWeight.w600 : FontWeight.w400,
                )),
          ),
          if (value != null)
            Flexible(
              child: Text(value!,
                  textDirection: ltrValue ? TextDirection.ltr : null,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, fontFeatures: kTabular)),
            ),
          ?trailing,
        ]),
      ),
    );
  }
}

enum Tone { ok, wn, er, nt, pl }

({Color bg, Color fg}) toneColors(Tone t) => switch (t) {
      Tone.ok => (bg: BasmaColors.successContainer, fg: BasmaColors.success),
      Tone.wn => (bg: BasmaColors.warningContainer, fg: BasmaColors.warning),
      Tone.er => (bg: BasmaColors.errorContainer, fg: BasmaColors.error),
      Tone.nt => (bg: BasmaColors.primaryContainer, fg: BasmaColors.ink2),
      Tone.pl => (bg: BasmaColors.bg, fg: BasmaColors.mute),
    };

/// `.st` status pill. Color is always paired with an icon or text (design rule).
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, required this.tone, this.icon, this.bg, this.fg});
  final String text;
  final Tone tone;
  final BI? icon;
  final Color? bg;
  final Color? fg;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(tone);
    final f = fg ?? c.fg;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 3, 9, 3),
      decoration: BoxDecoration(
        color: bg ?? c.bg,
        borderRadius: BorderRadius.circular(99),
        border: tone == Tone.pl && bg == null ? Border.all(color: BasmaColors.outline) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[BIcon(icon!, size: 14, color: f), const SizedBox(width: 4)],
        Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: f, fontFeatures: kTabular)),
      ]),
    );
  }
}

/// Pill for a similarity value using the design's 3 match levels.
class SimilarityPill extends StatelessWidget {
  const SimilarityPill({super.key, required this.similarity, required this.status});
  final double? similarity;
  final String? status; // match | possible | no_match

  @override
  Widget build(BuildContext context) {
    if (similarity == null || status == null) return const SizedBox.shrink();
    final (tone, icon) = switch (status) {
      'match' => (Tone.ok, BI.check),
      'possible' => (Tone.wn, BI.alert),
      _ => (Tone.er, BI.x),
    };
    return StatusPill('${similarity!.round()}%', tone: tone, icon: icon);
  }
}

enum BtnKind { primary, sec, tone, neg }

/// `.btn` — 48px tall, radius md.
class BButton extends StatelessWidget {
  const BButton({super.key, required this.label, this.icon, this.onPressed, this.kind = BtnKind.primary, this.loading = false});
  final String label;
  final BI? icon;
  final VoidCallback? onPressed;
  final BtnKind kind;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (kind) {
      BtnKind.primary => (BasmaColors.primary, BasmaColors.onPrimary, null),
      BtnKind.sec => (BasmaColors.surface, BasmaColors.ink2, BasmaColors.outline),
      BtnKind.tone => (BasmaColors.primaryContainer, BasmaColors.ink2, null),
      BtnKind.neg => (BasmaColors.surface, BasmaColors.error, BasmaColors.errorContainer),
    };
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: onPressed == null ? .5 : 1,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BasmaRadius.md),
          side: border == null ? BorderSide.none : BorderSide(color: border, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: loading
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: fg))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[BIcon(icon!, size: 16, color: fg), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.fld` — label above a 46px bordered input with focus ring.
class BField extends StatefulWidget {
  const BField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.helper,
    this.ltr = false,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.onSubmitted,
    this.maxLength,
    this.inputFormatters,
    this.autofillHints,
    this.enabled = true,
    this.suffix,
    this.readOnly = false,
    this.onTap,
    this.maxLines = 1,
  });
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final bool ltr;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final Widget? suffix;
  final bool readOnly;
  final VoidCallback? onTap;
  final int maxLines;

  @override
  State<BField> createState() => _BFieldState();
}

class _BFieldState extends State<BField> {
  late bool _hidden = widget.obscure;

  OutlineInputBorder _b(Color c, [double w = 1.5]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(BasmaRadius.sm), borderSide: BorderSide(color: c, width: w));

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(widget.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: BasmaColors.mute)),
      const SizedBox(height: 5),
      _FocusRing(
        child: TextFormField(
          controller: widget.controller,
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          onTap: widget.onTap,
          obscureText: _hidden,
          enableSuggestions: !widget.obscure,
          autocorrect: !widget.obscure && !widget.ltr,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          validator: widget.validator,
          onFieldSubmitted: widget.onSubmitted,
          maxLength: widget.maxLength,
          maxLines: widget.obscure ? 1 : widget.maxLines,
          inputFormatters: widget.inputFormatters,
          autofillHints: widget.autofillHints,
          textDirection: widget.ltr ? TextDirection.ltr : null,
          textAlign: widget.ltr ? TextAlign.end : TextAlign.start,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: BasmaColors.on, fontFeatures: kTabular),
          decoration: InputDecoration(
            isDense: true,
            counterText: '',
            hintText: widget.hint,
            hintTextDirection: widget.ltr ? TextDirection.ltr : null,
            hintStyle: const TextStyle(color: BasmaColors.mute, fontSize: 13.5),
            filled: true,
            fillColor: BasmaColors.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
            enabledBorder: _b(BasmaColors.outline),
            disabledBorder: _b(BasmaColors.outline),
            focusedBorder: _b(BasmaColors.primary),
            errorBorder: _b(BasmaColors.error),
            focusedErrorBorder: _b(BasmaColors.error),
            errorStyle: const TextStyle(color: BasmaColors.error, fontSize: 11.5),
            suffixIcon: widget.obscure
                ? IconButton(
                    tooltip: _hidden ? 'إظهار' : 'إخفاء',
                    onPressed: () => setState(() => _hidden = !_hidden),
                    icon: BIcon(_hidden ? BI.eye : BI.eyeOff, color: BasmaColors.mute),
                  )
                : widget.suffix,
          ),
        ),
      ),
      if (widget.helper != null) ...[
        const SizedBox(height: 5),
        Text(widget.helper!, style: const TextStyle(fontSize: 11.5, color: BasmaColors.mute, height: 1.5)),
      ],
    ]);
  }
}

/// Adds the 3px primary-container glow around a focused field (`.fld div.focus`).
class _FocusRing extends StatefulWidget {
  const _FocusRing({required this.child});
  final Widget child;
  @override
  State<_FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<_FocusRing> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) => Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(BasmaRadius.sm),
            boxShadow: _focused ? const [BoxShadow(color: BasmaColors.primaryContainer, spreadRadius: 3)] : const [],
          ),
          child: widget.child,
        ),
      );
}

/// `.msg` banner.
class MsgBanner extends StatelessWidget {
  const MsgBanner({super.key, required this.tone, this.title, this.body, this.icon, this.bodyWidget});
  final Tone tone;
  final String? title;
  final String? body;
  final Widget? bodyWidget;
  final BI? icon;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(tone);
    final ic = icon ?? switch (tone) { Tone.ok => BI.check, Tone.er => BI.x, _ => BI.alert };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(BasmaRadius.sm)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: BIcon(ic, size: 16, color: c.fg)),
        const SizedBox(width: 10),
        Expanded(
          child: DefaultTextStyle.merge(
            style: TextStyle(color: c.fg, fontSize: 12.5, height: 1.55),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Text(title!, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (body != null) Text(body!),
              ?bodyWidget,
            ]),
          ),
        ),
      ]),
    );
  }
}

/// `.sw` — 40x24 switch.
class BSwitch extends StatelessWidget {
  const BSwitch({super.key, required this.value, this.onChanged, this.semanticLabel});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: semanticLabel,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 40,
            height: 24,
            padding: const EdgeInsets.all(3),
            alignment: value ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              color: value ? BasmaColors.primary : BasmaColors.switchOff,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Container(
              width: 18,
              height: 18,
              decoration: const BoxDecoration(color: BasmaColors.onPrimary, shape: BoxShape.circle),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.chip`
class BChip extends StatelessWidget {
  const BChip(this.label, {super.key, this.selected = false, this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? BasmaColors.primary : BasmaColors.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? BasmaColors.primary : BasmaColors.outline)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Text(label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: selected ? BasmaColors.onPrimary : BasmaColors.on,
                )),
          ),
        ),
      );
}

class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 8), children[i]],
        ]),
      );
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '؟';
  final first = parts.first.characters.first;
  if (parts.length == 1) return first;
  return '$first ${parts.last.characters.first}';
}

/// `.av` — 40px initials avatar (round or squircle, neutral variant).
class Avatar extends StatelessWidget {
  const Avatar({super.key, this.name, this.icon, this.size = 40, this.square = false, this.neutral = false, this.bg, this.fg});
  final String? name;
  final BI? icon;
  final double size;
  final bool square;
  final bool neutral;
  final Color? bg;
  final Color? fg;

  @override
  Widget build(BuildContext context) {
    final b = bg ?? (neutral ? BasmaColors.bg : BasmaColors.primaryContainer);
    final f = fg ?? (neutral ? BasmaColors.mute : BasmaColors.ink2);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: b,
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(12) : null,
      ),
      child: icon != null
          ? BIcon(icon!, color: f, size: size * .5)
          : Text(initials(name ?? ''), style: TextStyle(fontSize: size * .325, fontWeight: FontWeight.w600, color: f)),
    );
  }
}

/// `.sect` heading row.
class SectHeader extends StatelessWidget {
  const SectHeader(this.title, {super.key, this.trailing, this.trailingWidget});
  final String title;
  final String? trailing;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(title, style: T.sect)),
          if (trailing != null) Text(trailing!, style: const TextStyle(fontSize: 12, color: BasmaColors.mute, fontFeatures: kTabular)),
          ?trailingWidget,
        ]),
      );
}

/// `.ib` round icon button (38px), optionally the glass variant used on ink.
class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, {super.key, this.onTap, this.glass = false, this.filled = false, this.size = 38, this.tooltip});
  final BI icon;
  final VoidCallback? onTap;
  final bool glass;
  final bool filled;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final bg = filled ? BasmaColors.primary : (glass ? BasmaColors.glass : BasmaColors.surface);
    final fg = filled ? BasmaColors.onPrimary : (glass ? Colors.white : BasmaColors.on);
    final w = Material(
      color: bg,
      shape: CircleBorder(side: glass || filled ? BorderSide.none : const BorderSide(color: BasmaColors.outline)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(width: size, height: size, child: Center(child: BIcon(icon, color: fg))),
      ),
    );
    return tooltip == null ? w : Tooltip(message: tooltip!, child: w);
  }
}

/// Back icon button that pops the current route.
class BackBtn extends StatelessWidget {
  const BackBtn({super.key, this.glass = false, this.icon = BI.back});
  final bool glass;
  final BI icon;
  @override
  Widget build(BuildContext context) =>
      IconBtn(icon, glass: glass, tooltip: 'رجوع', onTap: () => Navigator.of(context).maybePop());
}

/// `.appbar` — custom 19px/600 title row.
class BAppBar extends StatelessWidget {
  const BAppBar({super.key, this.leading, required this.title, this.subtitle, this.subtitleAbove = false, this.actions = const []});
  final Widget? leading;
  final String title;
  final Widget? subtitle;
  final bool subtitleAbove;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle == null ? null : DefaultTextStyle.merge(style: T.meta, child: subtitle!);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 10)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (sub != null && subtitleAbove) sub,
            Text(title, style: T.appTitle, overflow: TextOverflow.ellipsis),
            if (sub != null && !subtitleAbove) sub,
          ]),
        ),
        for (final a in actions) ...[const SizedBox(width: 10), a],
      ]),
    );
  }
}

/// `.cta` — bottom action bar on surface with a top rule.
class CtaBar extends StatelessWidget {
  const CtaBar({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: BasmaColors.surface,
          border: Border(top: BorderSide(color: BasmaColors.outline)),
        ),
        padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.paddingOf(context).bottom),
        child: Row(children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: children[i])],
        ]),
      );
}

/// `.search` box.
class SearchBox extends StatelessWidget {
  const SearchBox({super.key, required this.hint, this.controller, this.onChanged, this.onSubmitted, this.pill = false, this.maxLength});
  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool pill;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(pill ? 99 : BasmaRadius.md);
    return TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      maxLength: maxLength,
      textInputAction: pill ? TextInputAction.send : TextInputAction.search,
      style: const TextStyle(fontSize: 13.5, color: BasmaColors.on),
      decoration: InputDecoration(
        counterText: '',
        isDense: true,
        hintText: hint,
        hintStyle: const TextStyle(color: BasmaColors.mute, fontSize: 13),
        filled: true,
        fillColor: BasmaColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        prefixIcon: pill ? null : const Padding(padding: EdgeInsets.all(14), child: BIcon(BI.search, size: 16, color: BasmaColors.mute)),
        prefixIconConstraints: const BoxConstraints(minWidth: 44),
        enabledBorder: OutlineInputBorder(borderRadius: r, borderSide: const BorderSide(color: BasmaColors.outline)),
        focusedBorder: OutlineInputBorder(borderRadius: r, borderSide: const BorderSide(color: BasmaColors.primary, width: 1.5)),
      ),
    );
  }
}

/// The deep indigo "ink" surface with the ridge motif.
class InkPanel extends StatelessWidget {
  const InkPanel({super.key, required this.child, this.ridgeSize = 360, this.ridgeOffset = const Offset(-130, -60), this.ridgeOpacity = .28, this.radius = 0, this.padding});
  final Widget child;
  final double ridgeSize;
  final Offset ridgeOffset; // offset from top-start (RTL aware is not required: decorative)
  final double ridgeOpacity;
  final double radius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          color: BasmaColors.ink,
          padding: padding,
          child: Stack(children: [
            Positioned(left: ridgeOffset.dx, top: ridgeOffset.dy, child: Ridges(size: ridgeSize, opacity: ridgeOpacity)),
            DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child),
          ]),
        ),
      );
}

/// Circular similarity score ring (`.score`).
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.value, required this.color, this.size = 128, this.label = 'نسبة التطابق'});
  final double value; // 0..100
  final Color color;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          CustomPaint(size: Size.square(size), painter: _RingPainter(value / 100, color)),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${value.round()}%',
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1, color: Colors.white, fontFeatures: kTabular)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xCCFFFFFF))),
          ]),
        ]),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.frac, this.color);
  final double frac;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: 42 * s);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9 * s
      ..color = const Color(0x29FFFFFF);
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9 * s
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * frac.clamp(0, 1), false, p);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.frac != frac || old.color != color;
}

/// Bottom navigation (`.nav`), 3 items for searcher and 5 for admin.
class BNavItem {
  const BNavItem(this.icon, this.label);
  final BI icon;
  final String label;
}

class BBottomNav extends StatelessWidget {
  const BBottomNav({super.key, required this.items, required this.index, required this.onTap});
  final List<BNavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: BasmaColors.surface,
          border: Border(top: BorderSide(color: BasmaColors.outline)),
        ),
        padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + MediaQuery.paddingOf(context).bottom),
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                label: items[i].label,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onTap(i),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 52,
                      height: 28,
                      decoration: BoxDecoration(
                        color: i == index ? BasmaColors.primaryContainer : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: BIcon(items[i].icon, color: i == index ? BasmaColors.primary : BasmaColors.mute),
                    ),
                    const SizedBox(height: 3),
                    Text(items[i].label,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                          color: i == index ? BasmaColors.primary : BasmaColors.mute,
                        )),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

/// Centered loading / empty / error states.
class StateView extends StatelessWidget {
  const StateView.loading({super.key}) : message = null, icon = null, onRetry = null, _loading = true;
  const StateView.message(this.message, {super.key, this.icon = BI.alert, this.onRetry}) : _loading = false;
  final String? message;
  final BI? icon;
  final VoidCallback? onRetry;
  final bool _loading;

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) BIcon(icon!, size: 28, color: BasmaColors.mute),
          const SizedBox(height: 10),
          Text(message ?? '', textAlign: TextAlign.center, style: const TextStyle(color: BasmaColors.mute, fontSize: 13.5)),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            SizedBox(width: 160, child: BButton(label: 'إعادة المحاولة', kind: BtnKind.tone, icon: BI.flip, onPressed: onRetry)),
          ],
        ]),
      ),
    );
  }
}

/// Tabular latin numerals inline.
class Num extends StatelessWidget {
  const Num(this.text, {super.key, this.style, this.ltr = true});
  final String text;
  final TextStyle? style;
  final bool ltr;
  @override
  Widget build(BuildContext context) => Text(text,
      textDirection: ltr ? TextDirection.ltr : null, style: (style ?? const TextStyle()).copyWith(fontFeatures: kTabular));
}

void showSnack(BuildContext context, String msg, {Tone tone = Tone.nt}) {
  final c = toneColors(tone);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: tone == Tone.nt ? BasmaColors.surface : c.bg,
      content: Text(msg, style: TextStyle(color: tone == Tone.nt ? BasmaColors.on : c.fg)),
    ));
}

Future<bool> confirmDialog(BuildContext context, {required String title, required String body, required String confirm, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(children: [
          Expanded(child: BButton(label: 'إلغاء', kind: BtnKind.sec, onPressed: () => Navigator.pop(ctx, false))),
          const SizedBox(width: 10),
          Expanded(child: BButton(label: confirm, kind: danger ? BtnKind.neg : BtnKind.primary, onPressed: () => Navigator.pop(ctx, true))),
        ]),
      ],
    ),
  );
  return r ?? false;
}
