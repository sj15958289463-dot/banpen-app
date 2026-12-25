// 修车管家双端版（iOS + 安卓一套代码）
// 零售维修单 + 外包钣喷商家账本 + 老板模式成本利润 + 坚果云加密自动同步
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:archive/archive.dart' as arc;
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as cg;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

part 'src/models.dart';
part 'src/data_catalog.dart';
part 'src/store.dart';
part 'src/ui_common.dart';
part 'src/screens_retail.dart';
part 'src/screens_merchant.dart';
part 'src/screens_boss_settings.dart';
part 'src/screens_tools.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 横版：锁定横屏（左右图标栏 + 中间大内容区），竖版太挤不好看
  SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const XiucheApp());
}

class XiucheApp extends StatefulWidget {
  const XiucheApp({super.key});
  @override
  State<XiucheApp> createState() => _XiucheAppState();
}

class _XiucheAppState extends State<XiucheApp> with WidgetsBindingObserver {
  final AppStore store = AppStore();
  String? _initError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.init().catchError((Object e) {
      if (mounted) setState(() => _initError = '$e');
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 退到后台立刻锁老板模式，客户拿手机也看不到成本
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      store.lockBoss();
    }
    if (state == AppLifecycleState.resumed && store.hasSyncCreds) {
      store.syncNow();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '修车管家',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kOrange,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7FA),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: kOrangeDark,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: kOrangeDark,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: kOrangeDark,
          foregroundColor: Colors.white,
        ),
        chipTheme: ChipThemeData(
          selectedColor: kOrange.withValues(alpha: 0.25),
          labelStyle: const TextStyle(fontSize: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      ),
      home: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (_initError != null) {
            return Scaffold(
              body: AppBackground(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      '启动失败：$_initError\n重启 App 再试，数据文件没有被动过。',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            );
          }
          if (!store.ready) {
            return const Scaffold(
              body: AppBackground(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.directions_car, size: 56, color: kOrangeDark),
                      SizedBox(height: 14),
                      Text(
                        '修车管家',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 14),
                      CircularProgressIndicator(color: kOrangeDark),
                    ],
                  ),
                ),
              ),
            );
          }
          return ShellPage(store: store);
        },
      ),
    );
  }
}

// ---------- 左右玻璃图标栏外壳 ----------

class ShellPage extends StatefulWidget {
  final AppStore store;
  const ShellPage({super.key, required this.store});
  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int _section = 0;

  AppStore get store => widget.store;

  Future<void> _toggleBoss() async {
    if (store.bossMode) {
      store.lockBoss();
      toast(context, '老板模式已上锁，成本利润已隐藏');
    } else {
      final ok = await store.unlockBoss();
      if (!mounted) return;
      toast(context, ok ? '老板模式已解锁，成本利润可见（5分钟自动锁）' : '没解锁成功，再试一次');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      RetailListPage(store: store),
      MerchantListPage(store: store),
      LedgerPage(store: store),
      ToolsPage(store: store),
      SettingsPage(store: store),
    ];
    // 左边导航竖排改到底部横排：商家、账本、维修单(车辆)、工具、设置，老板锁在最右
    Widget bottomItem(Widget item) => Expanded(child: Center(child: item));
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: IndexedStack(index: _section, children: pages),
                  ),
                ),
              ),
              Container(
                height: 84,
                margin: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        children: [
                          bottomItem(
                            _railItem(
                              Icons.storefront,
                              '商家',
                              _section == 1,
                              true,
                              () => setState(() => _section = 1),
                            ),
                          ),
                          bottomItem(
                            _railItem(
                              Icons.menu_book,
                              '账本',
                              _section == 2,
                              true,
                              () => setState(() => _section = 2),
                            ),
                          ),
                          bottomItem(
                            _railItem(
                              Icons.directions_car,
                              '维修单',
                              _section == 0,
                              true,
                              () => setState(() => _section = 0),
                            ),
                          ),
                          bottomItem(
                            _railItem(
                              Icons.build_circle_outlined,
                              '工具',
                              _section == 3,
                              true,
                              () => setState(() => _section = 3),
                            ),
                          ),
                          bottomItem(
                            _railItem(
                              Icons.settings_outlined,
                              '设置',
                              _section == 4,
                              true,
                              () => setState(() => _section = 4),
                            ),
                          ),
                          bottomItem(
                            ListenableBuilder(
                              listenable: store,
                              builder: (context, _) => _railItem(
                                store.bossMode ? Icons.lock_open : Icons.lock,
                                store.bossMode ? '老板开' : '老板锁',
                                store.bossMode,
                                true,
                                _toggleBoss,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _railItem(
    IconData icon,
    String label,
    bool selected,
    bool wide,
    VoidCallback onTap,
  ) {
    final color = selected ? Colors.white : const Color(0xFF455A64);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Tooltip(
        message: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            width: wide ? 76 : 46,
            padding: EdgeInsets.symmetric(vertical: wide ? 9 : 10),
            decoration: BoxDecoration(
              color: selected ? kOrangeDark : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: kOrange.withValues(alpha: 0.45),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: color, size: 25),
                if (wide) ...[
                  const SizedBox(height: 3),
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 右边工具竖排改成的横排工具条：放在首页搜索框底下
class QuickToolsBar extends StatelessWidget {
  final AppStore store;
  final VoidCallback onScanPlate;
  const QuickToolsBar({
    super.key,
    required this.store,
    required this.onScanPlate,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: const Color(0xFF455A64)),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF37474F),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip(Icons.warning_amber, '故障码', () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => FaultPage(store: store)),
          );
        }),
        chip(Icons.document_scanner, '扫车牌', onScanPlate),
        chip(Icons.qr_code_scanner, '扫车架号', () async {
          final vin = await Navigator.push<String>(
            context,
            MaterialPageRoute(builder: (_) => const VinScanPage()),
          );
          if (vin != null && context.mounted) {
            toast(context, '$vin\n${vinOfflineInfo(vin) ?? ''}');
          }
        }),
        chip(Icons.image_search, '配件图', () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PartsPage()),
          );
        }),
        chip(Icons.sync, '同步', () => store.syncNow()),
      ],
    );
  }
}
