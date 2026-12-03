import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/net/api_client.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/photos.dart';
import '../../state/session.dart';
import 'search_result_screen.dart';

/// Screen 3 — البحث (live camera on the ink surface).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.active});
  final bool active;
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

enum _Light { unknown, good, dark, bright }

class _SearchScreenState extends State<SearchScreen> with WidgetsBindingObserver {
  CameraController? _cam;
  List<CameraDescription> _cams = [];
  int _camIndex = 0;
  bool _busy = false;
  String? _camError;
  _Light _light = _Light.unknown;
  DateTime _lastSample = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _initCamera();
  }

  @override
  void didUpdateWidget(SearchScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _initCamera();
    if (!widget.active && old.active) _disposeCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed && widget.active && ModalRoute.of(context)?.isCurrent == true) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeCamera();
    super.dispose();
  }

  Future<void> _initCamera() async {
    if (_cam != null) return;
    try {
      if (_cams.isEmpty) {
        _cams = await availableCameras();
        final back = _cams.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
        _camIndex = back < 0 ? 0 : back;
      }
      if (_cams.isEmpty) throw CameraException('none', 'no camera');
      final c = CameraController(_cams[_camIndex], ResolutionPreset.high, enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
      _cam = c;
      await c.initialize();
      if (!mounted || _cam != c) return;
      try {
        await c.startImageStream(_sampleLight);
      } catch (_) {}
      setState(() => _camError = null);
    } on CameraException catch (e) {
      _cam = null;
      if (mounted) {
        setState(() => _camError = e.code.contains('Access') || e.code.contains('ermission')
            ? 'لم يُسمح باستخدام الكاميرا. فعّل الإذن من إعدادات الجهاز أو اختر صورة من المعرض.'
            : 'تعذّر تشغيل الكاميرا. يمكنك اختيار صورة من المعرض.');
      }
    }
  }

  Future<void> _disposeCamera() async {
    final c = _cam;
    _cam = null;
    if (c == null) return;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    await c.dispose();
    if (mounted) setState(() {});
  }

  /// Rough lighting estimate from the luminance plane, sampled twice a second.
  void _sampleLight(CameraImage img) {
    final now = DateTime.now();
    if (now.difference(_lastSample).inMilliseconds < 500) return;
    _lastSample = now;
    final p = img.planes.first.bytes;
    final isBgra = img.format.group == ImageFormatGroup.bgra8888;
    var sum = 0, n = 0;
    final step = isBgra ? 4 * 97 : 97;
    for (var i = 0; i + 2 < p.length; i += step) {
      sum += isBgra ? ((p[i] + p[i + 1] * 2 + p[i + 2]) >> 2) : p[i];
      n++;
    }
    if (n == 0) return;
    final mean = sum / n;
    final l = mean < 55 ? _Light.dark : (mean > 210 ? _Light.bright : _Light.good);
    if (l != _light && mounted) setState(() => _light = l);
  }

  Future<void> _flip() async {
    if (_cams.length < 2 || _busy) return;
    final dir = _cams[_camIndex].lensDirection;
    final next = _cams.indexWhere((c) => c.lensDirection != dir);
    await _disposeCamera();
    _camIndex = next < 0 ? (_camIndex + 1) % _cams.length : next;
    await _initCamera();
  }

  Future<void> _capture() async {
    final c = _cam;
    if (c == null || !c.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
      final f = await c.takePicture();
      final raw = await readAndDiscard(f);
      await _run(raw);
    } on CameraException {
      if (mounted) showSnack(context, 'تعذّر التقاط الصورة', tone: Tone.er);
    } finally {
      if (mounted) setState(() => _busy = false);
      if (_cam == c && !c.value.isStreamingImages) {
        try {
          await c.startImageStream(_sampleLight);
        } catch (_) {}
      }
    }
  }

  Future<void> _gallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final raw = await pickFromGallery();
      if (raw != null) await _run(raw);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(Uint8List raw) async {
    final s = context.read<Session>();
    Uint8List jpeg;
    try {
      jpeg = await prepareUpload(raw);
    } catch (_) {
      if (mounted) showSnack(context, 'الصورة غير صالحة أو تالفة', tone: Tone.er);
      return;
    }
    try {
      final r = await s.api.search(jpeg);
      if (!mounted) return;
      await _disposeCamera();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SearchResultScreen(result: r, probe: jpeg)));
      if (mounted && widget.active) _initCamera();
    } on ApiException catch (e) {
      if (mounted) _showImageError(e);
    }
  }

  void _showImageError(ApiException e) {
    final hint = switch (e.code) {
      'NO_FACE' => 'لم يُعثر على وجه في الصورة.',
      'FACE_TOO_SMALL' => 'الوجه صغير جداً. اقترب أكثر من الشخص.',
      'BLURRY' => 'الصورة غير واضحة. ثبّت الهاتف وأعد الالتقاط.',
      'BAD_POSE' => 'الوجه مائل بشدة. اطلب من الشخص النظر إلى الكاميرا.',
      'INVALID_IMAGE' => 'الصورة غير صالحة.',
      'LOW_CONFIDENCE' => 'الوجه غير واضح بما يكفي. أعد الالتقاط بإضاءة أفضل.',
      _ => null,
    };
    showSnack(context, hint ?? e.message, tone: Tone.er);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final c = _cam;
    final (lightText, lightIcon) = switch (_light) {
      _Light.good => ('الإضاءة جيدة', BI.check),
      _Light.dark => ('الإضاءة ضعيفة', BI.alert),
      _Light.bright => ('الإضاءة قوية جداً', BI.alert),
      _Light.unknown => (null, BI.check),
    };
    return InkPanel(
      ridgeSize: 0,
      child: Stack(children: [
        Column(children: [
          SizedBox(height: top),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
            child: Row(children: [
              const Expanded(child: Text('بحث جديد', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600))),
              if (lightText != null)
                StatusPill(lightText,
                    tone: _light == _Light.good ? Tone.ok : Tone.wn,
                    icon: lightIcon,
                    bg: _light == _Light.good ? const Color(0x24FFFFFF) : null,
                    fg: _light == _Light.good ? Colors.white : null),
            ]),
          ),
          Expanded(
            child: Stack(alignment: Alignment.center, children: [
              const Ridges(size: 330, opacity: .16),
              Container(
                width: 158 * 1.25,
                height: 206 * 1.25,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.all(Radius.elliptical(158 * 1.25 / 2, 206 * 1.25 / 2)),
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [BoxShadow(color: Color(0x478F93FF), spreadRadius: 6)],
                ),
                child: ClipOval(
                  child: c != null && c.value.isInitialized
                      ? FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: c.value.previewSize?.height ?? 300,
                            height: c.value.previewSize?.width ?? 400,
                            child: CameraPreview(c),
                          ),
                        )
                      : Container(
                          color: BasmaColors.ink,
                          alignment: Alignment.bottomCenter,
                          child: const FractionallySizedBox(
                              widthFactor: .92, heightFactor: .82, child: FaceSilhouette(color: Color(0x29FFFFFF))),
                        ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
            child: Text(_camError ?? 'ضع الوجه داخل الإطار وانظر إلى الكاميرا',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: _camError != null ? BasmaColors.warning : const Color(0xD9FFFFFF))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(34, 0, 34, 18),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _SideBtn(icon: BI.img, label: 'المعرض', onTap: _busy ? null : _gallery),
              Semantics(
                button: true,
                label: 'التقاط',
                child: GestureDetector(
                  onTap: c == null || _busy ? null : _capture,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                    alignment: Alignment.center,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: c == null ? const Color(0x66FFFFFF) : Colors.white),
                    ),
                  ),
                ),
              ),
              _SideBtn(icon: BI.flip, label: 'قلب', onTap: _cams.length < 2 || _busy ? null : _flip),
            ]),
          ),
        ]),
        if (_busy)
          Positioned.fill(
            child: Container(
              color: const Color(0x991C1E5E),
              alignment: Alignment.center,
              child: const Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 14),
                Text('جارٍ البحث…', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _SideBtn extends StatelessWidget {
  const _SideBtn({required this.icon, required this.label, this.onTap});
  final BI icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          IconBtn(icon, glass: true, size: 46, onTap: onTap, tooltip: label),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11)),
        ]),
      );
}
