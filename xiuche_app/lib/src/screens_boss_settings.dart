part of '../main.dart';

// ---------- 老板账本：每月毛利汇总 ----------

class LedgerPage extends StatefulWidget {
  final AppStore store;
  const LedgerPage({super.key, required this.store});
  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _MonthStat {
  double quote = 0, received = 0, cost = 0, unpaid = 0;
  int count = 0, noCostItems = 0;
  double get gross => quote - cost;
  double get margin => quote == 0 ? 0 : gross / quote;
}

class _LedgerPageState extends State<LedgerPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  _MonthStat _statFor(DateTime month, {bool? merchantOnly}) {
    final s = _MonthStat();
    for (final r in widget.store.allJobs) {
      if (r.date.year != month.year || r.date.month != month.month) continue;
      if (merchantOnly == true && !r.isMerchantCar) continue;
      if (merchantOnly == false && !r.isRepair) continue;
      s.count++;
      s.quote += r.total;
      s.received += r.paidAmount;
      s.cost += r.costTotal;
      s.unpaid += r.owed;
      s.noCostItems += r.items.where((i) => !i.costSet).length;
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (!store.bossMode) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: GlassCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock, size: 44, color: kOrangeDark),
                    const SizedBox(height: 12),
                    const Text(
                      '账本已上锁',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '成本和利润只有老板模式能看。\n面容/指纹解锁，识别不了可用锁屏密码。',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () async {
                        final ok = await store.unlockBoss();
                        if (!ok && context.mounted)
                          toast(context, '没解锁成功，再试一次');
                      },
                      icon: const Icon(Icons.face),
                      label: const Text('解锁老板模式'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final stat = _statFor(_month, merchantOnly: kIsMerchantApp);
        final months = List.generate(
          6,
          (i) => DateTime(_month.year, _month.month - 5 + i),
        );
        final grossList = months
            .map((m) => _statFor(m, merchantOnly: kIsMerchantApp).gross)
            .toList();
        final maxGross = grossList.fold(1.0, (a, b) => max(a, b.abs()));
        final unpaidJobs =
            store.allJobs
                .where(
                  (r) =>
                      r.owed > 0 &&
                      (kIsMerchantApp ? r.isMerchantCar : r.isRepair),
                )
                .toList()
              ..sort((a, b) => b.owed.compareTo(a.owed));
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '老板账本',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: kInk,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: store.lockBoss,
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: const Text('上锁'),
                ),
              ],
            ),
            const Text(
              '只算维修毛利（报价－成本），不记房租工资水电',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month - 1),
                  ),
                ),
                Text(
                  fmtMonth(_month),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month + 1),
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF8A00), Color(0xFFF25C05)],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '本月维修毛利',
                    style: TextStyle(color: Colors.white, fontSize: 15),
                  ),
                  Text(
                    fmtMoney(stat.gross),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '总报价 ${fmtMoney(stat.quote)} · 总成本 ${fmtMoney(stat.cost)} · '
                    '利润率 ${(stat.margin * 100).toStringAsFixed(1)}%',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                children: [
                  _row('单数', '${stat.count} 单'),
                  _row('已收款', fmtMoney(stat.received)),
                  _row(
                    '未收款',
                    fmtMoney(stat.unpaid),
                    color: stat.unpaid > 0 ? Colors.red : null,
                  ),
                  _row(kIsMerchantApp ? '商家毛利' : '零售毛利', fmtMoney(stat.gross)),
                  if (stat.noCostItems > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '提醒：本月有 ${stat.noCostItems} 个项目没填成本，毛利会算高，补上更准。',
                        style: const TextStyle(
                          color: Color(0xFFC62828),
                          fontSize: 13,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '近 6 个月毛利走势',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 130,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < months.length; i++)
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  fmtNum(grossList[i]),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.black54,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  height: max(
                                    6,
                                    84 * grossList[i].abs() / maxGross,
                                  ),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: i == months.length - 1
                                        ? kOrangeDark
                                        : kOrange.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${months[i].month}月',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: i == months.length - 1
                                        ? FontWeight.w900
                                        : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (unpaidJobs.isNotEmpty) ...[
              const SizedBox(height: 12),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '未收款提醒（全部月份）',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    for (final r in unpaidJobs.take(10))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${r.plate} ${r.model}'),
                        subtitle: Text(
                          '${fmtDate(r.date)} · ${r.isMerchantCar ? store.merchantName(r.merchantId) : (r.customer.isEmpty ? '零售客户' : r.customer)}',
                        ),
                        trailing: Text(
                          '欠 ${fmtMoney(r.owed)}',
                          style: const TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onTap: () => openRecDetail(context, store, r.id),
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

  Widget _row(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.black54, fontSize: 16),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: color ?? kInk,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- 设置 / 同步账号 / 备份 ----------

class SettingsPage extends StatefulWidget {
  final AppStore store;
  const SettingsPage({super.key, required this.store});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _shopC = TextEditingController(text: widget.store.shopName);
  late final _ownerC = TextEditingController(text: widget.store.ownerId);
  late final _userC = TextEditingController(text: widget.store.syncUserName);
  final _appPassC = TextEditingController();
  final _syncPassC = TextEditingController();
  bool _busy = false;

  AppStore get store => widget.store;

  @override
  void dispose() {
    for (final c in [_shopC, _ownerC, _userC, _appPassC, _syncPassC]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveAndTestSync() async {
    if (_userC.text.trim().isEmpty ||
        _appPassC.text.trim().isEmpty ||
        _syncPassC.text.isEmpty) {
      toast(context, '坚果云账号、应用密码、同步密码都要填');
      return;
    }
    if (_syncPassC.text.length < 6) {
      toast(context, '同步密码至少 6 位，两台手机要填一样的，记牢');
      return;
    }
    setState(() => _busy = true);
    await store.saveSyncCreds(_userC.text, _appPassC.text, _syncPassC.text);
    final err = await store.testSyncConnection();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      toast(context, err);
    } else {
      toast(context, '连接成功，开始第一次同步');
      await store.syncNow();
    }
  }

  Future<void> _exportBackup() async {
    setState(() => _busy = true);
    try {
      final bytes = await store.exportBackupZip();
      final name = '$kAppName备份-${fmtDate(DateTime.now())}.zip';
      await Share.shareXFiles([
        XFile.fromData(bytes, name: name, mimeType: 'application/zip'),
      ], text: '$kAppName完整备份（含照片）。里面有成本利润，别发给客户和商家。');
    } catch (e) {
      if (mounted) toast(context, '导出失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip', 'json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) {
      if (mounted) toast(context, '读不到这个文件');
      return;
    }
    setState(() => _busy = true);
    try {
      final msg = await store.importBackupBytes(bytes);
      if (mounted) toast(context, msg);
    } catch (e) {
      if (mounted) toast(context, '导入失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreSnapshot() async {
    final snaps = await store.snapshots();
    if (!mounted) return;
    if (snaps.isEmpty) {
      toast(context, '还没有本地快照，保存几次单子后就有了');
      return;
    }
    final picked = await showDialog<File>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('从本地快照恢复'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final f in snaps.take(15))
                ListTile(
                  title: Text(_snapLabel(f.path)),
                  subtitle: const Text('点它恢复到这个时间点'),
                  onTap: () => Navigator.pop(c, f),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final ok = await confirmDialog(
      context,
      '确定恢复？',
      '当前数据会先自动留一份快照，再恢复到所选时间点。恢复后会同步到另一台手机。',
      okText: '恢复',
    );
    if (!ok) return;
    try {
      final msg = await store.restoreSnapshot(picked);
      if (mounted) toast(context, msg);
    } catch (e) {
      if (mounted) toast(context, '恢复失败：$e');
    }
  }

  String _snapLabel(String path) {
    final name = path.split('/').last;
    final ms = int.tryParse(name.replaceAll(RegExp(r'[^0-9]'), ''));
    if (ms == null) return name;
    return fmtDateTime(DateTime.fromMillisecondsSinceEpoch(ms));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
        children: [
          const Text(
            '设置',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: kInk,
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '老板模式',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  store.bossMode ? '已解锁，5 分钟或退到后台自动上锁。' : '已上锁，成本利润不显示。',
                  style: const TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 10),
                if (store.bossMode)
                  OutlinedButton.icon(
                    onPressed: store.lockBoss,
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('立即上锁'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () async {
                      final ok = await store.unlockBoss();
                      if (!ok && context.mounted) toast(context, '没解锁成功，再试一次');
                    },
                    icon: const Icon(Icons.face),
                    label: const Text('解锁老板模式'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('老板账本')),
                    body: AppBackground(
                      child: SafeArea(child: LedgerPage(store: store)),
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.menu_book, color: kOrangeDark, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '老板账本',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          store.bossMode
                              ? '本月毛利、未收款、近 6 个月走势'
                              : '已上锁，解锁老板模式后查看成本和利润',
                          style: const TextStyle(color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    store.bossMode ? Icons.chevron_right : Icons.lock_outline,
                    color: Colors.black45,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '门店',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                LabeledField('店名（客户扫码页显示）', _shopC),
                LabeledField('账号身份（预留）', _ownerC, hint: '以后微信/手机号登录绑定用，现在可不填'),
                const Text(
                  '微信/手机号登录需要开放平台认证和服务器，下一阶段再上；'
                  '现在先用下面的同步账号，两台手机填一样就能自动同步。',
                  style: TextStyle(color: Colors.black45, fontSize: 13),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () async {
                    store.shopName = _shopC.text.trim().isEmpty
                        ? kAppName
                        : _shopC.text.trim();
                    store.ownerId = _ownerC.text.trim();
                    await store.saveSettings();
                    if (context.mounted) toast(context, '已保存');
                  },
                  child: const Text('保存门店设置'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '同步账号（坚果云）',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  store.syncStatus,
                  style: const TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 10),
                LabeledField('坚果云账号（邮箱或手机号）', _userC),
                LabeledField('第三方应用密码（在坚果云网页版生成，不是登录密码）', _appPassC),
                LabeledField(
                  '同步密码（自己定，两台手机填一样的）',
                  _syncPassC,
                  hint: '数据加密用，忘了云端副本解不开，记牢',
                ),
                const Text(
                  '开通方法：坚果云网页版登录 → 账户信息 → 安全选项 → 第三方应用管理 → '
                  '添加应用（名字随便填如「修车管家」）→ 把生成的应用密码填到上面。'
                  '密码只存在这台手机的安全存储里，不要发给任何人。',
                  style: TextStyle(color: Colors.black45, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _saveAndTestSync,
                      icon: const Icon(Icons.cloud_sync),
                      label: const Text('保存并测试同步'),
                    ),
                    OutlinedButton.icon(
                      onPressed: store.syncing ? null : () => store.syncNow(),
                      icon: const Icon(Icons.sync),
                      label: const Text('立即同步'),
                    ),
                    if (store.hasSyncCreds)
                      TextButton(
                        onPressed: () async {
                          final ok = await confirmDialog(
                            context,
                            '清除同步账号？',
                            '只清这台手机上存的账号密码，云端和本地数据都还在。',
                            okText: '清除',
                          );
                          if (ok) await store.clearSyncCreds();
                        },
                        child: const Text('清除同步账号'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '备份与防丢',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  '每次保存自动留本地快照（滚动 30 份）。'
                  '${store.lastBackupAt == null ? '还没导出过完整备份。' : '上次导出备份：${fmtDateTime(DateTime.fromMillisecondsSinceEpoch(store.lastBackupAt!))}'}',
                  style: const TextStyle(color: Colors.black54),
                ),
                if (store.protectedMode)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '⚠ ${store.protectedMsg}',
                      style: const TextStyle(
                        color: Color(0xFFB71C1C),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _exportBackup,
                      icon: const Icon(Icons.archive_outlined),
                      label: const Text('导出完整备份（含照片）'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _importBackup,
                      icon: const Icon(Icons.file_open_outlined),
                      label: const Text('导入备份 / 第三版数据'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _restoreSnapshot,
                      icon: const Icon(Icons.history),
                      label: const Text('从本地快照恢复'),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    '导入支持：新版备份 zip、第三版导出的备份 json。按单号合并，新的覆盖旧的，不会重复。',
                    style: TextStyle(color: Colors.black45, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              '$kAppName 双端版 2.0 · 数据在你自己手机和坚果云里',
              style: TextStyle(color: Colors.black38, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
