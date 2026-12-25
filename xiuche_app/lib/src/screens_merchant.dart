part of '../main.dart';

// ---------- 外包商家列表 ----------

class MerchantListPage extends StatelessWidget {
  final AppStore store;
  const MerchantListPage({super.key, required this.store});

  Future<void> _addMerchant(BuildContext context) async {
    final nameC = TextEditingController();
    final phoneC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('增加客户'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LabeledField('客户名字', nameC),
            LabeledField('联系电话', phoneC, keyboard: TextInputType.phone),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok != true || nameC.text.trim().isEmpty) return;
    final rec = Rec(
      type: 'merchant',
      name: nameC.text.trim(),
      phone: phoneC.text.trim(),
    );
    await store.upsert(rec);
    if (context.mounted) openMerchantDetail(context, store, rec.id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        bool inMonth(Rec r) =>
            r.date.year == now.year && r.date.month == now.month;
        var monthTotal = 0.0;
        for (final m in store.merchants) {
          monthTotal += store
              .merchantCars(m.id)
              .where(inMonth)
              .fold(0.0, (s, r) => s + r.total);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
          children: [
            Row(
              children: [
                const Expanded(child: LogoTitle()),
                FilledButton.icon(
                  // 新建维修单入口挪到商家页右上角，与维修单页原入口完全同一界面
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RecDetailPage(
                        store: store,
                        draft: Rec(type: 'repair'),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('新建维修单'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SyncBanner(store: store),
            const SizedBox(height: 8),
            if (store.merchants.isEmpty)
              const GlassCard(
                child: Text(
                  '还没有客户。点下面「＋ 增加客户」加一个，'
                  '每台外包车记在对应客户下面，'
                  '月底自动汇总出结账图。新建零售维修单点右上角「＋新建维修单」。',
                ),
              ),
            for (final m in store.merchants)
              Builder(
                builder: (context) {
                  final cars = store.merchantCars(m.id);
                  final monthCars = cars.where(inMonth).toList();
                  final monthSum = monthCars.fold(0.0, (s, r) => s + r.total);
                  final unpaid = cars.fold(0.0, (s, r) => s + r.owed);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      onTap: () => openMerchantDetail(context, store, m.id),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: kOrange.withValues(
                                  alpha: 0.18,
                                ),
                                child: const Icon(
                                  Icons.storefront,
                                  color: kOrangeDark,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: Colors.black38,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _miniStat('本月', '${monthCars.length} 台'),
                              _miniStat('本月应收', fmtMoney(monthSum)),
                              _miniStat(
                                '未结',
                                unpaid > 0 ? fmtMoney(unpaid) : '已结清',
                                color: unpaid > 0
                                    ? Colors.red
                                    : const Color(0xFF2EAF4F),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _addMerchant(context),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: kOrangeDark, width: 1.8),
                ),
                child: const Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_circle, color: kOrangeDark, size: 28),
                        SizedBox(width: 8),
                        Text(
                          '增加客户',
                          style: TextStyle(
                            color: kInk,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      '记车、拍照、留存',
                      style: TextStyle(color: Colors.black54, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
            if (store.merchants.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF8A00), Color(0xFFF25C05)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '全部商家本月应收',
                      style: TextStyle(color: Colors.white, fontSize: 15),
                    ),
                    Text(
                      fmtMoney(monthTotal),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _miniStat(String label, String value, {Color? color}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.black54, fontSize: 13),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color ?? kInk,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- 商家汇总（备忘录格式表格） ----------

class MerchantDetailPage extends StatefulWidget {
  final AppStore store;
  final String merchantId;
  const MerchantDetailPage({
    super.key,
    required this.store,
    required this.merchantId,
  });
  @override
  State<MerchantDetailPage> createState() => _MerchantDetailPageState();
}

class _MerchantDetailPageState extends State<MerchantDetailPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _showAll = false;

  AppStore get store => widget.store;

  Future<void> _addCar({bool scan = false}) async {
    var plate = '';
    if (scan) {
      plate =
          await Navigator.push<String>(
            context,
            MaterialPageRoute(builder: (_) => const ScanPlatePage()),
          ) ??
          '';
      if (!mounted) return;
    }
    final draft = Rec(
      type: 'merchantCar',
      merchantId: widget.merchantId,
      plate: plate,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecDetailPage(store: store, draft: draft),
      ),
    );
  }

  Future<void> _editMerchant(Rec m) async {
    final nameC = TextEditingController(text: m.name);
    final phoneC = TextEditingController(text: m.phone);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('编辑客户'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LabeledField('客户名字', nameC),
            LabeledField('联系电话', phoneC, keyboard: TextInputType.phone),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok == true && nameC.text.trim().isNotEmpty) {
      final copy = m.clone()
        ..name = nameC.text.trim()
        ..phone = phoneC.text.trim();
      await store.upsert(copy);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final m = store.byId(widget.merchantId);
        if (m == null || m.deleted) {
          return const Scaffold(body: Center(child: Text('这个商家不存在了')));
        }
        final allCars = store.merchantCars(m.id);
        final cars =
            _showAll
                  ? allCars
                  : allCars
                        .where(
                          (r) =>
                              r.date.year == _month.year &&
                              r.date.month == _month.month,
                        )
                        .toList()
              ..sort((a, b) => a.date.compareTo(b.date));
        if (_showAll) cars.sort((a, b) => a.date.compareTo(b.date));
        final total = cars.fold(0.0, (s, r) => s + r.total);
        final received = cars.fold(0.0, (s, r) => s + r.paidAmount);
        final unpaid = cars.fold(0.0, (s, r) => s + r.owed);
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
                        Expanded(
                          child: Text(
                            m.name,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          tooltip: '编辑商家',
                          onPressed: () => _editMerchant(m),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          tooltip: '删除商家',
                          onPressed: () async {
                            final ok = await confirmDialog(
                              context,
                              '删除「${m.name}」？',
                              allCars.isEmpty
                                  ? '删除后同步到另一台手机。'
                                  : '这家还有 ${allCars.length} 台车记录，删除商家会连这些记录一起删（同步到另一台）。确定？',
                              danger: true,
                              okText: '删除',
                            );
                            if (!ok || !context.mounted) return;
                            for (final car in allCars) {
                              await store.deleteRec(car.clone());
                            }
                            await store.deleteRec(m.clone());
                            if (context.mounted) Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: _showAll
                              ? null
                              : () => setState(
                                  () => _month = DateTime(
                                    _month.year,
                                    _month.month - 1,
                                  ),
                                ),
                        ),
                        Text(
                          _showAll ? '全部记录' : fmtMonth(_month),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: _showAll
                              ? null
                              : () => setState(
                                  () => _month = DateTime(
                                    _month.year,
                                    _month.month + 1,
                                  ),
                                ),
                        ),
                        const Spacer(),
                        ChoiceChip(
                          label: const Text('按月'),
                          selected: !_showAll,
                          onSelected: (_) => setState(() => _showAll = false),
                          backgroundColor: Colors.white.withValues(alpha: 0.92),
                          selectedColor: const Color(0xFFFFE0B8),
                          showCheckmark: false,
                          side: BorderSide(
                            color: !_showAll
                                ? kOrangeDark
                                : const Color(0xFFB9C6CF),
                            width: !_showAll ? 1.6 : 1,
                          ),
                          labelStyle: TextStyle(
                            color: kInk,
                            fontSize: 16,
                            fontWeight: !_showAll
                                ? FontWeight.w900
                                : FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('全部'),
                          selected: _showAll,
                          onSelected: (_) => setState(() => _showAll = true),
                          backgroundColor: Colors.white.withValues(alpha: 0.92),
                          selectedColor: const Color(0xFFFFE0B8),
                          showCheckmark: false,
                          side: BorderSide(
                            color: _showAll
                                ? kOrangeDark
                                : const Color(0xFFB9C6CF),
                            width: _showAll ? 1.6 : 1,
                          ),
                          labelStyle: TextStyle(
                            color: kInk,
                            fontSize: 16,
                            fontWeight: _showAll
                                ? FontWeight.w900
                                : FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 110),
                      children: [
                        GlassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '记一台就四样：时间自动带上 · 填维修项目 · 拍受损/完工照 · 填金额',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => _addCar(scan: true),
                                      icon: const Icon(Icons.document_scanner),
                                      label: const Text('扫车牌记一台'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _addCar(),
                                      icon: const Icon(Icons.edit_note),
                                      label: const Text('手填记一台'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        GlassCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Column(
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 92,
                                      child: Text('时间', style: _thStyle),
                                    ),
                                    Expanded(
                                      child: Text(
                                        '车牌 / 车型 / 维修部位',
                                        style: _thStyle,
                                      ),
                                    ),
                                    Text('金额', style: _thStyle),
                                    SizedBox(width: 28),
                                  ],
                                ),
                              ),
                              const Divider(height: 1),
                              if (cars.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 18),
                                  child: Text(
                                    '这个月还没有记录，点下面「拍车牌记一台」开始记',
                                    style: TextStyle(color: Colors.black45),
                                  ),
                                ),
                              for (final car in cars)
                                InkWell(
                                  onTap: () =>
                                      openRecDetail(context, store, car.id),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: 92,
                                          child: Text(
                                            fmtDateTimeShort(car.date),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                [car.plate, car.model]
                                                    .where((s) => s.isNotEmpty)
                                                    .join('  '),
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              if (car.partsSummary.isNotEmpty)
                                                Text(
                                                  car.partsSummary,
                                                  style: const TextStyle(
                                                    color: Colors.black54,
                                                  ),
                                                ),
                                              if (store.bossMode &&
                                                  car.hasAnyCost)
                                                Text(
                                                  '成本 ${fmtMoney(car.costTotal)} · 毛利 ${fmtMoney(car.gross)}',
                                                  style: const TextStyle(
                                                    color: Color(0xFFC62828),
                                                    fontSize: 13,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              fmtNum(car.total),
                                              style: const TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            if (car.owed > 0)
                                              Text(
                                                '未结${fmtNum(car.owed)}',
                                                style: const TextStyle(
                                                  color: Colors.red,
                                                  fontSize: 12,
                                                ),
                                              )
                                            else if (car.total > 0)
                                              const Text(
                                                '已结',
                                                style: TextStyle(
                                                  color: Color(0xFF2EAF4F),
                                                  fontSize: 12,
                                                ),
                                              ),
                                          ],
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 4,
                                            top: 2,
                                          ),
                                          child: Icon(
                                            car.photos.isEmpty
                                                ? Icons.chevron_right
                                                : Icons.photo_camera_outlined,
                                            size: 20,
                                            color: car.photos.isEmpty
                                                ? Colors.black26
                                                : kOrangeDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              const Divider(),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '合计（${cars.length} 台）',
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      fmtMoney(total),
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                        color: kOrangeDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                children: [
                                  Text(
                                    '已结 ${fmtMoney(received)}',
                                    style: const TextStyle(
                                      color: Colors.black54,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '未结 ${fmtMoney(unpaid)}',
                                    style: TextStyle(
                                      color: unpaid > 0
                                          ? Colors.red
                                          : Colors.black54,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: cars.isEmpty
                              ? null
                              : () => showStatementDialog(
                                  context,
                                  merchant: m,
                                  cars: cars,
                                  rangeLabel: _showAll
                                      ? '全部记录'
                                      : '${_month.year}年${_month.month}月',
                                ),
                          icon: const Icon(Icons.receipt_long),
                          label: const Text('导出结账图（发微信结账）'),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            '结账图只有时间、车牌、维修部位、金额和合计，不带照片、不带成本。',
                            style: TextStyle(
                              color: Colors.black45,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _addCar(scan: true),
            icon: const Icon(Icons.document_scanner),
            label: const Text('拍车牌记一台'),
          ),
        );
      },
    );
  }
}

const _thStyle = TextStyle(
  color: Colors.black45,
  fontWeight: FontWeight.w700,
  fontSize: 13,
);

// ---------- 结账图 ----------

Future<void> showStatementDialog(
  BuildContext context, {
  required Rec merchant,
  required List<Rec> cars,
  required String rangeLabel,
}) async {
  final boundaryKey = GlobalKey();
  final total = cars.fold(0.0, (s, r) => s + r.total);
  final received = cars.fold(0.0, (s, r) => s + r.paidAmount);
  final unpaid = cars.fold(0.0, (s, r) => s + r.owed);
  final dateRange = cars.isEmpty
      ? rangeLabel
      : '$rangeLabel · ${fmtDateShort(cars.first.date)}—${fmtDateShort(cars.last.date)} · 共${cars.length}台';

  Future<Uint8List?> capture() async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('结账图预览'),
      content: SingleChildScrollView(
        child: RepaintBoundary(
          key: boundaryKey,
          child: Container(
            width: min(420.0, MediaQuery.of(c).size.width - 72),
            // 导出图强制纯白底，不带 App 的橙黄渐变背景
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 表格形式（像备忘录样本）：顶部商家名，下面逐行
                // 日期＋车牌＋维修部位＋价格，底部合计行；白底深色字、
                // 带表头和行列边框，纯文字不带照片、不带成本利润。
                Center(
                  child: Text(
                    merchant.name,
                    style: const TextStyle(
                      color: kInk,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Center(
                  child: Text(
                    '钣金油漆维修对账单 · $dateRange',
                    style: const TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 12),
                Table(
                  border: TableBorder.all(
                    color: const Color(0xFF8A959D),
                    width: 1,
                  ),
                  columnWidths: const {
                    0: FixedColumnWidth(84),
                    1: FixedColumnWidth(90),
                    2: FlexColumnWidth(),
                    3: FixedColumnWidth(62),
                  },
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    TableRow(
                      decoration: const BoxDecoration(color: Colors.white),
                      children: [
                        for (final h in ['时间', '车牌', '维修部位', '价格'])
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            child: Text(
                              h,
                              textAlign: h == '价格'
                                  ? TextAlign.right
                                  : TextAlign.left,
                              style: const TextStyle(
                                color: kInk,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                      ],
                    ),
                    for (var i = 0; i < cars.length; i++)
                      TableRow(
                        decoration: BoxDecoration(
                          color: i.isEven ? Colors.white : Colors.white,
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            child: Text(
                              fmtDateTimeShort(cars[i].date),
                              style: const TextStyle(
                                color: kInk,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            child: Text(
                              cars[i].plate,
                              style: const TextStyle(
                                color: kInk,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            child: Text(
                              cars[i].partsSummary,
                              style: const TextStyle(
                                color: Colors.black87,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            child: Text(
                              fmtNum(cars[i].total),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: kInk,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    TableRow(
                      decoration: const BoxDecoration(color: Colors.white),
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          child: Text(
                            '合计',
                            style: const TextStyle(
                              color: kInk,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          child: Text(
                            '${cars.length} 台',
                            style: const TextStyle(
                              color: kInk,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox.shrink(),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          child: Text(
                            fmtNum(total),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: kInk,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '已结 ${fmtMoney(received)}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const Spacer(),
                    Text(
                      '未结 ${fmtMoney(unpaid)}',
                      style: TextStyle(
                        color: unpaid > 0 ? Colors.red : Colors.black54,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Center(
                  child: Text(
                    '请核对，谢谢',
                    style: TextStyle(color: Colors.black38, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('关闭')),
        OutlinedButton.icon(
          icon: const Icon(Icons.save_alt),
          label: const Text('保存到相册'),
          onPressed: () async {
            final bytes = await capture();
            if (bytes == null) return;
            // iOS 直接存进相册（原生通道），存不了再提示改走分享
            if (Platform.isIOS) {
              try {
                final ok = await _visionOcrChannel.invokeMethod<bool>(
                  'saveImageToAlbum',
                  {'bytes': bytes},
                );
                if (c.mounted) {
                  toast(c, ok == true ? '结账图已保存到相册' : '保存到相册失败，点「发微信」分享保存');
                }
              } catch (_) {
                if (c.mounted) {
                  toast(c, '保存到相册失败（可能没给相册权限），点「发微信」分享保存');
                }
              }
              return;
            }
            try {
              final path = await FilePicker.platform.saveFile(
                dialogTitle: '保存结账图',
                fileName: '${merchant.name}对账单.png',
                bytes: bytes,
                type: FileType.custom,
                allowedExtensions: ['png'],
              );
              if (c.mounted) {
                toast(c, path == null ? '已取消保存' : '结账图已保存');
              }
            } catch (_) {
              if (c.mounted) toast(c, '这台手机不支持直接保存，用「发微信」分享保存');
            }
          },
        ),
        FilledButton.icon(
          icon: const Icon(Icons.share),
          label: const Text('发微信'),
          onPressed: () async {
            final bytes = await capture();
            if (bytes == null) return;
            await Share.shareXFiles(
              [
                XFile.fromData(
                  bytes,
                  name: '${merchant.name}对账单.png',
                  mimeType: 'image/png',
                ),
              ],
              text:
                  '${merchant.name} $rangeLabel 对账单，合计 ${fmtMoney(total)}，请核对',
            );
          },
        ),
      ],
    ),
  );
}
