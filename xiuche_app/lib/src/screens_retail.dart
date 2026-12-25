part of '../main.dart';

// ---------- 零售维修单列表 ----------

class RetailListPage extends StatefulWidget {
  final AppStore store;
  const RetailListPage({super.key, required this.store});
  @override
  State<RetailListPage> createState() => _RetailListPageState();
}

class _RetailListPageState extends State<RetailListPage> {
  final _searchC = TextEditingController();
  String _filter = '全部';

  @override
  void dispose() {
    _searchC.dispose();
    super.dispose();
  }

  Future<void> _scanPlate() async {
    final plate = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScanPlatePage()),
    );
    if (plate == null || !mounted) return;
    final store = widget.store;
    final history = store
        .samePlateJobs(plate)
        .where((r) => r.isRepair)
        .toList();
    if (history.isEmpty) {
      _newRepair(plate: plate);
      return;
    }
    final latest = history.first;
    final owed = history.fold(0.0, (s, r) => s + r.owed);
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(plate),
        content: Text(
          '这台车来过 ${history.length} 次'
          '${owed > 0 ? '，还有欠款 ${fmtMoney(owed)}' : ''}。\n'
          '最近一次：${fmtDate(latest.date)} ${latest.model} ${latest.partsSummary}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, 'open'),
            child: const Text('打开最近一单'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'new'),
            child: const Text('新建一单'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'open') {
      openRecDetail(context, store, latest.id);
    } else if (choice == 'new') {
      _newRepair(
        plate: plate,
        model: latest.model,
        customer: latest.customer,
        phone: latest.phone,
        vin: latest.vin,
      );
    }
  }

  void _newRepair({
    String plate = '',
    String model = '',
    String customer = '',
    String phone = '',
    String vin = '',
  }) {
    final draft = Rec(
      type: 'repair',
      plate: plate,
      model: model,
      customer: customer,
      phone: phone,
      vin: vin,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecDetailPage(store: widget.store, draft: draft),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        var list = store.repairs;
        final q = _searchC.text.trim().toLowerCase();
        if (q.isNotEmpty)
          list = list.where((r) => r.searchText.contains(q)).toList();
        if (_filter == '未完工') {
          list = list
              .where((r) => r.status == '待修' || r.status == '维修中')
              .toList();
        } else if (_filter == '有欠款') {
          list = list.where((r) => r.owed > 0).toList();
        } else if (_filter != '全部') {
          list = list.where((r) => r.status == _filter).toList();
        }
        final unpaid = store.repairs.fold(0.0, (s, r) => s + r.owed);
        final doing = store.repairs
            .where((r) => r.status == '待修' || r.status == '维修中')
            .length;
        return Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
              children: [
                Row(
                  children: [
                    Expanded(child: LogoTitle(subtitle: store.shopName)),
                    IconButton.filled(
                      onPressed: _scanPlate,
                      icon: const Icon(Icons.document_scanner),
                      tooltip: '扫车牌开单',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SyncBanner(store: store),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _statCard('进行中', '$doing 台')),
                    const SizedBox(width: 8),
                    Expanded(child: _statCard('未收款', fmtMoney(unpaid))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _statCard('总单数', '${store.repairs.length} 单'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchC,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: '搜车牌 / 车型 / 客户 / 电话',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                QuickToolsBar(store: store, onScanPlate: _scanPlate),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final f in ['全部', '未完工', '有欠款', ...kStatuses])
                      ChoiceChip(
                        label: Text(f),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                        // 浅底深色字，看得清
                        backgroundColor: Colors.white.withValues(alpha: 0.92),
                        selectedColor: const Color(0xFFFFE0B8),
                        showCheckmark: false,
                        side: BorderSide(
                          color: _filter == f
                              ? kOrangeDark
                              : const Color(0xFFB9C6CF),
                          width: _filter == f ? 1.6 : 1,
                        ),
                        labelStyle: TextStyle(
                          color: kInk,
                          fontSize: 16,
                          fontWeight: _filter == f
                              ? FontWeight.w900
                              : FontWeight.w700,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
                  const GlassCard(
                    child: Text(
                      '还没有维修单。点商家页右上角「新建维修单」，或扫车牌开单。\n'
                      '第三版的老数据在「设置」里导入备份就能搬过来。',
                    ),
                  ),
                for (final r in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      onTap: () => openRecDetail(context, store, r.id),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.plate.isEmpty ? '（未填车牌）' : r.plate,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              statusChip(r.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (r.model.isNotEmpty) r.model,
                              if (r.customer.isNotEmpty) r.customer,
                              fmtDate(r.date),
                            ].join(' · '),
                            style: const TextStyle(color: Colors.black54),
                          ),
                          if (r.partsSummary.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                r.partsSummary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                '合计 ${fmtMoney(r.total)}',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Spacer(),
                              if (r.owed > 0)
                                Text(
                                  '欠 ${fmtMoney(r.owed)}',
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                )
                              else if (r.total > 0)
                                const Text(
                                  '已结清',
                                  style: TextStyle(
                                    color: Color(0xFF2EAF4F),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _statCard(String label, String value) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.black54, fontSize: 13),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

// ---------- 单据详情（零售维修单 / 商家车辆共用） ----------

class RecDetailPage extends StatefulWidget {
  final AppStore store;
  final String? recId;
  final Rec? draft;
  const RecDetailPage({super.key, required this.store, this.recId, this.draft});
  @override
  State<RecDetailPage> createState() => _RecDetailPageState();
}

class _RecDetailPageState extends State<RecDetailPage> {
  late Rec rec;
  late bool isNew;
  bool dirty = false;
  final _plateC = TextEditingController();
  final _modelC = TextEditingController();
  final _mileageC = TextEditingController();
  final _customerC = TextEditingController();
  final _phoneC = TextEditingController();
  final _vinC = TextEditingController();
  final _colorC = TextEditingController();
  final _noteC = TextEditingController();
  final _depositC = TextEditingController();
  final _receivedC = TextEditingController();

  AppStore get store => widget.store;
  bool get isMerchantCar => rec.isMerchantCar;

  @override
  void initState() {
    super.initState();
    final existing = widget.recId == null ? null : store.byId(widget.recId!);
    rec = (existing ?? widget.draft ?? Rec(type: 'repair')).clone();
    isNew = existing == null;
    _plateC.text = rec.plate;
    _modelC.text = rec.model;
    _mileageC.text = rec.mileage;
    _customerC.text = rec.customer;
    _phoneC.text = rec.phone;
    _vinC.text = rec.vin;
    _colorC.text = rec.colorCode;
    _noteC.text = rec.note;
    _depositC.text = rec.deposit == 0 ? '' : fmtNum(rec.deposit);
    _receivedC.text = rec.received == 0 ? '' : fmtNum(rec.received);
    for (final c in [
      _plateC,
      _modelC,
      _mileageC,
      _customerC,
      _phoneC,
      _vinC,
      _colorC,
      _noteC,
      _depositC,
      _receivedC,
    ]) {
      c.addListener(() {
        if (!dirty) setState(() => dirty = true);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [
      _plateC,
      _modelC,
      _mileageC,
      _customerC,
      _phoneC,
      _vinC,
      _colorC,
      _noteC,
      _depositC,
      _receivedC,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncFields() {
    rec.plate = normalizePlateText(_plateC.text);
    rec.model = _modelC.text.trim();
    rec.mileage = _mileageC.text.trim();
    rec.customer = _customerC.text.trim();
    rec.phone = _phoneC.text.trim();
    rec.vin = normalizeVin(_vinC.text);
    rec.colorCode = _colorC.text.trim();
    rec.note = _noteC.text.trim();
    rec.deposit = parseNum(_depositC.text);
    rec.received = parseNum(_receivedC.text);
  }

  Future<bool> _save({bool pop = false}) async {
    _syncFields();
    if (rec.plate.isEmpty && rec.model.isEmpty && rec.items.isEmpty) {
      toast(context, '车牌、车型、项目至少填一样再保存');
      return false;
    }
    if (isMerchantCar && rec.merchantId.isEmpty) {
      toast(context, '先选这台车是哪家修理厂的');
      return false;
    }
    await store.upsert(rec.clone());
    if (!mounted) return true;
    setState(() {
      dirty = false;
      isNew = false;
    });
    toast(context, '已保存${store.hasSyncCreds ? '，稍后自动同步' : ''}');
    if (pop) Navigator.pop(context);
    return true;
  }

  void _changed() => setState(() => dirty = true);

  @override
  Widget build(BuildContext context) {
    final history = store.samePlateJobs(_plateC.text, excludeId: rec.id);
    final vinInfo = _vinC.text.trim().length >= 17
        ? vinOfflineInfo(_vinC.text)
        : null;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await confirmDialog(
          context,
          '还没保存',
          '这张单子改了还没保存，确定不保存就返回？',
          okText: '不保存返回',
        );
        if (ok && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        body: AppBackground(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 14, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      Expanded(
                        child: Text(
                          isMerchantCar
                              ? '${store.merchantName(rec.merchantId)} · ${rec.plate.isEmpty ? '记一台车' : rec.plate}'
                              : (rec.plate.isEmpty ? '维修单' : rec.plate),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isNew)
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          tooltip: '删除这张单',
                          onPressed: () async {
                            final ok = await confirmDialog(
                              context,
                              '删除这张单？',
                              '删除会同步到另一台手机，照片文件不自动清理。',
                              danger: true,
                              okText: '删除',
                            );
                            if (ok && context.mounted) {
                              await store.deleteRec(rec.clone());
                              if (context.mounted) Navigator.pop(context);
                            }
                          },
                        ),
                      FilledButton.icon(
                        onPressed: () => _save(),
                        icon: const Icon(Icons.save, size: 18),
                        label: Text(dirty ? '保存*' : '保存'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 40),
                    children: [
                      GlassCard(
                        child: Column(
                          children: [
                            if (isMerchantCar)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: DropdownButtonFormField<String>(
                                  initialValue:
                                      store.merchants.any(
                                        (m) => m.id == rec.merchantId,
                                      )
                                      ? rec.merchantId
                                      : null,
                                  decoration: InputDecoration(
                                    labelText: '修理厂（商家）',
                                    filled: true,
                                    fillColor: Colors.white.withValues(
                                      alpha: 0.75,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                  items: [
                                    for (final m in store.merchants)
                                      DropdownMenuItem(
                                        value: m.id,
                                        child: Text(m.name),
                                      ),
                                  ],
                                  onChanged: (v) => setState(() {
                                    rec.merchantId = v ?? '';
                                    dirty = true;
                                  }),
                                ),
                              ),
                            Row(
                              children: [
                                Expanded(
                                  child: LabeledField(
                                    '车牌号',
                                    _plateC,
                                    hint: '如 浙B68SL5',
                                  ),
                                ),
                                IconButton.filledTonal(
                                  icon: const Icon(Icons.document_scanner),
                                  tooltip: '扫车牌',
                                  onPressed: () async {
                                    final plate = await Navigator.push<String>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const ScanPlatePage(),
                                      ),
                                    );
                                    if (plate != null) {
                                      setState(() => _plateC.text = plate);
                                    }
                                  },
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: LabeledField(
                                    '车型',
                                    _modelC,
                                    hint: '如 凯迪拉克',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: LabeledField(
                                    '公里数',
                                    _mileageC,
                                    keyboard: TextInputType.number,
                                  ),
                                ),
                              ],
                            ),
                            if (!isMerchantCar) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: LabeledField('客户姓名', _customerC),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: LabeledField(
                                      '客户电话',
                                      _phoneC,
                                      keyboard: TextInputType.phone,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            Row(
                              children: [
                                Expanded(child: LabeledField('车架号 VIN', _vinC)),
                                IconButton.filledTonal(
                                  icon: const Icon(Icons.qr_code_scanner),
                                  tooltip: '扫车架号',
                                  onPressed: () async {
                                    final vin = await Navigator.push<String>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const VinScanPage(),
                                      ),
                                    );
                                    if (vin != null)
                                      setState(() => _vinC.text = vin);
                                  },
                                ),
                              ],
                            ),
                            if (vinInfo != null)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Text(
                                    vinInfo,
                                    style: const TextStyle(
                                      color: kOrangeDark,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            Row(
                              children: [
                                Expanded(child: LabeledField('颜色/色号', _colorC)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DateField(
                                    isMerchantCar ? '时间（自动）' : '进厂日期',
                                    rec.date,
                                    (d) {
                                      if (d != null) {
                                        setState(() {
                                          rec.date = d;
                                          dirty = true;
                                        });
                                      }
                                    },
                                    showTime: isMerchantCar,
                                  ),
                                ),
                              ],
                            ),
                            if (!isMerchantCar)
                              DateField('预计交车', rec.dueDate, (d) {
                                setState(() {
                                  rec.dueDate = d;
                                  dirty = true;
                                });
                              }, nullable: true),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Wrap(
                                spacing: 8,
                                children: [
                                  for (final s in kStatuses)
                                    ChoiceChip(
                                      label: Text(s),
                                      selected: rec.status == s,
                                      onSelected: (_) => setState(() {
                                        rec.status = s;
                                        dirty = true;
                                      }),
                                      // 浅底深色大字，和筛选一致，看得清
                                      backgroundColor: Colors.white.withValues(
                                        alpha: 0.92,
                                      ),
                                      selectedColor: const Color(0xFFFFE0B8),
                                      showCheckmark: false,
                                      side: BorderSide(
                                        color: rec.status == s
                                            ? kOrangeDark
                                            : const Color(0xFFB9C6CF),
                                        width: rec.status == s ? 1.6 : 1,
                                      ),
                                      labelStyle: TextStyle(
                                        color: kInk,
                                        fontSize: 16,
                                        fontWeight: rec.status == s
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      GlassCard(
                        child: ItemListEditor(
                          store: store,
                          rec: rec,
                          onChanged: _changed,
                        ),
                      ),
                      const SizedBox(height: 12),
                      GlassCard(
                        child: Column(
                          children: [
                            if (isMerchantCar) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: LabeledField(
                                      '已结金额',
                                      _receivedC,
                                      keyboard:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Column(
                                    children: [
                                      const Text('已结清'),
                                      Switch(
                                        value: rec.settled,
                                        onChanged: (v) => setState(() {
                                          rec.settled = v;
                                          dirty = true;
                                        }),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ] else ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: LabeledField(
                                      '定金',
                                      _depositC,
                                      keyboard:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: LabeledField(
                                      '已收（尾款等）',
                                      _receivedC,
                                      keyboard:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  const Text('收款方式'),
                                  const SizedBox(width: 12),
                                  DropdownButton<String>(
                                    value: kPayMethods.contains(rec.payMethod)
                                        ? rec.payMethod
                                        : '微信',
                                    items: [
                                      for (final m in kPayMethods)
                                        DropdownMenuItem(
                                          value: m,
                                          child: Text(m),
                                        ),
                                    ],
                                    onChanged: (v) => setState(() {
                                      rec.payMethod = v ?? '微信';
                                      dirty = true;
                                    }),
                                  ),
                                  const Spacer(),
                                  TextButton(
                                    onPressed: () {
                                      _syncFields();
                                      final owed = rec.owed;
                                      if (owed > 0) {
                                        _receivedC.text = fmtNum(
                                          rec.received + owed,
                                        );
                                        rec.paidLegacy = false;
                                        _changed();
                                      }
                                    },
                                    child: const Text('一键收清'),
                                  ),
                                ],
                              ),
                            ],
                            Builder(
                              builder: (context) {
                                _syncFields();
                                return Row(
                                  children: [
                                    Text(
                                      '已收 ${fmtMoney(rec.paidAmount)}',
                                      style: const TextStyle(fontSize: 16),
                                    ),
                                    const Spacer(),
                                    Text(
                                      rec.owed > 0
                                          ? '还欠 ${fmtMoney(rec.owed)}'
                                          : '已结清',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                        color: rec.owed > 0
                                            ? Colors.red
                                            : const Color(0xFF2EAF4F),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      GlassCard(
                        child: PhotoSection(
                          store: store,
                          photos: rec.photos,
                          annotations: rec.annotations,
                          onChanged: _changed,
                          merchantStyle: isMerchantCar,
                        ),
                      ),
                      if (!isMerchantCar) ...[
                        const SizedBox(height: 12),
                        GlassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '故障码记录',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  TextButton.icon(
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('查故障码'),
                                    onPressed: () async {
                                      final fault =
                                          await Navigator.push<FaultInfo>(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => FaultPage(
                                                store: store,
                                                pickMode: true,
                                              ),
                                            ),
                                          );
                                      if (fault != null) {
                                        setState(() {
                                          rec.faults.add(
                                            FaultRec(
                                              code: fault.code,
                                              title: fault.title,
                                            ),
                                          );
                                          dirty = true;
                                        });
                                      }
                                    },
                                  ),
                                ],
                              ),
                              if (rec.faults.isEmpty)
                                const Text(
                                  '清码前把故障码记在这里，以后查得到',
                                  style: TextStyle(color: Colors.black45),
                                ),
                              for (final f in rec.faults)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text('${f.code} ${f.title}'),
                                  subtitle: Text(fmtDateTime(f.date)),
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.black38,
                                    ),
                                    onPressed: () => setState(() {
                                      rec.faults.remove(f);
                                      dirty = true;
                                    }),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      // 备注在故障码记录下面（商家车没有故障码卡，备注照样显示）
                      const SizedBox(height: 12),
                      GlassCard(child: LabeledField('备注', _noteC, maxLines: 2)),
                      if (history.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        GlassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '这台车的历史记录（${history.length} 次，累计 ${fmtMoney(history.fold(0.0, (s, r) => s + r.total))}）',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              for (final h in history.take(10))
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    '${fmtDate(h.date)} ${h.partsSummary}',
                                  ),
                                  subtitle: Text(
                                    h.isMerchantCar
                                        ? store.merchantName(h.merchantId)
                                        : (h.customer.isEmpty
                                              ? '零售'
                                              : h.customer),
                                  ),
                                  trailing: Text(
                                    fmtMoney(h.total),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onTap: () =>
                                      openRecDetail(context, store, h.id),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _save(pop: true),
                            icon: const Icon(Icons.save),
                            label: const Text('保存并返回'),
                          ),
                          if (!isMerchantCar)
                            OutlinedButton.icon(
                              icon: const Icon(Icons.qr_code_2),
                              label: const Text('客户扫码看进度'),
                              onPressed: () async {
                                if (await _save()) {
                                  if (context.mounted)
                                    showCustomerQr(context, store, rec);
                                }
                              },
                            ),
                          if (!isMerchantCar && _phoneC.text.trim().isNotEmpty)
                            OutlinedButton.icon(
                              icon: const Icon(Icons.call),
                              label: const Text('拨打客户'),
                              onPressed: () => launchUrl(
                                Uri.parse('tel:${_phoneC.text.trim()}'),
                              ),
                            ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.image_search),
                            label: const Text('配件图查询'),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PartsPage(
                                  initialModel: _modelC.text.trim(),
                                ),
                              ),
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
      ),
    );
  }
}
