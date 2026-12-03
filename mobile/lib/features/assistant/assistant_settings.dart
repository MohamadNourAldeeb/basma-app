import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/net/api_client.dart';
import '../../core/security/secure_store.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/components.dart';
import '../../core/widgets/icons.dart';

const kDefaultGroqModel = 'llama-3.3-70b-versatile';
const kGroqBase = 'https://api.groq.com/openai/v1';
const kFallbackModels = ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant', 'openai/gpt-oss-120b', 'openai/gpt-oss-20b'];

/// Per-device assistant configuration. The Groq key is only in secure
/// storage and is never sent to the Basma server. Non-secret preferences
/// (enabled, model, data-sharing switch) are in SharedPreferences.
class AssistantConfig extends ChangeNotifier {
  AssistantConfig({SecureStore? store}) : _store = store ?? SecureStore();
  final SecureStore _store;

  bool enabled = false;
  bool sharePersonalData = true;
  String model = kDefaultGroqModel;
  String? keyHint; // last 4 chars, for display only
  bool get hasKey => keyHint != null;
  bool get ready => enabled && hasKey;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    enabled = p.getBool('assistant.enabled') ?? false;
    sharePersonalData = p.getBool('assistant.share_pii') ?? true;
    model = p.getString('assistant.model') ?? kDefaultGroqModel;
    final k = await _store.read(SecureStore.groqKey);
    keyHint = k == null || k.length < 4 ? null : k.substring(k.length - 4);
    notifyListeners();
  }

  Future<String?> readKey() => _store.read(SecureStore.groqKey);

  Future<void> save({required bool enabled, required bool share, required String model, String? newKey, bool clearKey = false}) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('assistant.enabled', enabled);
    await p.setBool('assistant.share_pii', share);
    await p.setString('assistant.model', model);
    if (clearKey) {
      await _store.write(SecureStore.groqKey, null);
      keyHint = null;
    } else if (newKey != null && newKey.isNotEmpty) {
      await _store.write(SecureStore.groqKey, newKey);
      keyHint = newKey.substring(newKey.length - 4);
    }
    this.enabled = enabled;
    sharePersonalData = share;
    this.model = model;
    notifyListeners();
  }
}

String? validateGroqKey(String k) {
  if (!RegExp(r'^gsk_[A-Za-z0-9]{20,200}$').hasMatch(k)) return 'المفتاح غير صالح. مفاتيح Groq تبدأ بـ gsk_';
  return null;
}

Dio groqDio(String key) => Dio(BaseOptions(
      baseUrl: kGroqBase,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 60),
      followRedirects: false,
      headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
    ));

/// Returns the available chat models, throwing an Arabic [ApiException] on failure.
Future<List<String>> testGroqKey(String key) async {
  final dio = groqDio(key);
  try {
    final r = await dio.get<Map<String, dynamic>>('/models');
    final data = r.data?['data'];
    final ids = data is List ? data.whereType<Map>().map((e) => '${e['id']}').toList() : <String>[];
    ids.removeWhere((id) => id.contains('whisper') || id.contains('tts') || id.contains('guard') || id.contains('orpheus'));
    ids.sort();
    return ids;
  } on DioException catch (e) {
    if (e.response?.statusCode == 401) throw const ApiException('المفتاح مرفوض من Groq', code: 'GROQ_401');
    throw mapDioError(e);
  } finally {
    dio.close();
  }
}

/// Screen 14 — إعدادات المساعد.
class AssistantSettingsScreen extends StatefulWidget {
  const AssistantSettingsScreen({super.key});
  @override
  State<AssistantSettingsScreen> createState() => _AssistantSettingsScreenState();
}

class _AssistantSettingsScreenState extends State<AssistantSettingsScreen> {
  final _key = TextEditingController();
  late bool _enabled;
  late bool _share;
  late String _model;
  List<String> _models = kFallbackModels;
  bool _testing = false;
  bool _saving = false;
  bool? _keyOk;
  String? _msg;

  @override
  void initState() {
    super.initState();
    final c = context.read<AssistantConfig>();
    _enabled = c.enabled || !c.hasKey;
    _share = c.sharePersonalData;
    _model = c.model;
  }

  @override
  void dispose() {
    _key.clear();
    _key.dispose();
    super.dispose();
  }

  Future<String?> _currentKey() async {
    final typed = _key.text.trim();
    if (typed.isNotEmpty) return typed;
    return context.read<AssistantConfig>().readKey();
  }

  Future<void> _test() async {
    final k = await _currentKey();
    if (k == null) {
      setState(() {
        _keyOk = false;
        _msg = 'أدخل مفتاح Groq أولاً';
      });
      return;
    }
    final err = validateGroqKey(k);
    if (err != null) {
      setState(() {
        _keyOk = false;
        _msg = err;
      });
      return;
    }
    setState(() => _testing = true);
    try {
      final models = await testGroqKey(k);
      setState(() {
        _keyOk = true;
        _msg = null;
        if (models.isNotEmpty) _models = models;
        if (!_models.contains(_model)) _models = [_model, ..._models];
      });
    } on ApiException catch (e) {
      setState(() {
        _keyOk = false;
        _msg = e.message;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final typed = _key.text.trim();
    if (typed.isNotEmpty) {
      final err = validateGroqKey(typed);
      if (err != null) {
        setState(() {
          _keyOk = false;
          _msg = err;
        });
        return;
      }
    }
    setState(() => _saving = true);
    await context.read<AssistantConfig>().save(enabled: _enabled, share: _share, model: _model, newKey: typed.isEmpty ? null : typed);
    _key.clear();
    if (mounted) {
      showSnack(context, 'تم الحفظ', tone: Tone.ok);
      Navigator.of(context).pop();
    }
  }

  Future<void> _removeKey() async {
    final go = await confirmDialog(context, title: 'حذف المفتاح', body: 'سيُحذف مفتاح Groq من هذا الجهاز.', confirm: 'حذف', danger: true);
    if (!go || !mounted) return;
    await context.read<AssistantConfig>().save(enabled: false, share: _share, model: _model, clearKey: true);
    if (mounted) setState(() => _enabled = false);
  }

  Future<void> _pickModel() async {
    final m = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 8), children: [
          for (final m in _models)
            ListTile(
              title: Text(m, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 13.5)),
              selected: m == _model,
              onTap: () => Navigator.pop(ctx, m),
            ),
        ]),
      ),
    );
    if (m != null) setState(() => _model = m);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.watch<AssistantConfig>();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          BAppBar(
            leading: const BackBtn(),
            title: 'إعدادات المساعد',
            actions: [if (cfg.hasKey) IconBtn(BI.trash, tooltip: 'حذف المفتاح', onTap: _removeKey)],
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), children: [
              BCard(
                child: KvRow(
                  label: 'تفعيل المساعد على هذا الجهاز',
                  boldLabel: true,
                  trailing: BSwitch(value: _enabled, onChanged: (v) => setState(() => _enabled = v)),
                ),
              ),
              const SizedBox(height: 11),
              BField(
                label: 'مفتاح Groq API',
                controller: _key,
                ltr: true,
                obscure: true,
                hint: cfg.hasKey ? 'gsk_••••••••••••••${cfg.keyHint}' : 'gsk_…',
                maxLength: 220,
              ),
              const SizedBox(height: 11),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('النموذج', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: BasmaColors.mute)),
                const SizedBox(height: 5),
                Material(
                  color: BasmaColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(BasmaRadius.sm),
                    side: const BorderSide(color: BasmaColors.outline, width: 1.5),
                  ),
                  child: InkWell(
                    onTap: _pickModel,
                    borderRadius: BorderRadius.circular(BasmaRadius.sm),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 46),
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      child: Row(children: [
                        Expanded(child: Text(_model, textDirection: TextDirection.ltr, textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                        const SizedBox(width: 8),
                        const RotatedBox(quarterTurns: 3, child: BIcon(BI.fwd, size: 16, color: BasmaColors.mute)),
                      ]),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 11),
              BButton(label: 'اختبار المفتاح', kind: BtnKind.tone, icon: BI.flip, loading: _testing, onPressed: _test),
              if (_keyOk == true) ...[
                const SizedBox(height: 11),
                const MsgBanner(tone: Tone.ok, title: 'المفتاح يعمل', body: 'يُحفظ في التخزين الآمن لهذا الجهاز فقط.'),
              ],
              if (_keyOk == false) ...[
                const SizedBox(height: 11),
                MsgBanner(tone: Tone.er, title: 'المفتاح لا يعمل', body: _msg),
              ],
              const SizedBox(height: 11),
              const SectHeader('ما يُرسل إلى Groq'),
              const SizedBox(height: 11),
              CardList(children: [
                KvRow(label: 'أسماء وبيانات الأشخاص', trailing: BSwitch(value: _share, onChanged: (v) => setState(() => _share = v))),
                const KvRow(label: 'صور الوجوه والبصمات', trailing: StatusPill('لا تُرسل أبداً', tone: Tone.pl)),
              ]),
              if (!_share)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('عند الإيقاف يقتصر المساعد على الأعداد والإحصاءات وشرح طريقة الاستخدام.',
                      style: TextStyle(fontSize: 11.5, color: BasmaColors.mute)),
                ),
            ]),
          ),
          CtaBar(children: [BButton(label: 'حفظ', loading: _saving, onPressed: _save)]),
        ]),
      ),
    );
  }
}
