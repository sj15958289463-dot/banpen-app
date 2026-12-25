part of '../main.dart';

// ---------- 工具页 ----------

class ToolsPage extends StatelessWidget {
  final AppStore store;
  const ToolsPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    Widget tool(IconData icon, String title, String sub, VoidCallback onTap) {
      return GlassCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 34, color: kOrangeDark),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              sub,
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
      children: [
        const Text(
          '工具',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: kInk,
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: MediaQuery.of(context).size.width > 700 ? 3 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 158,
          children: [
            tool(Icons.warning_amber, '故障码查询', '内置 394 条通用码，离线能查', () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => FaultPage(store: store)),
              );
            }),
            tool(Icons.document_scanner, '扫车牌', '拍照识别车牌开单', () async {
              final plate = await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => const ScanPlatePage()),
              );
              if (plate != null && context.mounted) {
                final draft = Rec(type: 'repair', plate: plate);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RecDetailPage(store: store, draft: draft),
                  ),
                );
              }
            }),
            tool(
              Icons.qr_code_scanner,
              '扫车架号',
              '条码/拍照识别 VIN，离线解厂家年款',
              () async {
                final vin = await Navigator.push<String>(
                  context,
                  MaterialPageRoute(builder: (_) => const VinScanPage()),
                );
                if (vin != null && context.mounted) {
                  toast(context, '$vin\n${vinOfflineInfo(vin) ?? ''}');
                }
              },
            ),
            tool(Icons.image_search, '配件图查询', '按车型+配件跳网页查图', () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PartsPage()),
              );
            }),
          ],
        ),
        const SizedBox(height: 12),
        const GlassCard(
          child: Text(
            '小提示：照片点开大图后，点图片任意位置可以加标记（卡扣位置、损伤处），'
            '标记会跟着单子一起同步。客户扫码看进度在每张维修单里，价格成本不会出现在客户页面。',
          ),
        ),
      ],
    );
  }
}

// ---------- 故障码 ----------

class FaultPage extends StatefulWidget {
  final AppStore store;
  final bool pickMode;
  const FaultPage({super.key, required this.store, this.pickMode = false});
  @override
  State<FaultPage> createState() => _FaultPageState();
}

class _FaultPageState extends State<FaultPage> {
  final _searchC = TextEditingController();

  @override
  void dispose() {
    _searchC.dispose();
    super.dispose();
  }

  Future<Rec?> _pickRepair() async {
    final repairs = widget.store.repairs;
    if (repairs.isEmpty) {
      toast(context, '还没有零售维修单，先建一张单再记录故障码');
      return null;
    }
    return showDialog<Rec>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('记到哪张维修单？'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final r in repairs.take(20))
                ListTile(
                  title: Text('${r.plate} ${r.model}'),
                  subtitle: Text(fmtDate(r.date)),
                  onTap: () => Navigator.pop(c, r),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(FaultInfo f) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${f.code} ${f.title}'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '分类：${f.category}',
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 10),
              const Text('可能原因', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(f.causes),
              const SizedBox(height: 10),
              const Text('检查顺序', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(f.checks),
              const SizedBox(height: 10),
              const Text('相关部件', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(f.parts),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('关闭'),
          ),
          OutlinedButton(
            onPressed: () async {
              Navigator.pop(c);
              final r = await _pickRepair();
              if (r == null || !mounted) return;
              final copy = r.clone();
              copy.items.add(
                Item(
                  part: f.parts.split('/').first,
                  name: '检查/维修（${f.code}）',
                  price: 0,
                  createdAt: DateTime.now(),
                ),
              );
              await widget.store.upsert(copy);
              if (mounted) toast(context, '已把相关部件加到 ${r.plate} 的项目里，价格记得填');
            },
            child: const Text('相关部件加为项目'),
          ),
          FilledButton(
            onPressed: () async {
              if (widget.pickMode) {
                Navigator.pop(c);
                Navigator.pop(context, f);
              } else {
                Navigator.pop(c);
                final r = await _pickRepair();
                if (r == null || !mounted) return;
                final copy = r.clone();
                copy.faults.add(FaultRec(code: f.code, title: f.title));
                await widget.store.upsert(copy);
                if (mounted) toast(context, '已记录到 ${r.plate}');
              }
            },
            child: const Text('记录到维修单'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchC.text.trim().toUpperCase();
    final list = q.isEmpty
        ? kFaults.take(60).toList()
        : kFaults
            .where(
              (f) =>
                  f.code.contains(q) ||
                  f.title.contains(_searchC.text.trim()) ||
                  f.category.contains(_searchC.text.trim()),
            )
            .take(120)
            .toList();
    final looksLikeCode = RegExp(r'^[PBCU][0-9A-F]{3,4}$').hasMatch(q);
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 14, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back),
                    ),
                    const Expanded(
                      child: Text(
                        '故障码查询',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TextField(
                  controller: _searchC,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: '输入故障码如 P0171，或搜「失火」「氧传感器」',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.85),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (looksLikeCode && list.isEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '内置通用码库里没有 $q，可能是厂家专用码。'
                    '先按系统分类查供电、接地、插头和通讯，电压低时先充电再清码复读。',
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 30),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final f = list[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        onTap: () => _showDetail(f),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: kOrange.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                f.code,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: kOrangeDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                f.title,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                            Text(
                              f.category,
                              style: const TextStyle(
                                color: Colors.black45,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- OCR / 扫车牌 / 扫 VIN ----------

const MethodChannel _visionOcrChannel = MethodChannel('xiuche/vision_ocr');

Future<String> ocrImageFile(String path) async {
  // iOS 用苹果原生 Vision 识别（之前原生版能自动扫车牌就是靠它），
  // ML Kit 中文模型在这台 iPhone 上认不出；Vision 失败/空结果再回退 ML Kit。
  if (Platform.isIOS) {
    try {
      final text = await _visionOcrChannel.invokeMethod<String>(
        'recognizeText',
        {'path': path},
      );
      if (text != null && text.trim().isNotEmpty) return text;
    } catch (_) {
      // 原生通道不可用时静默回退下面的 ML Kit，不打断识别流程
    }
  }
  final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    if (result.text.trim().isNotEmpty) return result.text;
  } finally {
    await recognizer.close();
  }
  // 中文识别没出字时，再用拉丁字母识别兜底（车牌后半截是字母数字）
  final latin = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await latin.processImage(InputImage.fromFilePath(path));
    return result.text;
  } finally {
    await latin.close();
  }
}

/// iOS 原生 VisionKit 实时扫描（旧原生版自动扫车牌就是这个）：
/// 打开相机对准车牌/VIN，识别到自动返回 {value, corrected}；
/// 用户取消返回 null；不可用抛 PlatformException，调用方回退拍照 OCR。
Future<Map<dynamic, dynamic>?> liveScanIos(String mode) async {
  final r = await _visionOcrChannel.invokeMethod<Map<dynamic, dynamic>>(
    'scanLive',
    {'mode': mode},
  );
  return r;
}

class ScanPlatePage extends StatefulWidget {
  const ScanPlatePage({super.key});
  @override
  State<ScanPlatePage> createState() => _ScanPlatePageState();
}

class _ScanPlatePageState extends State<ScanPlatePage> {
  final _plateC = TextEditingController();
  List<String> _candidates = const [];
  bool _busy = false;
  bool _liveBusy = false;
  String _msg = '拍一张车牌照片，或从相册选，识别后可改';

  @override
  void initState() {
    super.initState();
    // iOS 进入页面自动打开相机实时扫（旧原生版那种），取消后停在本页
    if (Platform.isIOS) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _liveScan());
    }
  }

  @override
  void dispose() {
    _plateC.dispose();
    super.dispose();
  }

  Future<void> _liveScan() async {
    if (_liveBusy || _busy) return;
    setState(() {
      _liveBusy = true;
      _msg = '把车牌对准框内，识别到自动填入';
    });
    try {
      final r = await liveScanIos('plate');
      if (!mounted) return;
      final value = (r?['value'] as String?)?.trim() ?? '';
      if (value.isEmpty) {
        setState(() => _msg = '已取消自动扫。点「打开相机自动扫」重试，或拍照/相册/手填');
        return;
      }
      setState(() {
        _candidates = [value];
        _plateC.text = value;
        _msg = '已识别 $value，自动填入…';
      });
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (mounted) Navigator.pop(context, value);
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _msg = '${e.message ?? '实时扫描不可用'}。可以拍照识别、相册选图或手填');
      }
    } catch (e) {
      if (mounted) setState(() => _msg = '自动扫失败：$e，可以拍照识别或手填');
    } finally {
      if (mounted) setState(() => _liveBusy = false);
    }
  }

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _busy = true;
      _msg = '识别中…';
    });
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 3000,
        imageQuality: 95,
      );
      if (picked == null) {
        setState(() {
          _busy = false;
          _msg = '拍一张车牌照片，或从相册选，识别后可改';
        });
        return;
      }
      final text = await ocrImageFile(picked.path);
      final found = extractPlates(text);
      setState(() {
        _candidates = found;
        if (found.isNotEmpty) _plateC.text = found.first;
        _msg = found.isEmpty
            ? '没认出车牌。识别到的文字是「${text.trim().isEmpty ? '（空）' : text.trim()}」，'
                '换个角度拍清楚点，或在下面手填'
            : isValidPlate(found.first)
                ? '已识别 ${found.first}，自动填入…'
                : '认出 ${found.length} 个候选，核对一下对不对';
      });
      // 识别到标准车牌就自动填入返回，不用再点确认
      if (found.isNotEmpty && isValidPlate(found.first)) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (mounted) Navigator.pop(context, found.first);
      }
    } catch (e) {
      setState(() => _msg = '识别失败：$e，可以手填车牌');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Text(
                    '扫车牌',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_msg, style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 14),
                    if (Platform.isIOS) ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: (_busy || _liveBusy) ? null : _liveScan,
                          icon: const Icon(Icons.document_scanner),
                          label: const Text('打开相机自动扫车牌'),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                _busy ? null : () => _pick(ImageSource.camera),
                            icon: const Icon(Icons.photo_camera),
                            label: const Text('拍照识别'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                _busy ? null : () => _pick(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library),
                            label: const Text('相册选图'),
                          ),
                        ),
                      ],
                    ),
                    if (_busy)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: LinearProgressIndicator(),
                      ),
                    if (_candidates.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final p in _candidates)
                            ChoiceChip(
                              label: Text(p),
                              selected: _plateC.text == p,
                              onSelected: (_) =>
                                  setState(() => _plateC.text = p),
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.92,
                              ),
                              selectedColor: const Color(0xFFFFE0B8),
                              showCheckmark: false,
                              side: BorderSide(
                                color: _plateC.text == p
                                    ? kOrangeDark
                                    : const Color(0xFFB9C6CF),
                                width: _plateC.text == p ? 1.6 : 1,
                              ),
                              labelStyle: TextStyle(
                                color: kInk,
                                fontSize: 16,
                                fontWeight: _plateC.text == p
                                    ? FontWeight.w900
                                    : FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    LabeledField('车牌号（可改）', _plateC, hint: '如 浙B68SL5'),
                    if (_plateC.text.trim().isNotEmpty &&
                        !isValidPlate(_plateC.text))
                      const Text(
                        '这个车牌格式看着不对，核对省份简称和位数',
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          final plate = normalizePlateText(_plateC.text);
                          if (plate.isEmpty) {
                            toast(context, '先拍或填车牌号');
                            return;
                          }
                          Navigator.pop(context, plate);
                        },
                        child: const Text('就用这个车牌'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VinScanPage extends StatefulWidget {
  const VinScanPage({super.key});
  @override
  State<VinScanPage> createState() => _VinScanPageState();
}

class _VinScanPageState extends State<VinScanPage> {
  final _vinC = TextEditingController();
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    formats: const [
      BarcodeFormat.code39,
      BarcodeFormat.code128,
      BarcodeFormat.qrCode,
      BarcodeFormat.dataMatrix,
      BarcodeFormat.code93,
      BarcodeFormat.pdf417,
    ],
  );
  bool _busy = false;
  bool _liveBusy = false;
  String _msg = '把车架号条码对准框里，或拍照识别铭牌';

  @override
  void initState() {
    super.initState();
    // iOS 进入页面自动打开相机实时扫 VIN 文字/条码，取消后停在本页
    if (Platform.isIOS) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _liveScan());
    }
  }

  @override
  void dispose() {
    _vinC.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _liveScan() async {
    if (_liveBusy || _busy) return;
    setState(() {
      _liveBusy = true;
      _msg = '把车架号对准框内，识别到自动填入';
    });
    try {
      final r = await liveScanIos('vin');
      if (!mounted) return;
      final value = (r?['value'] as String?)?.trim() ?? '';
      if (value.isEmpty) {
        setState(() => _msg = '已取消自动扫。点「打开相机自动扫」重试，或拍照/相册/手填');
        return;
      }
      _setVin(value, corrected: r?['corrected'] == true);
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _msg = '${e.message ?? '实时扫描不可用'}。可以拍照识别铭牌、相册选图或手填');
      }
    } catch (e) {
      if (mounted) setState(() => _msg = '自动扫失败：$e，可以拍照识别或手填');
    } finally {
      if (mounted) setState(() => _liveBusy = false);
    }
  }

  void _setVin(String vin, {bool corrected = false}) {
    setState(() {
      _vinC.text = vin;
      _msg =
          corrected ? '识别时有 O/I/Q，已自动纠错，请逐字核对后点「就用这个 VIN」' : '已识别 $vin，自动填入…';
    });
    // 识别到标准 17 位 VIN 自动填入返回；纠错过的停下来核对
    if (!corrected && isValidVin(vin)) {
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (mounted) Navigator.pop(context, vin);
      });
    }
  }

  Future<void> _photoOcr([ImageSource source = ImageSource.camera]) async {
    setState(() {
      _busy = true;
      _msg = '识别中…';
    });
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 3000,
        imageQuality: 95,
      );
      if (picked == null) {
        setState(() => _msg = '把车架号条码对准框里，或拍照识别铭牌');
        return;
      }
      final text = await ocrImageFile(picked.path);
      final found = extractVin(text);
      if (found == null) {
        // 没凑满 17 位也把最长的一串字母数字填进去，方便对照补改
        final runs = RegExp(r'[A-Za-z0-9]{10,}')
            .allMatches(text.replaceAll(RegExp(r'[\s\-·.]'), ''))
            .map((m) => m.group(0)!.toUpperCase())
            .toList()
          ..sort((a, b) => b.length.compareTo(a.length));
        setState(() {
          if (runs.isNotEmpty) _vinC.text = runs.first;
          _msg =
              '没认全 17 位。识别到的文字是「${text.trim().isEmpty ? '（空）' : text.trim()}」，'
              '已把最长一串填进框里，对照铭牌补改，或拍近一点再试';
        });
      } else {
        _setVin(found.$1, corrected: found.$2);
      }
    } catch (e) {
      setState(() => _msg = '识别失败：$e，可以手填');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info =
        _vinC.text.trim().length >= 17 ? vinOfflineInfo(_vinC.text) : null;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Text(
                    '扫车架号 VIN',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (Platform.isIOS)
                GlassCard(
                  child: Column(
                    children: [
                      const Icon(
                        Icons.qr_code_scanner,
                        size: 44,
                        color: kOrangeDark,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '对准前挡风玻璃下角或铭牌上的 17 位车架号，识别到自动填入',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: (_busy || _liveBusy) ? null : _liveScan,
                          icon: const Icon(Icons.document_scanner),
                          label: const Text('打开相机自动扫 VIN'),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 240,
                    child: MobileScanner(
                      controller: _controller,
                      onDetect: (capture) {
                        for (final b in capture.barcodes) {
                          final raw = b.rawValue ?? '';
                          final found = extractVin(raw);
                          if (found != null) {
                            _setVin(found.$1, corrected: found.$2);
                            return;
                          }
                          if (normalizeVin(raw).length == 17) {
                            _setVin(normalizeVin(raw));
                            return;
                          }
                        }
                      },
                      errorBuilder: (context, error) => Container(
                        color: Colors.black12,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(16),
                        child: const Text(
                          '相机打不开（可能是没给相机权限），用下面拍照识别或手填',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_msg, style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 12),
                    LabeledField(
                      '车架号（17 位，不含 I/O/Q）',
                      _vinC,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (info != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          info,
                          style: const TextStyle(
                            color: kOrangeDark,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : () => _photoOcr(),
                            icon: const Icon(Icons.photo_camera),
                            label: const Text('拍照识别铭牌'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _photoOcr(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library),
                            label: const Text('相册选图'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Spacer(),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              final vin = normalizeVin(_vinC.text);
                              if (!isValidVin(vin)) {
                                toast(context, '车架号要 17 位且不含 I/O/Q，核对一下');
                                return;
                              }
                              Navigator.pop(context, vin);
                            },
                            child: const Text('就用这个 VIN'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- 配件图查询 ----------

class PartsPage extends StatefulWidget {
  final String initialModel;
  const PartsPage({super.key, this.initialModel = ''});
  @override
  State<PartsPage> createState() => _PartsPageState();
}

class _PartsPageState extends State<PartsPage> {
  late final _modelC = TextEditingController(text: widget.initialModel);
  final _partC = TextEditingController();

  @override
  void dispose() {
    _modelC.dispose();
    _partC.dispose();
    super.dispose();
  }

  Future<void> _search(String site) async {
    final q = '${_modelC.text.trim()} ${_partC.text.trim()} 配件图 爆炸图'.trim();
    final query = site == '17vin' ? 'site:17vin.com $q' : q;
    final url = Uri.parse(
      'https://www.baidu.com/s?wd=${Uri.encodeComponent(query)}',
    );
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok && mounted) toast(context, '打不开浏览器，检查一下网络');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Text(
                    '配件图查询',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LabeledField('车型', _modelC, hint: '如 2019款凯迪拉克XT5'),
                    LabeledField('配件名称', _partC, hint: '如 左前门锁块 / 后保险杠'),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _search('baidu'),
                            icon: const Icon(Icons.search),
                            label: const Text('网页搜配件图'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _search('17vin'),
                            icon: const Icon(Icons.directions_car),
                            label: const Text('17VIN 查'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '原厂 EPC 配件库是付费企业库，这里走免费网页搜索。'
                      '查到的卡扣位置、损伤处，可以回单子里点开照片加标记存下来。',
                      style: TextStyle(color: Colors.black45, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- 照片大图 + 点位标注 ----------

class PhotoViewerPage extends StatefulWidget {
  final AppStore store;
  final PhotoRef photo;
  final List<Annotation> annotations;
  final VoidCallback onChanged;
  const PhotoViewerPage({
    super.key,
    required this.store,
    required this.photo,
    required this.annotations,
    required this.onChanged,
  });
  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  List<Annotation> get mine => widget.annotations
      .where((a) => a.photoName == widget.photo.name)
      .toList();

  Future<void> _addAt(Offset local, Size size) async {
    final labelC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('加标记'),
        content: LabeledField('标记说明', labelC, hint: '如 卡扣在这里 / 凹陷处 / 划痕'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('加上'),
          ),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        widget.annotations.add(
          Annotation(
            photoName: widget.photo.name,
            x: (local.dx / size.width).clamp(0, 1),
            y: (local.dy / size.height).clamp(0, 1),
            label: labelC.text.trim(),
          ),
        );
      });
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.photo.kindLabel),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () async {
              final f = widget.store.photoFile(widget.photo.name);
              if (await f.exists()) {
                await Share.shareXFiles([XFile(f.path)]);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                return GestureDetector(
                  onTapDown: (d) => _addAt(d.localPosition, size),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: InteractiveViewer(
                          child: Image.file(
                            widget.store.photoFile(widget.photo.name),
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Text(
                                '照片文件不在这台手机上，等同步拉下来',
                                style: TextStyle(color: Colors.white70),
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (var i = 0; i < mine.length; i++)
                        Positioned(
                          left: mine[i].x * size.width - 14,
                          top: mine[i].y * size.height - 28,
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: kOrangeDark,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const Icon(Icons.place, color: kOrange, size: 18),
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            color: Colors.black,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '点照片任意位置加标记',
                  style: TextStyle(color: Colors.white54),
                ),
                for (var i = 0; i < mine.length; i++)
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 11,
                        backgroundColor: kOrangeDark,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          mine[i].label.isEmpty ? '标记 ${i + 1}' : mine[i].label,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.white54,
                        ),
                        onPressed: () {
                          setState(() => widget.annotations.remove(mine[i]));
                          widget.onChanged();
                        },
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- 客户扫码看进度（与现有 view.html 兼容） ----------

String customerQrUrl(AppStore store, Rec rec) {
  final payload = <String, dynamic>{
    's': store.shopName,
    'p': rec.plate,
    if (rec.model.isNotEmpty) 'm': rec.model,
    'st': rec.status,
    'd': fmtDate(rec.date),
    if (rec.dueDate != null) 'due': fmtDate(rec.dueDate!),
    'items': [
      for (final i in rec.items)
        [
          i.part,
          i.name,
          if (i.createdAt != null)
            '${two(i.createdAt!.month)}-${two(i.createdAt!.day)} ${two(i.createdAt!.hour)}:${two(i.createdAt!.minute)}'
          else
            '',
        ],
    ],
    // 绝不放价格、成本、客户姓名电话、备注
  };
  final encoded =
      base64UrlEncode(utf8.encode(jsonEncode(payload))).replaceAll('=', '');
  return 'https://sj15958289463-dot.github.io/banpen-app/view.html#d=p$encoded';
}

Future<void> showCustomerQr(
  BuildContext context,
  AppStore store,
  Rec rec,
) async {
  final url = customerQrUrl(store, rec);
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('${rec.plate} 维修进度'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: QrImageView(
              data: url,
              size: 230,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '客户扫码只看得到车型、状态和维修项目，\n看不到价格、成本和你的备注。',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('关闭')),
        FilledButton.icon(
          icon: const Icon(Icons.share),
          label: const Text('发链接给客户'),
          onPressed: () => Share.share('您的爱车 ${rec.plate} 维修进度：$url'),
        ),
      ],
    ),
  );
}
