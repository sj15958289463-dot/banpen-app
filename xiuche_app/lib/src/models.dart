part of '../main.dart';

// 两个 App 一套代码，靠打包时 --dart-define=APP_FLAVOR 区分：
// retail=修车管家（零售维修单+账本+老板模式），merchant=外包商家（修理厂外包账本）
const String kAppFlavor = String.fromEnvironment(
  'APP_FLAVOR',
  defaultValue: 'retail',
);
const bool kIsMerchantApp = kAppFlavor == 'merchant';
const String kAppName = kIsMerchantApp ? '外包商家' : '修车管家';

// 版本号：每改一版必须与 pubspec.yaml 的 version 一起升（两处同步改）
const String kAppVersion = '2.0.0+12';

// ---------- 通用小工具 ----------

final _rand = Random.secure();

String newId() {
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(16);
  final r = List.generate(
    4,
    (_) => _rand.nextInt(65536).toRadixString(16).padLeft(4, '0'),
  ).join();
  return '$t-$r';
}

String fmtMoney(num v) {
  if (v == v.roundToDouble()) return '¥${v.toInt()}';
  return '¥${v.toStringAsFixed(2)}';
}

String fmtNum(num v) =>
    v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(2);

String two(int n) => n.toString().padLeft(2, '0');
String fmtDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String fmtDateShort(DateTime d) => '${two(d.month)}.${two(d.day)}';
String fmtDateTimeShort(DateTime d) =>
    '${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
String fmtDateTime(DateTime d) =>
    '${fmtDate(d)} ${two(d.hour)}:${two(d.minute)}';
String fmtMonth(DateTime d) => '${d.year}年${d.month}月';

double parseNum(String s) =>
    double.tryParse(s.trim().replaceAll('¥', '').replaceAll(',', '')) ?? 0;

/// 解析各种日期：ISO 字符串 / 毫秒 / Swift Codable 默认（2001-01-01 起秒数）
DateTime? parseAnyDate(dynamic v) {
  if (v == null) return null;
  if (v is num) {
    // Swift JSONEncoder 默认 Date：距 2001-01-01 的秒数（约 7e8 量级）
    // 毫秒时间戳约 1.7e12，秒时间戳约 1.7e9
    if (v > 1e11) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    if (v > 1.2e9)
      return DateTime.fromMillisecondsSinceEpoch((v * 1000).toInt());
    return DateTime.utc(
      2001,
      1,
      1,
    ).add(Duration(milliseconds: (v * 1000).toInt())).toLocal();
  }
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

// ---------- 预设 / 故障码（数据在 data_catalog.dart） ----------

class Preset {
  final String category, part, name, keywords;
  final double price;
  const Preset(this.category, this.part, this.name, this.price, this.keywords);
  String get label => '$part$name';
}

List<Preset> searchPresets(String q) {
  q = q.trim();
  if (q.isEmpty) return const [];
  final hits = kPresets
      .where(
        (p) =>
            p.name.contains(q) ||
            p.part.contains(q) ||
            p.keywords.contains(q) ||
            p.category.contains(q),
      )
      .toList();
  int score(Preset p) =>
      p.name.startsWith(q) ? 0 : (p.part.startsWith(q) ? 1 : 2);
  hits.sort((a, b) {
    final s = score(a).compareTo(score(b));
    return s != 0 ? s : a.part.compareTo(b.part);
  });
  return hits;
}

class FaultInfo {
  final String code, title, category;
  const FaultInfo(this.code, this.title, this.category);
  String get causes =>
      kFaultTemplates[category]?[0] ?? '传感器/执行器本身、线路插头、供电接地或控制模块问题';
  String get checks =>
      kFaultTemplates[category]?[1] ??
      '先看插头松动进水氧化→量供电和接地→量信号→清码路试看是否复现→再怀疑部件本身';
  String get parts => kFaultTemplates[category]?[2] ?? '相关传感器/执行器';
}

// ---------- 业务记录 ----------

class Item {
  String id;
  String part;
  String name;
  double price; // 报价
  double cost; // 成本价（老板模式）
  bool costSet;
  DateTime? createdAt;
  Item({
    String? id,
    this.part = '',
    this.name = '',
    this.price = 0,
    this.cost = 0,
    this.costSet = false,
    this.createdAt,
  }) : id = id ?? newId();
  double get profit => price - cost;
  Map<String, dynamic> toJson() => {
        'id': id,
        'part': part,
        'name': name,
        'price': price,
        'cost': cost,
        'costSet': costSet,
        'createdAt': createdAt?.toIso8601String(),
      };
  factory Item.fromJson(Map<String, dynamic> j) => Item(
        id: j['id']?.toString(),
        part: j['part']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        price: (j['price'] as num?)?.toDouble() ?? 0,
        cost: (j['cost'] as num?)?.toDouble() ?? 0,
        costSet: j['costSet'] == true,
        createdAt: parseAnyDate(j['createdAt']),
      );
  Item clone() => Item.fromJson(toJson());
}

class PhotoRef {
  String name;
  String kind; // damage 受损 / done 完工 / plate 车牌 / other 其他
  PhotoRef(this.name, [this.kind = 'other']);
  String get kindLabel => switch (kind) {
        'damage' => '受损照',
        'done' => '完工照',
        'plate' => '车牌照',
        _ => '照片',
      };
  Map<String, dynamic> toJson() => {'name': name, 'kind': kind};
  factory PhotoRef.fromJson(dynamic j) {
    if (j is String) return PhotoRef(j);
    final m = Map<String, dynamic>.from(j as Map);
    return PhotoRef(
      m['name']?.toString() ?? '',
      m['kind']?.toString() ?? 'other',
    );
  }
}

class FaultRec {
  String id, code, title, note;
  DateTime date;
  FaultRec({
    String? id,
    this.code = '',
    this.title = '',
    this.note = '',
    DateTime? date,
  })  : id = id ?? newId(),
        date = date ?? DateTime.now();
  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'title': title,
        'note': note,
        'date': date.toIso8601String(),
      };
  factory FaultRec.fromJson(Map<String, dynamic> j) => FaultRec(
        id: j['id']?.toString(),
        code: j['code']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        note: j['note']?.toString() ?? '',
        date: parseAnyDate(j['date']),
      );
}

class Annotation {
  String id, photoName, label;
  double x, y; // 相对坐标 0~1
  Annotation({
    String? id,
    this.photoName = '',
    this.x = 0.5,
    this.y = 0.5,
    this.label = '',
  }) : id = id ?? newId();
  Map<String, dynamic> toJson() => {
        'id': id,
        'photoName': photoName,
        'x': x,
        'y': y,
        'label': label,
      };
  factory Annotation.fromJson(Map<String, dynamic> j) => Annotation(
        id: j['id']?.toString(),
        photoName: j['photoName']?.toString() ?? '',
        x: (j['x'] as num?)?.toDouble() ?? 0.5,
        y: (j['y'] as num?)?.toDouble() ?? 0.5,
        label: j['label']?.toString() ?? '',
      );
}

/// 统一记录：type = repair 零售维修单 / merchant 商家 / merchantCar 商家车辆
class Rec {
  String id;
  String type;
  int updatedAt; // 毫秒
  bool deleted;
  String deviceId;
  String? conflictOf; // 非空表示这是某条记录的冲突副本（远端版本）
  // 商家
  String name;
  // 车辆通用
  String merchantId;
  String plate, model, mileage, customer, phone, vin, colorCode, note, status;
  DateTime date;
  DateTime? dueDate;
  double deposit, received;
  String payMethod;
  bool paidLegacy; // 第三版旧字段 paid
  bool settled; // 商家车辆是否已结款
  List<Item> items;
  List<PhotoRef> photos;
  List<FaultRec> faults;
  List<Annotation> annotations;

  Rec({
    String? id,
    required this.type,
    int? updatedAt,
    this.deleted = false,
    this.deviceId = '',
    this.conflictOf,
    this.name = '',
    this.merchantId = '',
    this.plate = '',
    this.model = '',
    this.mileage = '',
    this.customer = '',
    this.phone = '',
    this.vin = '',
    this.colorCode = '',
    this.note = '',
    this.status = '待修',
    DateTime? date,
    this.dueDate,
    this.deposit = 0,
    this.received = 0,
    this.payMethod = '微信',
    this.paidLegacy = false,
    this.settled = false,
    List<Item>? items,
    List<PhotoRef>? photos,
    List<FaultRec>? faults,
    List<Annotation>? annotations,
  })  : id = id ?? newId(),
        updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch,
        date = date ?? DateTime.now(),
        items = items ?? [],
        photos = photos ?? [],
        faults = faults ?? [],
        annotations = annotations ?? [];

  bool get isRepair => type == 'repair';
  bool get isMerchant => type == 'merchant';
  bool get isMerchantCar => type == 'merchantCar';
  bool get isConflictCopy => conflictOf != null;

  double get total => items.fold(0.0, (s, i) => s + i.price);
  double get costTotal =>
      items.fold(0.0, (s, i) => s + (i.costSet ? i.cost : 0));
  bool get hasAnyCost => items.any((i) => i.costSet);
  double get gross => total - costTotal;
  double get paidAmount => isMerchantCar ? received : deposit + received;
  double get owed {
    if (isMerchantCar && settled) return 0;
    if (paidLegacy && paidAmount == 0) return 0;
    final o = total - paidAmount;
    return o > 0 ? o : 0;
  }

  bool get isSettled => total > 0 && owed <= 0;
  String get partsSummary => items
      .map((i) => '${i.part}${i.name}'.trim())
      .where((s) => s.isNotEmpty)
      .join('、');
  String get searchText =>
      '$plate $model $customer $phone $vin $name $note ${items.map((i) => '${i.part}${i.name}').join(' ')}'
          .toLowerCase();

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'updatedAt': updatedAt,
        'deleted': deleted,
        'deviceId': deviceId,
        'conflictOf': conflictOf,
        'name': name,
        'merchantId': merchantId,
        'plate': plate,
        'model': model,
        'mileage': mileage,
        'customer': customer,
        'phone': phone,
        'vin': vin,
        'colorCode': colorCode,
        'note': note,
        'status': status,
        'date': date.toIso8601String(),
        'dueDate': dueDate?.toIso8601String(),
        'deposit': deposit,
        'received': received,
        'payMethod': payMethod,
        'paidLegacy': paidLegacy,
        'settled': settled,
        'items': items.map((e) => e.toJson()).toList(),
        'photos': photos.map((e) => e.toJson()).toList(),
        'faults': faults.map((e) => e.toJson()).toList(),
        'annotations': annotations.map((e) => e.toJson()).toList(),
      };

  factory Rec.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String key, T Function(dynamic) f) =>
        (j[key] as List? ?? const []).map(f).toList();
    return Rec(
      id: j['id']?.toString(),
      type: j['type']?.toString() ?? 'repair',
      updatedAt: (j['updatedAt'] as num?)?.toInt(),
      deleted: j['deleted'] == true,
      deviceId: j['deviceId']?.toString() ?? '',
      conflictOf: j['conflictOf']?.toString(),
      name: j['name']?.toString() ?? '',
      merchantId: j['merchantId']?.toString() ?? '',
      plate: j['plate']?.toString() ?? '',
      model: j['model']?.toString() ?? '',
      mileage: j['mileage']?.toString() ?? '',
      customer: j['customer']?.toString() ?? '',
      phone: j['phone']?.toString() ?? '',
      vin: j['vin']?.toString() ?? '',
      colorCode: j['colorCode']?.toString() ?? '',
      note: j['note']?.toString() ?? '',
      status: j['status']?.toString() ?? '待修',
      date: parseAnyDate(j['date']),
      dueDate: parseAnyDate(j['dueDate']),
      deposit: (j['deposit'] as num?)?.toDouble() ?? 0,
      received: (j['received'] as num?)?.toDouble() ?? 0,
      payMethod: j['payMethod']?.toString() ?? '微信',
      paidLegacy: j['paidLegacy'] == true || j['paid'] == true,
      settled: j['settled'] == true,
      items: list(
        'items',
        (e) => Item.fromJson(Map<String, dynamic>.from(e as Map)),
      ),
      photos: list('photos', (e) => PhotoRef.fromJson(e)),
      faults: list(
        'faults',
        (e) => FaultRec.fromJson(Map<String, dynamic>.from(e as Map)),
      ),
      annotations: list(
        'annotations',
        (e) => Annotation.fromJson(Map<String, dynamic>.from(e as Map)),
      ),
    );
  }

  Rec clone() => Rec.fromJson(toJson());

  /// 内容哈希（同步冲突判断用，不含 updatedAt/deviceId 本身的变化噪音时由调用方决定）
  String get contentHash {
    final j = toJson()
      ..remove('updatedAt')
      ..remove('deviceId');
    return sha256.convert(utf8.encode(jsonEncode(j))).toString();
  }
}

/// 第三版 Swift 备份 -> 新记录。返回 (记录, 照片名->base64)
(List<Rec>, Map<String, String>) parseLegacyBackup(dynamic root) {
  final photos = <String, String>{};
  List<dynamic> repairs = const [];
  if (root is Map) {
    repairs = (root['repairs'] as List?) ?? const [];
    final p = root['photos'];
    if (p is Map) {
      p.forEach((k, v) => photos[k.toString()] = v.toString());
    }
  } else if (root is List) {
    repairs = root;
  }
  final recs = <Rec>[];
  for (final e in repairs) {
    if (e is! Map) continue;
    final j = Map<String, dynamic>.from(e);
    // 字段名基本一致，补 type 与 faultRecords->faults、photoAnnotations->annotations
    j['type'] = 'repair';
    j['faults'] = j['faultRecords'] ?? j['faults'] ?? const [];
    j['annotations'] = j['photoAnnotations'] ?? j['annotations'] ?? const [];
    final r = Rec.fromJson(j);
    r.updatedAt = r.date.millisecondsSinceEpoch;
    recs.add(r);
  }
  return (recs, photos);
}

// ---------- 车牌 / VIN ----------

const String kProvinces = '京津沪渝冀豫云辽黑湘皖鲁新苏浙赣鄂桂甘晋蒙陕吉闽贵粤青藏川宁琼';

String normalizePlateText(String text) =>
    text.toUpperCase().replaceAll(RegExp(r'[\s·.\-•]'), '');

List<String> extractPlates(String text) {
  final t = normalizePlateText(text);
  final re = RegExp('[$kProvinces][A-Z][A-Z0-9]{4}[A-Z0-9警学挂领使港澳][A-Z0-9]?');
  final found = <String>[];
  for (final m in re.allMatches(t)) {
    final s = m.group(0)!;
    if (!found.contains(s)) found.add(s);
    // 8 位匹配时也给出前 7 位候选（后面跟数字时可能误吞）
    if (s.length == 8) {
      final seven = s.substring(0, 7);
      if (!found.contains(seven)) found.add(seven);
    }
  }
  if (found.isEmpty) {
    // 放宽一档：省份字认对、后面 6-7 位字母数字就先当候选，
    // OCR 把字母认成数字（如 B 认成 8）时也能捞回来，用户核对可改
    final loose = RegExp('[$kProvinces][A-Z0-9]{6,7}');
    for (final m in loose.allMatches(t)) {
      final s = m.group(0)!;
      if (!found.contains(s)) found.add(s);
    }
  }
  found.sort((a, b) => b.length.compareTo(a.length));
  return found;
}

bool isValidPlate(String plate) {
  final p = normalizePlateText(plate);
  return extractPlates(p).contains(p) && (p.length == 7 || p.length == 8);
}

String normalizeVin(String text) =>
    text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

bool isValidVin(String vin) {
  final v = normalizeVin(vin);
  return v.length == 17 &&
      !v.contains('I') &&
      !v.contains('O') &&
      !v.contains('Q');
}

/// 从文字里找 VIN，返回 (vin, 是否纠错过 O->0 I->1 Q->0)
(String, bool)? extractVin(String text) {
  final t = normalizeVin(text);
  if (t.length < 17) return null;
  for (var i = 0; i + 17 <= t.length; i++) {
    final w = t.substring(i, i + 17);
    if (isValidVin(w)) return (w, false);
  }
  for (var i = 0; i + 17 <= t.length; i++) {
    final w = t.substring(i, i + 17);
    final fixed =
        w.replaceAll('O', '0').replaceAll('I', '1').replaceAll('Q', '0');
    if (fixed != w && isValidVin(fixed)) return (fixed, true);
  }
  return null;
}

int? vinModelYear(String vin) {
  final v = normalizeVin(vin);
  if (v.length != 17) return null;
  const letterYears = {
    'A': 2010,
    'B': 2011,
    'C': 2012,
    'D': 2013,
    'E': 2014,
    'F': 2015,
    'G': 2016,
    'H': 2017,
    'J': 2018,
    'K': 2019,
    'L': 2020,
    'M': 2021,
    'N': 2022,
    'P': 2023,
    'R': 2024,
    'S': 2025,
    'T': 2026,
    'V': 2027,
    'W': 2028,
    'X': 2029,
    'Y': 2030,
  };
  final code = v[9];
  if (letterYears.containsKey(code)) return letterYears[code];
  final d = int.tryParse(code);
  if (d != null && d >= 1 && d <= 9) return 2000 + d;
  return null;
}

String? vinOfflineInfo(String vin) {
  final v = normalizeVin(vin);
  if (v.length != 17) return null;
  final parts = <String>[];
  final maker = kWmiTable[v.substring(0, 3)];
  if (maker != null) parts.add(maker);
  final year = vinModelYear(v);
  if (year != null) parts.add('$year款');
  if (parts.isEmpty) {
    return isValidVin(v) ? '车架号格式正确（厂家不在离线表里）' : '车架号含 I/O/Q 或位数不对，请核对';
  }
  return '${parts.join(' · ')}（离线解码）';
}

const List<String> kStatuses = ['待修', '维修中', '已完工', '已交车'];
const List<String> kPayMethods = ['微信', '支付宝', '现金', '保险', '月结', '其他'];
