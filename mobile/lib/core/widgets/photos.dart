import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../state/session.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// Downscales to a 1280px long side, applies EXIF orientation, strips all
/// metadata (GPS etc.) and re-encodes as JPEG. Runs off the UI thread.
Future<Uint8List> prepareUpload(Uint8List raw) => compute(_prepare, raw);

Uint8List _prepare(Uint8List raw) {
  final decoded = img.decodeImage(raw);
  if (decoded == null) throw const FormatException('INVALID_IMAGE');
  var im = img.bakeOrientation(decoded);
  const maxSide = 1280;
  if (im.width > maxSide || im.height > maxSide) {
    im = im.width >= im.height
        ? img.copyResize(im, width: maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(im, height: maxSide, interpolation: img.Interpolation.average);
  }
  im.exif = img.ExifData();
  return img.encodeJpg(im, quality: 88);
}

/// Reads a picked/captured file into memory and deletes the temp file so the
/// photo is not kept on disk.
Future<Uint8List> readAndDiscard(XFile f) async {
  final bytes = await f.readAsBytes();
  try {
    final file = File(f.path);
    if (await file.exists()) await file.delete();
  } catch (_) {}
  return bytes;
}

Future<Uint8List?> pickFromGallery() async {
  final f = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
  if (f == null) return null;
  return readAndDiscard(f);
}

Future<Uint8List?> pickFromCamera({bool front = false}) async {
  // Desktop (Windows) image_picker has no camera source: fall back to a file.
  if (!(Platform.isAndroid || Platform.isIOS)) return pickFromGallery();
  final f = await ImagePicker().pickImage(
    source: ImageSource.camera,
    preferredCameraDevice: front ? CameraDevice.front : CameraDevice.rear,
    requestFullMetadata: false,
  );
  if (f == null) return null;
  return readAndDiscard(f);
}

const _phGradients = [
  [Color(0xFFC9CBEE), Color(0xFF9A9DD6)],
  [Color(0xFFECD9C4), Color(0xFFCFAE8C)],
  [Color(0xFFC5E3DC), Color(0xFF8FBFB4)],
];

/// `.ph` — a protected photo loaded with the user's token, or the design's
/// gradient silhouette placeholder while loading / when absent.
class AuthPhoto extends StatelessWidget {
  const AuthPhoto({super.key, required this.url, this.size, this.radius = BasmaRadius.sm, this.circle = false, this.seed = 0, this.border, this.memory});
  final String? url;
  final double? size;
  final double radius;
  final bool circle;
  final int seed;
  final BoxBorder? border;
  final Uint8List? memory;

  @override
  Widget build(BuildContext context) {
    final g = _phGradients[seed.abs() % _phGradients.length];
    Widget placeholder() => Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: const Alignment(-.3, -1), end: const Alignment(.3, 1), colors: g),
          ),
          alignment: Alignment.bottomCenter,
          child: const FractionallySizedBox(widthFactor: .74, heightFactor: .74, child: FaceSilhouette()),
        );

    Widget content;
    if (memory != null) {
      content = Image.memory(memory!, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (url == null || url!.isEmpty) {
      content = placeholder();
    } else {
      final s = context.read<Session>();
      content = FutureBuilder<Uint8List>(
        future: s.photos.get('${s.serverUrl}|$url', () => s.api.c.bytes(url!)),
        builder: (c, snap) => snap.hasData
            ? Image.memory(snap.data!, fit: BoxFit.cover, gaplessPlayback: true)
            : placeholder(),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
        border: border,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(circle ? 999 : radius),
        child: AspectRatio(aspectRatio: 1, child: content),
      ),
    );
  }
}
