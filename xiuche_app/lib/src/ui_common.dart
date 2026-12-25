part of '../main.dart';

const kOrange = Color(0xFFFF7A00);
const kOrangeDark = Color(0xFFF25C05);
const kInk = Color(0xFF263238);

class AppBackground extends StatelessWidget {
  final Widget child;
  const AppBackground({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE3C2), Color(0xFFF4F7FA), Color(0xFFDCE9F5)],
          stops: [0, 0.45, 1],
        ),
      ),
      child: child,
    );
  }
}

/// 左上角品牌标题：橙色 logo 图标 + 修车管家
class LogoTitle extends StatelessWidget {
  final String? subtitle;
  const LogoTitle({super.key, this.subtitle});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFF8A00), Color(0xFFF25C05)],
            ),
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(
            Icons.directions_car,
            color: Colors.white,
            size: 28,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '修车管家',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: kInk,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Text(subtitle!, style: const TextStyle(color: Colors.black54)),
            ],
          ),
        ),
      ],
    );
  }
}

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.58),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: card,
      ),
    );
  }
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
  );
}

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String body, {
  String okText = '确定',
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: Colors.red)
              : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(okText),
        ),
      ],
    ),
  );
  return r ?? false;
}

class LabeledField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final TextInputType? keyboard;
  final int maxLines;
  final String? hint;
  final ValueChanged<String>? onChanged;
  const LabeledField(
    this.label,
    this.controller, {
    super.key,
    this.keyboard,
    this.maxLines = 1,
    this.hint,
    this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        maxLines: maxLines,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 17),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.75),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
      ),
    );
  }
}

class DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool nullable;
  final bool showTime;
  const DateField(
    this.label,
    this.value,
    this.onChanged, {
    super.key,
    this.nullable = false,
    this.showTime = false,
  });
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final now = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: value ?? now,
            firstDate: DateTime(now.year - 5),
            lastDate: DateTime(now.year + 2),
            locale: const Locale('zh', 'CN'),
          );
          if (picked != null) {
            // 带时间的字段改日期时保留原来的时分（新增时自动记的当前时间）
            onChanged(
              showTime && value != null
                  ? DateTime(
                      picked.year,
                      picked.month,
                      picked.day,
                      value!.hour,
                      value!.minute,
                    )
                  : picked,
            );
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(Icons.calendar_month, size: 20, color: kOrangeDark),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(color: Colors.black54)),
              const Spacer(),
              Text(
                value == null
                    ? '未填'
                    : (showTime ? fmtDateTime(value!) : fmtDate(value!)),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (nullable && value != null)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => onChanged(null),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget statusChip(String status) {
  final color = switch (status) {
    '维修中' => kOrange,
    '已完工' => const Color(0xFF2EAF4F),
    '已交车' => const Color(0xFF2B7DE0),
    _ => Colors.grey,
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      status,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
    ),
  );
}

Future<ImageSource?> pickPhotoSource(BuildContext context) {
  return showModalBottomSheet<ImageSource>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera, color: kOrangeDark),
            title: const Text('拍照'),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library, color: kOrangeDark),
            title: const Text('从相册选'),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
}

/// 照片区：按受损/完工分类添加，点开大图可标注，长按删除
class PhotoSection extends StatelessWidget {
  final AppStore store;
  final List<PhotoRef> photos;
  final List<Annotation> annotations;
  final VoidCallback onChanged;
  final bool merchantStyle;
  const PhotoSection({
    super.key,
    required this.store,
    required this.photos,
    required this.annotations,
    required this.onChanged,
    this.merchantStyle = false,
  });

  Future<void> _add(BuildContext context, String kind) async {
    final source = await pickPhotoSource(context);
    if (source == null || !context.mounted) return;
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 78,
    );
    if (picked == null) return;
    final name = await store.savePickedPhoto(picked);
    if (name == null) {
      if (context.mounted) toast(context, '照片保存失败，再试一次');
      return;
    }
    photos.add(PhotoRef(name, kind));
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '照片',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            if (merchantStyle) ...[
              TextButton.icon(
                onPressed: () => _add(context, 'damage'),
                icon: const Icon(Icons.add_a_photo, size: 18),
                label: const Text('受损照'),
              ),
              TextButton.icon(
                onPressed: () => _add(context, 'done'),
                icon: const Icon(Icons.task_alt, size: 18),
                label: const Text('完工照'),
              ),
            ] else
              TextButton.icon(
                onPressed: () => _add(context, 'other'),
                icon: const Icon(Icons.add_a_photo, size: 18),
                label: const Text('加照片'),
              ),
          ],
        ),
        if (photos.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '还没有照片，拍车牌、受损处、完工效果都存这里',
              style: TextStyle(color: Colors.black45),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in photos)
                GestureDetector(
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PhotoViewerPage(
                          store: store,
                          photo: p,
                          annotations: annotations,
                          onChanged: onChanged,
                        ),
                      ),
                    );
                    onChanged();
                  },
                  onLongPress: () async {
                    final ok = await confirmDialog(
                      context,
                      '删除这张照片？',
                      '只从这张单子里移除，云端旧照片不自动清理。',
                      danger: true,
                      okText: '删除',
                    );
                    if (ok) {
                      photos.remove(p);
                      annotations.removeWhere((a) => a.photoName == p.name);
                      onChanged();
                    }
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        Image.file(
                          store.photoFile(p.name),
                          width: 104,
                          height: 104,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 104,
                            height: 104,
                            color: Colors.black12,
                            child: const Icon(
                              Icons.broken_image,
                              color: Colors.black38,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              p.kindLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                        if (annotations.any((a) => a.photoName == p.name))
                          const Positioned(
                            right: 4,
                            top: 4,
                            child: Icon(Icons.place, color: kOrange, size: 20),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// 添加/编辑单个项目（预设联想 + 老板模式历史报价提醒）
Future<Item?> showItemDialog(
  BuildContext context, {
  required AppStore store,
  required String plate,
  String? excludeRecId,
  Item? existing,
}) {
  final partC = TextEditingController(text: existing?.part ?? '');
  final nameC = TextEditingController(text: existing?.name ?? '');
  final priceC = TextEditingController(
    text: existing == null ? '' : fmtNum(existing.price),
  );
  final costC = TextEditingController(
    text: existing != null && existing.costSet ? fmtNum(existing.cost) : '',
  );
  final searchC = TextEditingController();
  return showDialog<Item>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) {
        final suggestions = searchPresets(searchC.text).take(6).toList();
        (Rec, Item)? history;
        if (store.bossMode && nameC.text.trim().isNotEmpty) {
          history = store.lastSameItem(
            plate,
            partC.text.trim(),
            nameC.text.trim(),
            excludeId: excludeRecId,
          );
          if (history != null &&
              existing != null &&
              history.$2.id == existing.id) {
            history = null;
          }
        }
        final hist = history;
        final price = parseNum(priceC.text);
        final warnDiff =
            hist != null &&
            price > 0 &&
            hist.$2.price > 0 &&
            (price - hist.$2.price).abs() > 100 &&
            (price - hist.$2.price).abs() / hist.$2.price > 0.3;
        return AlertDialog(
          title: Text(existing == null ? '添加项目' : '编辑项目'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LabeledField(
                  '搜预设（打字联想，如：喷漆、刹车、保养）',
                  searchC,
                  onChanged: (_) => setState(() {}),
                ),
                for (final p in suggestions)
                  ListTile(
                    dense: true,
                    title: Text('${p.part}${p.name}'),
                    subtitle: Text(p.category),
                    trailing: Text(
                      fmtMoney(p.price),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: kOrangeDark,
                      ),
                    ),
                    onTap: () => setState(() {
                      partC.text = p.part;
                      nameC.text = p.name;
                      priceC.text = fmtNum(p.price);
                      searchC.clear();
                    }),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: LabeledField(
                        '部位',
                        partC,
                        hint: '如：左前门',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LabeledField(
                        '项目',
                        nameC,
                        hint: '如：钣金喷漆',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                LabeledField(
                  '报价（给客户/商家的价）',
                  priceC,
                  keyboard: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (store.bossMode)
                  LabeledField(
                    '成本价（只有老板模式看得到）',
                    costC,
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                if (hist != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '上次同项目：${fmtDate(hist.$1.date)} ${hist.$1.plate} '
                          '报价 ${fmtMoney(hist.$2.price)}'
                          '${hist.$2.costSet ? '，成本 ${fmtMoney(hist.$2.cost)}' : ''}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        if (warnDiff)
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text(
                              '⚠ 这次报价和上次差得有点多，核对一下别报错',
                              style: TextStyle(
                                color: Colors.red,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => setState(() {
                              priceC.text = fmtNum(hist.$2.price);
                              if (hist.$2.costSet)
                                costC.text = fmtNum(hist.$2.cost);
                            }),
                            child: const Text('沿用上次报价'),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (nameC.text.trim().isEmpty && partC.text.trim().isEmpty) {
                  toast(c, '部位和项目至少填一个');
                  return;
                }
                final item =
                    existing?.clone() ?? Item(createdAt: DateTime.now());
                item.part = partC.text.trim();
                item.name = nameC.text.trim();
                item.price = parseNum(priceC.text);
                if (store.bossMode) {
                  item.cost = parseNum(costC.text);
                  item.costSet = costC.text.trim().isNotEmpty;
                }
                item.createdAt ??= DateTime.now();
                Navigator.pop(c, item);
              },
              child: const Text('保存项目'),
            ),
          ],
        );
      },
    ),
  );
}

/// 项目清单（老板模式才露成本利润）
class ItemListEditor extends StatelessWidget {
  final AppStore store;
  final Rec rec;
  final VoidCallback onChanged;
  const ItemListEditor({
    super.key,
    required this.store,
    required this.rec,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '维修项目',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('添加项目'),
              onPressed: () async {
                final item = await showItemDialog(
                  context,
                  store: store,
                  plate: rec.plate,
                  excludeRecId: rec.id,
                );
                if (item != null) {
                  rec.items.add(item);
                  onChanged();
                }
              },
            ),
          ],
        ),
        if (rec.items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '还没有项目，点「添加项目」搜预设或手填',
              style: TextStyle(color: Colors.black45),
            ),
          ),
        for (var i = 0; i < rec.items.length; i++)
          Builder(
            builder: (context) {
              final item = rec.items[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${item.part}${item.name}'.trim().isEmpty
                      ? '维修项目'
                      : '${item.part}${item.name}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    if (item.createdAt != null)
                      '${fmtDateTime(item.createdAt!)} 添加',
                    if (store.bossMode)
                      item.costSet
                          ? '成本 ${fmtMoney(item.cost)} · 赚 ${fmtMoney(item.profit)}'
                          : '成本未填',
                  ].join('  '),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      fmtMoney(item.price),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.black38,
                      ),
                      onPressed: () {
                        rec.items.removeAt(i);
                        onChanged();
                      },
                    ),
                  ],
                ),
                onTap: () async {
                  final edited = await showItemDialog(
                    context,
                    store: store,
                    plate: rec.plate,
                    excludeRecId: rec.id,
                    existing: item,
                  );
                  if (edited != null) {
                    rec.items[i] = edited;
                    onChanged();
                  }
                },
              );
            },
          ),
        const Divider(),
        Row(
          children: [
            const Text(
              '合计',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            Text(
              fmtMoney(rec.total),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: kOrangeDark,
              ),
            ),
          ],
        ),
        if (store.bossMode)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const Text('总成本 / 毛利', style: TextStyle(color: Colors.black54)),
                const Spacer(),
                Text(
                  '${fmtMoney(rec.costTotal)} / ${fmtMoney(rec.gross)}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFC62828),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

void openRecDetail(BuildContext context, AppStore store, String recId) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => RecDetailPage(store: store, recId: recId),
    ),
  );
}

void openMerchantDetail(
  BuildContext context,
  AppStore store,
  String merchantId,
) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => MerchantDetailPage(store: store, merchantId: merchantId),
    ),
  );
}

/// 同步状态条 + 冲突提醒
class SyncBanner extends StatelessWidget {
  final AppStore store;
  const SyncBanner({super.key, required this.store});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (store.protectedMode)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '⚠ ${store.protectedMsg}',
              style: const TextStyle(
                color: Color(0xFFB71C1C),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (store.conflicts.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '有 ${store.conflicts.length} 条记录两边都改过，点这里处理冲突',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () => showConflictDialog(context, store),
                  child: const Text('处理'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> showConflictDialog(BuildContext context, AppStore store) async {
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: const Text('处理同步冲突'),
        content: SizedBox(
          width: double.maxFinite,
          child: store.conflicts.isEmpty
              ? const Text('冲突都处理完了。')
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final copy in store.conflicts)
                      Builder(
                        builder: (context) {
                          final mine = store.byId(copy.conflictOf ?? '');
                          String desc(Rec? r) => r == null
                              ? '（已不存在）'
                              : '${r.plate} ${r.model} ${r.partsSummary} 合计${fmtMoney(r.total)} '
                                    '改于${fmtDateTime(DateTime.fromMillisecondsSinceEpoch(r.updatedAt))}';
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('本机版：${desc(mine)}'),
                                  const SizedBox(height: 4),
                                  Text('另一台的版本：${desc(copy)}'),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      TextButton(
                                        onPressed: () async {
                                          await store.resolveConflict(
                                            copy,
                                            useRemote: false,
                                          );
                                          setState(() {});
                                        },
                                        child: const Text('保留本机版'),
                                      ),
                                      FilledButton(
                                        onPressed: () async {
                                          await store.resolveConflict(
                                            copy,
                                            useRemote: true,
                                          );
                                          setState(() {});
                                        },
                                        child: const Text('用另一台的'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('关闭'),
          ),
        ],
      ),
    ),
  );
}
