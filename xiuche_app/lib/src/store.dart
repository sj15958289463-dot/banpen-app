part of '../main.dart';

Uint8List _compressPhotoBytes(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    var image = decoded;
    final longest = max(image.width, image.height);
    if (longest > 1600) {
      final scale = 1600 / longest;
      image = img.copyResize(
        image,
        width: (image.width * scale).round(),
        height: (image.height * scale).round(),
      );
    }
    return Uint8List.fromList(img.encodeJpg(image, quality: 72));
  } catch (_) {
    return bytes;
  }
}

class AppStore extends ChangeNotifier {
  static const _secure = FlutterSecureStorage();
  static const String webDavBase = 'https://dav.jianguoyun.com/dav/';
  static const String syncRoot = kIsMerchantApp ? 'waibao-sync' : 'xiuche-sync';

  Directory? _base;
  final Map<String, Rec> records = {};
  Map<String, dynamic> _syncState = {};
  String deviceId = '';
  String shopName = kAppName;
  String ownerId = ''; // 预留：以后微信/手机号登录的用户身份
  int? lastSyncAt;
  int? lastBackupAt;
  bool protectedMode = false;
  String protectedMsg = '';
  bool ready = false;

  // 老板模式
  bool bossMode = false;
  Timer? _bossTimer;

  // 同步
  String syncStatus = '未同步';
  bool syncing = false;
  bool hasSyncCreds = false;
  String syncUserName = '';
  String _syncUser = '', _syncAppPass = '', _syncPassword = '';
  Timer? _syncDebounce;
  int _lastSnapMs = 0;

  Directory get baseDir => _base!;
  Directory get photosDir => Directory('${_base!.path}/photos');
  Directory get snapsDir => Directory('${_base!.path}/snapshots');
  File get _dataFile => File('${_base!.path}/data.json');
  File photoFile(String name) =>
      File('${photosDir.path}/${name.split('/').last}');

  List<Rec> get repairs => _sorted(
    records.values.where((r) => r.isRepair && !r.deleted && !r.isConflictCopy),
  );
  List<Rec> get merchants => _sorted(
    records.values.where(
      (r) => r.isMerchant && !r.deleted && !r.isConflictCopy,
    ),
    byName: true,
  );
  List<Rec> merchantCars(String merchantId) => _sorted(
    records.values.where(
      (r) =>
          r.isMerchantCar &&
          r.merchantId == merchantId &&
          !r.deleted &&
          !r.isConflictCopy,
    ),
  );
  List<Rec> get allJobs => _sorted(
    records.values.where(
      (r) => (r.isRepair || r.isMerchantCar) && !r.deleted && !r.isConflictCopy,
    ),
  );
  List<Rec> get conflicts =>
      records.values.where((r) => r.isConflictCopy && !r.deleted).toList();

  List<Rec> _sorted(Iterable<Rec> it, {bool byName = false}) {
    final l = it.toList();
    if (byName) {
      l.sort((a, b) => a.name.compareTo(b.name));
    } else {
      l.sort((a, b) => b.date.compareTo(a.date));
    }
    return l;
  }

  Rec? byId(String id) => records[id];
  String merchantName(String id) => records[id]?.name ?? '未知商家';

  Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    _base = Directory('${docs.path}/xiuche');
    await photosDir.create(recursive: true);
    await snapsDir.create(recursive: true);
    deviceId = await _secure.read(key: 'device_id') ?? '';
    if (deviceId.isEmpty) {
      deviceId = newId();
      await _secure.write(key: 'device_id', value: deviceId);
    }
    await _load();
    _syncUser = await _secure.read(key: 'sync_user') ?? '';
    _syncAppPass = await _secure.read(key: 'sync_app_pass') ?? '';
    _syncPassword = await _secure.read(key: 'sync_password') ?? '';
    hasSyncCreds =
        _syncUser.isNotEmpty &&
        _syncAppPass.isNotEmpty &&
        _syncPassword.isNotEmpty;
    syncUserName = _syncUser;
    syncStatus = hasSyncCreds
        ? (lastSyncAt == null
              ? '已设置同步账号，还没同步过'
              : '上次同步 ${fmtDateTime(DateTime.fromMillisecondsSinceEpoch(lastSyncAt!))}')
        : '未设置同步账号（设置页里开通坚果云同步）';
    ready = true;
    notifyListeners();
    if (hasSyncCreds) {
      Timer(const Duration(seconds: 3), () => syncNow());
    }
  }

  Map<String, dynamic> _metaJson() => {
    'version': 4,
    'deviceId': deviceId,
    'shopName': shopName,
    'ownerId': ownerId,
    'lastSyncAt': lastSyncAt,
    'lastBackupAt': lastBackupAt,
    'records': records.values.map((r) => r.toJson()).toList(),
    'syncState': _syncState,
  };

  bool _applyMeta(Map<String, dynamic> j) {
    try {
      shopName = j['shopName']?.toString() ?? shopName;
      ownerId = j['ownerId']?.toString() ?? '';
      lastSyncAt = (j['lastSyncAt'] as num?)?.toInt();
      lastBackupAt = (j['lastBackupAt'] as num?)?.toInt();
      _syncState = Map<String, dynamic>.from(j['syncState'] as Map? ?? {});
      records.clear();
      for (final e in (j['records'] as List? ?? const [])) {
        final r = Rec.fromJson(Map<String, dynamic>.from(e as Map));
        records[r.id] = r;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _load() async {
    if (!await _dataFile.exists()) return;
    try {
      final text = await _dataFile.readAsString();
      final j = jsonDecode(text);
      if (j is Map && _applyMeta(Map<String, dynamic>.from(j))) return;
      throw const FormatException('数据格式不对');
    } catch (e) {
      // 防丢：原文件先完整保留一份，绝不静默变空覆盖
      protectedMode = true;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      try {
        await _dataFile.copy('${_base!.path}/data_corrupt_$stamp.json');
      } catch (_) {}
      // 尝试从最近快照恢复
      final snaps = await _snapshotFiles();
      for (final f in snaps) {
        try {
          final j = jsonDecode(await f.readAsString());
          if (j is Map && _applyMeta(Map<String, dynamic>.from(j))) {
            protectedMsg =
                '主数据文件损坏，已从本地快照恢复。损坏原件已保留（data_corrupt_$stamp.json），没有被覆盖。';
            return;
          }
        } catch (_) {}
      }
      protectedMsg =
          '主数据文件损坏且无可用快照，已保留损坏原件（data_corrupt_$stamp.json）。'
          '请从备份或同步云端恢复，不要急着新建数据覆盖。';
    }
  }

  Future<List<File>> _snapshotFiles() async {
    if (!await snapsDir.exists()) return [];
    final files = await snapsDir
        .list()
        .where((e) => e is File && e.path.endsWith('.json'))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  Future<List<File>> snapshots() => _snapshotFiles();

  /// 原子写 + 自动快照（滚动保留 30 份）
  Future<void> save({bool snapshot = true}) async {
    if (_base == null) return;
    final text = jsonEncode(_metaJson());
    final tmp = File('${_base!.path}/data.json.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(_dataFile.path);
    if (snapshot) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastSnapMs > 2000) {
        _lastSnapMs = now;
        try {
          await File('${snapsDir.path}/snap_$now.json').writeAsString(text);
          final snaps = await _snapshotFiles();
          for (final f in snaps.skip(30)) {
            await f.delete();
          }
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  Future<void> upsert(Rec rec) async {
    rec.updatedAt = DateTime.now().millisecondsSinceEpoch;
    rec.deviceId = deviceId;
    records[rec.id] = rec;
    await save();
    _scheduleSync();
  }

  Future<void> deleteRec(Rec rec) async {
    rec.deleted = true;
    await upsert(rec);
  }

  Future<void> saveSettings() async {
    await save(snapshot: false);
  }

  // ---------- 照片 ----------
  Future<String?> savePickedPhoto(XFile picked) async {
    try {
      final name = '${newId()}.jpg';
      final bytes = await picked.readAsBytes();
      final out = bytes.length > 700 * 1024
          ? await compute(_compressPhotoBytes, bytes)
          : bytes;
      await photoFile(name).writeAsBytes(out, flush: true);
      return name;
    } catch (_) {
      return null;
    }
  }

  // ---------- 老板模式 ----------
  Future<bool> unlockBoss() async {
    try {
      final auth = LocalAuthentication();
      final supported = await auth.isDeviceSupported();
      if (!supported) {
        // 设备没设锁屏：仍允许打开，但由界面先警告
        bossMode = true;
        _armBossTimer();
        notifyListeners();
        return true;
      }
      final ok = await auth.authenticate(
        localizedReason: '验证身份后查看成本和利润',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
      if (ok) {
        bossMode = true;
        _armBossTimer();
        notifyListeners();
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  void _armBossTimer() {
    _bossTimer?.cancel();
    _bossTimer = Timer(const Duration(minutes: 5), lockBoss);
  }

  void lockBoss() {
    if (!bossMode) return;
    bossMode = false;
    _bossTimer?.cancel();
    notifyListeners();
  }

  // ---------- 历史报价 ----------
  List<Rec> samePlateJobs(String plate, {String? excludeId}) {
    final p = normalizePlateText(plate);
    if (p.isEmpty) return const [];
    return allJobs
        .where((r) => r.id != excludeId && normalizePlateText(r.plate) == p)
        .toList();
  }

  (Rec, Item)? lastSameItem(
    String plate,
    String part,
    String name, {
    String? excludeId,
  }) {
    for (final r in samePlateJobs(plate, excludeId: excludeId)) {
      for (final i in r.items) {
        if (i.name == name && (part.isEmpty || i.part == part)) return (r, i);
      }
    }
    // 同车没找到，再找所有车同项目最近一次
    for (final r in allJobs) {
      if (r.id == excludeId) continue;
      for (final i in r.items) {
        if (i.name == name && i.part == part) return (r, i);
      }
    }
    return null;
  }

  // ---------- 备份导出 / 导入 ----------
  Future<Uint8List> exportBackupZip() async {
    final archive = arc.Archive();
    final meta = utf8.encode(jsonEncode(_metaJson()));
    archive.addFile(arc.ArchiveFile('data.json', meta.length, meta));
    final names = <String>{};
    for (final r in records.values) {
      for (final p in r.photos) {
        names.add(p.name);
      }
    }
    for (final name in names) {
      final f = photoFile(name);
      if (await f.exists()) {
        final bytes = await f.readAsBytes();
        archive.addFile(arc.ArchiveFile('photos/$name', bytes.length, bytes));
      }
    }
    lastBackupAt = DateTime.now().millisecondsSinceEpoch;
    await save(snapshot: false);
    return Uint8List.fromList(arc.ZipEncoder().encode(archive) ?? const []);
  }

  /// 导入新版 zip / 新版 json / 第三版备份 json。返回结果说明，失败抛异常带中文原因。
  Future<String> importBackupBytes(Uint8List bytes) async {
    var added = 0, updated = 0, kept = 0, photoCount = 0;
    void mergeRec(Rec incoming) {
      final local = records[incoming.id];
      if (local == null) {
        records[incoming.id] = incoming;
        added++;
      } else if (incoming.updatedAt >= local.updatedAt) {
        records[incoming.id] = incoming;
        updated++;
      } else {
        kept++;
      }
    }

    if (bytes.length > 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      final archive = arc.ZipDecoder().decodeBytes(bytes);
      Map<String, dynamic>? meta;
      for (final f in archive.files) {
        if (!f.isFile) continue;
        final content = f.content as List<int>;
        if (f.name == 'data.json') {
          meta = Map<String, dynamic>.from(
            jsonDecode(utf8.decode(content)) as Map,
          );
        } else if (f.name.startsWith('photos/')) {
          final name = f.name.split('/').last;
          if (name.isNotEmpty && !await photoFile(name).exists()) {
            await photoFile(name).writeAsBytes(content);
            photoCount++;
          }
        }
      }
      if (meta == null) throw '这个 zip 里没有 data.json，不是修车管家的备份包';
      for (final e in (meta['records'] as List? ?? const [])) {
        mergeRec(Rec.fromJson(Map<String, dynamic>.from(e as Map)));
      }
      if ((meta['shopName']?.toString() ?? '').isNotEmpty) {
        shopName = meta['shopName'].toString();
      }
    } else {
      final root = jsonDecode(utf8.decode(bytes));
      if (root is Map && root['records'] is List) {
        for (final e in root['records'] as List) {
          mergeRec(Rec.fromJson(Map<String, dynamic>.from(e as Map)));
        }
      } else {
        // 第三版备份
        final (recs, photosB64) = parseLegacyBackup(root);
        if (recs.isEmpty) throw '没认出这个文件：不是新版备份，也不是第三版备份';
        for (final entry in photosB64.entries) {
          final name = entry.key.split('/').last;
          if (name.isEmpty) continue;
          try {
            await photoFile(name).writeAsBytes(base64Decode(entry.value));
            photoCount++;
          } catch (_) {}
        }
        for (final r in recs) {
          mergeRec(r);
        }
      }
    }
    await save();
    _scheduleSync();
    return '导入完成：新增 $added 条，更新 $updated 条，本地较新保留 $kept 条，照片 $photoCount 张';
  }

  Future<String> restoreSnapshot(File f) async {
    await save(); // 先把当前状态也快照一份
    final j = jsonDecode(await f.readAsString());
    if (j is! Map || !_applyMeta(Map<String, dynamic>.from(j))) {
      throw '这份快照读不出来';
    }
    protectedMode = false;
    protectedMsg = '';
    await save();
    _scheduleSync();
    return '已恢复到 ${f.path.split('/').last} 的状态，恢复前的状态也留了快照';
  }

  // ---------- 同步账号 ----------
  Future<void> saveSyncCreds(
    String user,
    String appPass,
    String syncPassword,
  ) async {
    _syncUser = user.trim();
    _syncAppPass = appPass.trim();
    _syncPassword = syncPassword;
    await _secure.write(key: 'sync_user', value: _syncUser);
    await _secure.write(key: 'sync_app_pass', value: _syncAppPass);
    await _secure.write(key: 'sync_password', value: _syncPassword);
    hasSyncCreds =
        _syncUser.isNotEmpty &&
        _syncAppPass.isNotEmpty &&
        _syncPassword.isNotEmpty;
    syncUserName = _syncUser;
    notifyListeners();
  }

  Future<void> clearSyncCreds() async {
    _syncUser = _syncAppPass = _syncPassword = '';
    hasSyncCreds = false;
    syncUserName = '';
    syncStatus = '已清除同步账号（云端数据还在，本地数据不受影响）';
    await _secure.delete(key: 'sync_user');
    await _secure.delete(key: 'sync_app_pass');
    await _secure.delete(key: 'sync_password');
    notifyListeners();
  }

  void _scheduleSync() {
    if (!hasSyncCreds) return;
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 8), () => syncNow());
  }

  // ---------- 加密 ----------
  Future<cg.SecretKey> _deriveKey() async {
    final salt = sha256
        .convert(utf8.encode('xiuche-sync-v1:${_syncUser.toLowerCase()}'))
        .bytes;
    final pbkdf2 = cg.Pbkdf2(
      macAlgorithm: cg.Hmac.sha256(),
      iterations: 60000,
      bits: 256,
    );
    return pbkdf2.deriveKeyFromPassword(
      password: _syncPassword,
      nonce: salt.sublist(0, 16),
    );
  }

  Future<Uint8List> _encrypt(cg.SecretKey key, List<int> plain) async {
    final algo = cg.AesGcm.with256bits();
    final nonce = List<int>.generate(12, (_) => _rand.nextInt(256));
    final box = await algo.encrypt(plain, secretKey: key, nonce: nonce);
    return Uint8List.fromList([...utf8.encode('XC1'), ...box.concatenation()]);
  }

  Future<Uint8List> _decrypt(cg.SecretKey key, List<int> data) async {
    if (data.length < 3 || utf8.decode(data.sublist(0, 3)) != 'XC1') {
      throw '云端文件格式不对';
    }
    final box = cg.SecretBox.fromConcatenation(
      data.sublist(3),
      nonceLength: 12,
      macLength: 16,
    );
    final clear = await cg.AesGcm.with256bits().decrypt(box, secretKey: key);
    return Uint8List.fromList(clear);
  }

  // ---------- WebDAV ----------
  String get _authHeader =>
      'Basic ${base64Encode(utf8.encode('$_syncUser:$_syncAppPass'))}';

  Uri _davUri(String path) => Uri.parse(
    '$webDavBase${path.split('/').map(Uri.encodeComponent).join('/')}',
  );

  Future<http.Response> _dav(
    String method,
    String path, {
    List<int>? body,
    Map<String, String>? headers,
  }) async {
    final req = http.Request(method, _davUri(path));
    req.headers['Authorization'] = _authHeader;
    if (headers != null) req.headers.addAll(headers);
    if (body != null) req.bodyBytes = body;
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    return http.Response.fromStream(streamed);
  }

  String _httpHint(int code) => switch (code) {
    401 => '账号或应用密码不对（要用坚果云生成的第三方应用密码，不是登录密码）',
    403 => '被坚果云拒绝，可能是免费流量用完了或应用密码没开 WebDAV 权限',
    507 => '坚果云空间/流量不足',
    429 => '请求太频繁，稍后再同步',
    _ => '服务器返回 $code',
  };

  Future<void> _ensureDirs() async {
    for (final d in [syncRoot, '$syncRoot/records', '$syncRoot/photos']) {
      final r = await _dav('MKCOL', '$d/');
      if (r.statusCode != 201 && r.statusCode != 405 && r.statusCode != 301) {
        throw _httpHint(r.statusCode);
      }
    }
  }

  /// PROPFIND 列目录，返回 文件名 -> etag
  Future<Map<String, String>> _listRemote(String dir) async {
    final body = utf8.encode(
      '<?xml version="1.0"?><propfind xmlns="DAV:"><prop><getetag/></prop></propfind>',
    );
    final r = await _dav(
      'PROPFIND',
      '$dir/',
      body: body,
      headers: {'Depth': '1', 'Content-Type': 'application/xml'},
    );
    if (r.statusCode == 404) return {};
    if (r.statusCode != 207) throw _httpHint(r.statusCode);
    final result = <String, String>{};
    final chunks = r.body.split(RegExp(r'<[^>]*response[ >]'));
    for (final chunk in chunks.skip(1)) {
      final href = RegExp(r'<[^>]*href>([^<]+)</[^>]*href>')
          .firstMatch(chunk)
          ?.group(1);
      if (href == null) continue;
      final name = Uri.decodeComponent(
        href.split('/').where((s) => s.isNotEmpty).last,
      );
      if (!name.endsWith('.enc')) continue;
      final etag =
          RegExp(r'<[^>]*getetag>([^<]*)</[^>]*getetag>')
              .firstMatch(chunk)
              ?.group(1) ??
          '';
      result[name] = etag;
    }
    return result;
  }

  Future<String?> testSyncConnection() async {
    if (!hasSyncCreds) return '先填坚果云账号、应用密码和同步密码';
    try {
      await _ensureDirs();
      await _listRemote('$syncRoot/records');
      return null;
    } catch (e) {
      return '连接失败：$e';
    }
  }

  Future<void> syncNow() async {
    if (syncing) return;
    if (!hasSyncCreds) {
      syncStatus = '未设置同步账号（设置页里开通坚果云同步）';
      notifyListeners();
      return;
    }
    syncing = true;
    syncStatus = '同步中…';
    notifyListeners();
    try {
      await _ensureDirs();
      final key = await _deriveKey();
      var pulled = 0, pushed = 0, newConflicts = 0;

      // ---- 拉取记录 ----
      final remoteRecords = await _listRemote('$syncRoot/records');
      for (final entry in remoteRecords.entries) {
        final id = entry.key.replaceAll('.enc', '');
        final state = Map<String, dynamic>.from(_syncState[id] as Map? ?? {});
        if (state['e'] == entry.value && entry.value.isNotEmpty) continue;
        final resp = await _dav('GET', '$syncRoot/records/${entry.key}');
        if (resp.statusCode != 200) throw _httpHint(resp.statusCode);
        final plain = await _decrypt(key, resp.bodyBytes);
        final remote = Rec.fromJson(
          Map<String, dynamic>.from(jsonDecode(utf8.decode(plain)) as Map),
        );
        final local = records[id];
        if (local == null) {
          records[id] = remote;
          pulled++;
        } else if (local.contentHash == remote.contentHash) {
          // 内容一致，只更新状态
        } else if (state['h'] == local.contentHash) {
          records[id] = remote; // 本地没改过，接受远端
          pulled++;
        } else if (state['h'] == remote.contentHash) {
          // 远端没变，本地改过，等下推送
          continue;
        } else {
          // 两边都改过：保留远端为冲突副本，本地照常推送
          final copy = remote.clone();
          copy.id = newId();
          copy.conflictOf = id;
          copy.note = '[冲突副本 ${fmtDateTime(DateTime.now())}] ${copy.note}';
          copy.updatedAt = DateTime.now().millisecondsSinceEpoch;
          records[copy.id] = copy;
          newConflicts++;
        }
        _syncState[id] = {'h': remote.contentHash, 'e': entry.value};
      }

      // ---- 推送记录（增量） ----
      for (final rec in records.values.toList()) {
        final state = Map<String, dynamic>.from(
          _syncState[rec.id] as Map? ?? {},
        );
        if (state['h'] == rec.contentHash) continue;
        final enc = await _encrypt(key, utf8.encode(jsonEncode(rec.toJson())));
        final resp = await _dav(
          'PUT',
          '$syncRoot/records/${rec.id}.enc',
          body: enc,
        );
        if (resp.statusCode != 200 &&
            resp.statusCode != 201 &&
            resp.statusCode != 204) {
          throw _httpHint(resp.statusCode);
        }
        _syncState[rec.id] = {
          'h': rec.contentHash,
          'e': resp.headers['etag'] ?? '',
        };
        pushed++;
      }

      // ---- 照片（按文件名增量） ----
      final remotePhotos = await _listRemote('$syncRoot/photos');
      final referenced = <String>{};
      for (final r in records.values) {
        if (r.deleted) continue;
        for (final p in r.photos) {
          referenced.add(p.name);
        }
      }
      for (final name in referenced) {
        final encName = '$name.enc';
        final localFile = photoFile(name);
        if (!remotePhotos.containsKey(encName) && await localFile.exists()) {
          var bytes = await localFile.readAsBytes();
          if (bytes.length > 700 * 1024) {
            bytes = await compute(_compressPhotoBytes, bytes);
          }
          final enc = await _encrypt(key, bytes);
          final resp = await _dav(
            'PUT',
            '$syncRoot/photos/$encName',
            body: enc,
          );
          if (resp.statusCode != 200 &&
              resp.statusCode != 201 &&
              resp.statusCode != 204) {
            throw _httpHint(resp.statusCode);
          }
          pushed++;
        } else if (remotePhotos.containsKey(encName) &&
            !await localFile.exists()) {
          final resp = await _dav('GET', '$syncRoot/photos/$encName');
          if (resp.statusCode != 200) throw _httpHint(resp.statusCode);
          await localFile.writeAsBytes(await _decrypt(key, resp.bodyBytes));
          pulled++;
        }
      }

      lastSyncAt = DateTime.now().millisecondsSinceEpoch;
      syncStatus =
          '上次同步 ${fmtDateTime(DateTime.fromMillisecondsSinceEpoch(lastSyncAt!))}'
          '（拉取 $pulled，推送 $pushed${newConflicts > 0 ? '，有 $newConflicts 条冲突待处理' : ''}）';
      await save(snapshot: false);
    } catch (e) {
      syncStatus = '同步失败：$e（本地数据没事，联网后点手动同步重试）';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// 冲突处理：useRemote=true 用冲突副本（远端版）覆盖原记录；false 保留本地版
  Future<void> resolveConflict(Rec copy, {required bool useRemote}) async {
    if (useRemote && copy.conflictOf != null) {
      final original = records[copy.conflictOf!];
      if (original != null) {
        final merged = copy.clone();
        merged.id = original.id;
        merged.conflictOf = null;
        merged.note = merged.note.replaceFirst(
          RegExp(r'^\[冲突副本[^\]]*\]\s*'),
          '',
        );
        records[original.id] = merged;
        await upsert(merged);
      }
    }
    copy.deleted = true;
    await upsert(copy);
  }
}
