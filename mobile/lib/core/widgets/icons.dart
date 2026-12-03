import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The exact icon set from the approved design (24x24, stroke 1.75, round caps).
enum BI {
  scan, clock, user, home, users, list, more, plus, check, x, cam, img, alert,
  search, back, fwd, eye, eyeOff, cal, tel, id, note, flip, shield, trash, uplus,
  edit, server, send, key, logout, sparkle,
}

const _paths = <BI, String>{
  BI.scan: '<path d="M3 7V5a2 2 0 0 1 2-2h2M17 3h2a2 2 0 0 1 2 2v2M21 17v2a2 2 0 0 1-2 2h-2M7 21H5a2 2 0 0 1-2-2v-2M8 14s1.5 2 4 2 4-2 4-2M9 9h.01M15 9h.01"/>',
  BI.clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  BI.user: '<path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/>',
  BI.home: '<path d="M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-7H9v7H4a1 1 0 0 1-1-1z"/>',
  BI.users: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>',
  BI.list: '<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>',
  BI.more: '<circle cx="5" cy="12" r="1.3"/><circle cx="12" cy="12" r="1.3"/><circle cx="19" cy="12" r="1.3"/>',
  BI.plus: '<path d="M12 5v14M5 12h14"/>',
  BI.check: '<path d="M20 6 9 17l-5-5"/>',
  BI.x: '<path d="M18 6 6 18M6 6l12 12"/>',
  BI.cam: '<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3z"/><circle cx="12" cy="13" r="3"/>',
  BI.img: '<rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="9" cy="9" r="2"/><path d="m21 15-3.1-3.1a2 2 0 0 0-2.8 0L6 21"/>',
  BI.alert: '<path d="m21.7 18-8-14a2 2 0 0 0-3.4 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.7-3zM12 9v4M12 17h.01"/>',
  BI.search: '<circle cx="11" cy="11" r="7"/><path d="m21 21-4.3-4.3"/>',
  BI.back: '<path d="m9 18 6-6-6-6"/>',
  BI.fwd: '<path d="m15 18-6-6 6-6"/>',
  BI.eye: '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
  BI.eyeOff: '<path d="M9.88 9.88a3 3 0 1 0 4.24 4.24M10.73 5.08A10.4 10.4 0 0 1 12 5c7 0 10 7 10 7a13.2 13.2 0 0 1-1.67 2.68M6.61 6.61A13.5 13.5 0 0 0 2 12s3 7 10 7a9.7 9.7 0 0 0 5.39-1.61M2 2l20 20"/>',
  BI.cal: '<rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/>',
  BI.tel: '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2z"/>',
  BI.id: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M6 10h4M6 14h2M14 10h4M14 14h4"/>',
  BI.note: '<path d="M14 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9zM14 3v6h6M8 13h8M8 17h5"/>',
  BI.flip: '<path d="M3 12a9 9 0 0 1 15-6.7L21 8M21 3v5h-5M21 12a9 9 0 0 1-15 6.7L3 16M3 21v-5h5"/>',
  BI.shield: '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>',
  BI.trash: '<path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/>',
  BI.uplus: '<path d="M15 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="8.5" cy="7" r="4"/><path d="M19 8v6M22 11h-6"/>',
  BI.edit: '<path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z"/>',
  BI.server: '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/>',
  BI.send: '<path d="M22 2 11 13M22 2l-7 20-4-9-9-4z"/>',
  BI.key: '<circle cx="7.5" cy="15.5" r="4.5"/><path d="M10.7 12.3 21 2M17 6l3 3M14 9l2 2"/>',
  BI.logout: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>',
  BI.sparkle: '<path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8zM19 17l.7 2 2 .7-2 .7-.7 2-.7-2-2-.7 2-.7z"/>',
};

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

class BIcon extends StatelessWidget {
  const BIcon(this.icon, {super.key, this.size = 20, this.color, this.strokeWidth});

  final BI icon;
  final double size;
  final Color? color;
  final double? strokeWidth;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? Colors.white;
    final sw = strokeWidth ?? (size <= 14 ? 2.2 : 1.75);
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" '
        'stroke="${_hex(c)}" stroke-opacity="${(c.a).toStringAsFixed(3)}" stroke-width="$sw" '
        'stroke-linecap="round" stroke-linejoin="round">${_paths[icon]}</svg>';
    return SizedBox(
      width: size,
      height: size,
      child: SvgPicture.string(svg, width: size, height: size, excludeFromSemantics: true),
    );
  }
}

/// Basma logo (fingerprint arcs), from the design `#logo` symbol.
class BasmaLogo extends StatelessWidget {
  const BasmaLogo({super.key, this.size = 46});
  final double size;

  static const _svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40"><g fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round">'
      '<path d="M20 21v7"/><path d="M14.5 27c1-2 1.3-4 1.3-6a4.2 4.2 0 0 1 8.4 0c0 3-.4 5.7-1.3 8"/>'
      '<path d="M9.5 23.5c.5-1 .7-1.8.7-2.8a9.8 9.8 0 0 1 19.6 0c0 2-.2 4-.7 6"/><path d="M8 15a13.5 13.5 0 0 1 24 0" stroke="#8f93ff"/></g></svg>';

  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(_svg, width: size, height: size, semanticsLabel: 'بصمة');
}

/// The fingerprint ridge motif (`#ridges`), drawn as a decorative layer.
class Ridges extends StatelessWidget {
  const Ridges({super.key, required this.size, this.opacity = .28});
  final double size;
  final double opacity;

  static const _svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200"><g fill="none" stroke="#8f93ff" stroke-width="1.4" stroke-linecap="round">'
      '<circle cx="100" cy="100" r="14" stroke-dasharray="60 28"/><circle cx="100" cy="100" r="28" stroke-dasharray="110 30 20 16"/>'
      '<circle cx="100" cy="100" r="42" stroke-dasharray="70 22 130 40"/><circle cx="100" cy="100" r="56" stroke-dasharray="200 36 60 24"/>'
      '<circle cx="100" cy="100" r="70" stroke-dasharray="120 30 220 40"/><circle cx="100" cy="100" r="84" stroke-dasharray="300 50 90 30"/>'
      '<circle cx="100" cy="100" r="98" stroke-dasharray="160 44 280 60"/></g></svg>';

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Opacity(
          opacity: opacity,
          child: SvgPicture.string(_svg, width: size, height: size, excludeFromSemantics: true),
        ),
      );
}

/// Placeholder face silhouette (`#face`) used when there is no photo.
class FaceSilhouette extends StatelessWidget {
  const FaceSilhouette({super.key, this.color = const Color(0xEBF4F4FA)});
  final Color color;

  @override
  Widget build(BuildContext context) {
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="${_hex(color)}" fill-opacity="${color.a.toStringAsFixed(3)}">'
        '<circle cx="12" cy="8.5" r="4.6"/><path d="M2.5 24c.8-6 4.5-9 9.5-9s8.7 3 9.5 9z"/></g></svg>';
    return SvgPicture.string(svg, fit: BoxFit.contain, excludeFromSemantics: true);
  }
}
