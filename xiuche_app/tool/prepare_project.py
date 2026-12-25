#!/usr/bin/env python3
"""CI 里 flutter create 生成 android/ios 工程后运行本脚本：
把 xiuche_app 的源码拷进去，并打补丁（应用名/包名/权限中文说明/minSdk/
iOS 部署版本/面容解锁需要的 FragmentActivity/图标生成）。

用法:
  flutter create --platforms=android,ios --org com.songbin --project-name banpen_memo build_app
  python3 xiuche_app/tool/prepare_project.py --source xiuche_app --dest build_app \
      --icon BanpenMemo/Assets.xcassets/AppIcon.appiconset/icon-1024.png
"""
import argparse
import json
import os
import plistlib
import re
import shutil
import sys
from pathlib import Path

APP_NAME = os.environ.get("APP_NAME", "修车管家")
BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.songbin.banpenmemo")
MIN_SDK = "24"
IOS_TARGET = "15.5"


def log(msg):
    print(f"[prepare] {msg}")


def patch_text(path: Path, fn, required=True):
    if not path.exists():
        if required:
            log(f"警告: 找不到 {path}，跳过")
        return
    text = path.read_text(encoding="utf-8")
    new = fn(text)
    if new != text:
        path.write_text(new, encoding="utf-8")
        log(f"已补丁 {path}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", required=True)
    ap.add_argument("--dest", required=True)
    ap.add_argument("--icon", default="")
    args = ap.parse_args()
    src = Path(args.source)
    dest = Path(args.dest)
    if not (src / "lib" / "main.dart").exists():
        sys.exit(f"源码目录不对: {src}/lib/main.dart 不存在")
    if not (dest / "pubspec.yaml").exists():
        sys.exit(f"目标不是 flutter 工程: {dest}")

    # 1) 拷源码（覆盖 flutter create 的示例）
    if (dest / "lib").exists():
        shutil.rmtree(dest / "lib")
    shutil.copytree(src / "lib", dest / "lib")
    shutil.copy2(src / "pubspec.yaml", dest / "pubspec.yaml")
    if (src / "pubspec.lock").exists():
        shutil.copy2(src / "pubspec.lock", dest / "pubspec.lock")
    # 示例 test 引用 MyApp 会让 analyze 报错，删掉；analysis_options 引用了我们没装的 lint 包
    if (dest / "test").exists():
        shutil.rmtree(dest / "test")
    (dest / "analysis_options.yaml").write_text(
        "analyzer:\n  errors:\n    unused_import: warning\n", encoding="utf-8"
    )
    log("源码已拷入")

    # 2) Android
    manifest = dest / "android/app/src/main/AndroidManifest.xml"

    def patch_manifest(t):
        t = re.sub(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', t, count=1)
        perms = (
            '    <uses-permission android:name="android.permission.INTERNET"/>\n'
            '    <uses-permission android:name="android.permission.CAMERA"/>\n'
            '    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n'
            '    <uses-feature android:name="android.hardware.camera" android:required="false"/>\n'
        )
        if "android.permission.INTERNET" not in t:
            t = t.replace("<application", perms + "    <application", 1)
        if "<queries>" not in t:
            queries = (
                "    <queries>\n"
                '        <intent><action android:name="android.intent.action.VIEW"/>'
                '<data android:scheme="https"/></intent>\n'
                '        <intent><action android:name="android.intent.action.DIAL"/>'
                '<data android:scheme="tel"/></intent>\n'
                "    </queries>\n"
            )
            t = t.replace("</manifest>", queries + "</manifest>", 1)
        return t

    patch_text(manifest, patch_manifest)

    # local_auth 需要 FlutterFragmentActivity
    for kt in (dest / "android/app/src/main/kotlin").rglob("MainActivity.kt"):
        def patch_kt(t):
            t = t.replace(
                "import io.flutter.embedding.android.FlutterActivity",
                "import io.flutter.embedding.android.FlutterFragmentActivity",
            )
            t = t.replace(": FlutterActivity()", ": FlutterFragmentActivity()")
            t = t.replace(": FlutterActivity ", ": FlutterFragmentActivity ")
            return t

        patch_text(kt, patch_kt)

    # build.gradle / build.gradle.kts: 包名 + minSdk + 可选正式签名
    for gradle in [dest / "android/app/build.gradle.kts", dest / "android/app/build.gradle"]:
        if not gradle.exists():
            continue
        is_kts = gradle.suffix == ".kts"

        def patch_gradle(t, is_kts=is_kts):
            t = re.sub(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{BUNDLE_ID}"', t)
            t = re.sub(r'applicationId\s+"[^"]*"', f'applicationId "{BUNDLE_ID}"', t)
            t = t.replace("flutter.minSdkVersion", MIN_SDK)
            # 可选：CI 注入正式 keystore 时用正式签名（否则用 debug 签名，每次构建签名不同）
            if os.environ.get("ANDROID_KEYSTORE_PATH"):
                if is_kts and 'create("release")' not in t:
                    signing = (
                        "    signingConfigs {\n"
                        '        create("release") {\n'
                        '            storeFile = file(System.getenv("ANDROID_KEYSTORE_PATH"))\n'
                        '            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")\n'
                        '            keyAlias = System.getenv("ANDROID_KEY_ALIAS")\n'
                        '            keyPassword = System.getenv("ANDROID_KEY_PASSWORD")\n'
                        "        }\n"
                        "    }\n"
                    )
                    t = t.replace("    buildTypes {", signing + "    buildTypes {", 1)
                    t = t.replace(
                        'signingConfig = signingConfigs.getByName("debug")',
                        'signingConfig = signingConfigs.getByName("release")',
                    )
                elif not is_kts and "signingConfigs" not in t:
                    signing = (
                        "    signingConfigs {\n"
                        "        release {\n"
                        "            storeFile file(System.getenv('ANDROID_KEYSTORE_PATH'))\n"
                        "            storePassword System.getenv('ANDROID_KEYSTORE_PASSWORD')\n"
                        "            keyAlias System.getenv('ANDROID_KEY_ALIAS')\n"
                        "            keyPassword System.getenv('ANDROID_KEY_PASSWORD')\n"
                        "        }\n"
                        "    }\n"
                    )
                    t = t.replace("    buildTypes {", signing + "    buildTypes {", 1)
                    t = t.replace("signingConfig signingConfigs.debug",
                                  "signingConfig signingConfigs.release")
            return t

        patch_text(gradle, patch_gradle)

    # ML Kit 中文 OCR：插件只带拉丁模型，中文识别库要自己加；
    # 日/韩/天城文没加，R8 会报 missing class，用 dontwarn 放行
    app_gradle_kts = dest / "android/app/build.gradle.kts"
    if app_gradle_kts.exists():
        def patch_mlkit(t):
            if "text-recognition-chinese" not in t:
                t += (
                    '\ndependencies {\n'
                    '    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")\n'
                    '}\n'
                )
            if "proguard-rules.pro" not in t:
                t = t.replace(
                    'signingConfig = signingConfigs.getByName("debug")',
                    'signingConfig = signingConfigs.getByName("debug")\n'
                    '            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                    1,
                )
                t = t.replace(
                    'signingConfig = signingConfigs.getByName("release")',
                    'signingConfig = signingConfigs.getByName("release")\n'
                    '            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                    1,
                )
            # 老插件的 lint 与新 AGP 不兼容会误杀 release 构建，自用 App 关掉 release lint
            if "checkReleaseBuilds" not in t:
                t = t.replace(
                    "    buildTypes {",
                    "    lint {\n"
                    "        checkReleaseBuilds = false\n"
                    "        abortOnError = false\n"
                    "    }\n"
                    "    buildTypes {",
                    1,
                )
            return t

        patch_text(app_gradle_kts, patch_mlkit)
        (dest / "android/app/proguard-rules.pro").write_text(
            "-dontwarn com.google.mlkit.vision.text.japanese.**\n"
            "-dontwarn com.google.mlkit.vision.text.korean.**\n"
            "-dontwarn com.google.mlkit.vision.text.devanagari.**\n"
            "-keep class com.google.mlkit.vision.text.chinese.** { *; }\n",
            encoding="utf-8",
        )
        log("已加 ML Kit 中文 OCR 依赖 + proguard 规则")

    # 插件模块的 lintVital 与新 AGP 不兼容会误杀构建，全部关掉（自用 App 不靠 lint 把关）
    root_gradle = dest / "android/build.gradle.kts"
    if root_gradle.exists():
        def patch_root_gradle(t):
            if "lintVital" not in t:
                t += (
                    '\nsubprojects {\n'
                    '    tasks.matching { it.name.startsWith("lintVital") }\n'
                    '        .configureEach { enabled = false }\n'
                    '}\n'
                )
            return t

        patch_text(root_gradle, patch_root_gradle)

    # 3) iOS
    plist_path = dest / "ios/Runner/Info.plist"
    if plist_path.exists():
        with plist_path.open("rb") as f:
            plist = plistlib.load(f)
        plist["CFBundleDisplayName"] = APP_NAME
        plist["NSCameraUsageDescription"] = "拍摄车辆照片、扫车牌和车架号、拍诊断报告识别故障码"
        plist["NSPhotoLibraryUsageDescription"] = "从相册选择车辆照片，存到维修单里"
        plist["NSPhotoLibraryAddUsageDescription"] = "把结账图保存到相册，方便发微信结账"
        plist["NSFaceIDUsageDescription"] = "面容解锁老板模式，查看成本和利润"
        with plist_path.open("wb") as f:
            plistlib.dump(plist, f)
        log("已补丁 Info.plist")

    podfile = dest / "ios/Podfile"
    if not podfile.exists() and (dest / "ios").exists():
        # Flutter 3.50 默认 SwiftPM 不生成 Podfile，但 ML Kit 只走 CocoaPods；
        # 自己写一份标准 Podfile：platform 15.5 + 中文 OCR pod（版本不锁，跟插件的 Common 对齐）
        podfile.write_text(
            f"platform :ios, '{IOS_TARGET}'\n"
            "ENV['COCOAPODS_DISABLE_STATS'] = 'true'\n"
            "project 'Runner', {\n"
            "  'Debug' => :debug,\n"
            "  'Profile' => :release,\n"
            "  'Release' => :release,\n"
            "}\n"
            "def flutter_root\n"
            "  generated_xcode_build_settings_path = File.expand_path(File.join('..', 'Flutter', 'Generated.xcconfig'), __FILE__)\n"
            "  unless File.exist?(generated_xcode_build_settings_path)\n"
            "    raise \"#{generated_xcode_build_settings_path} must exist. If you're running pod install manually, make sure flutter pub get is executed first\"\n"
            "  end\n"
            "  File.foreach(generated_xcode_build_settings_path) do |line|\n"
            "    matches = line.match(/FLUTTER_ROOT\\=(.*)/)\n"
            "    return matches[1].strip if matches\n"
            "  end\n"
            "  raise 'FLUTTER_ROOT not found in Generated.xcconfig'\n"
            "end\n"
            "require File.expand_path(File.join('packages', 'flutter_tools', 'bin', 'podhelper'), flutter_root)\n"
            "flutter_ios_podfile_setup\n"
            "target 'Runner' do\n"
            "  use_frameworks!\n"
            "  use_modular_headers!\n"
            "  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))\n"
            "  pod 'GoogleMLKit/TextRecognitionChinese', '~> 6.0.0'\n"
            "  target 'RunnerTests' do\n"
            "    inherit! :search_paths\n"
            "  end\n"
            "end\n"
            "post_install do |installer|\n"
            "  installer.pods_project.targets.each do |target|\n"
            "    flutter_additional_ios_build_settings(target)\n"
            "    target.build_configurations.each do |config|\n"
            f"      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '{IOS_TARGET}'\n"
            "    end\n"
            "  end\n"
            "end\n",
            encoding="utf-8",
        )
        log("已生成 ios/Podfile（15.5 + 中文 OCR pod）")
    if podfile.exists():
        def patch_podfile(t):
            if re.search(r"^\s*#?\s*platform :ios", t, re.M):
                t = re.sub(r"^\s*#?\s*platform :ios.*$",
                           f"platform :ios, '{IOS_TARGET}'", t, count=1, flags=re.M)
            else:
                t = f"platform :ios, '{IOS_TARGET}'\n" + t
            if "TextRecognitionChinese" not in t:
                t = t.replace(
                    "flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))",
                    "flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))\n"
                    "  pod 'GoogleMLKit/TextRecognitionChinese', '~> 6.0.0'",
                    1,
                )
            return t

        patch_text(podfile, patch_podfile)

    pbxproj = dest / "ios/Runner.xcodeproj/project.pbxproj"

    def patch_pbx(t):
        t = re.sub(
            r"PRODUCT_BUNDLE_IDENTIFIER = com\.songbin\.banpenMemo(\.RunnerTests)?;",
            rf"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}\1;",
            t,
        )
        t = re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;",
                   f"IPHONEOS_DEPLOYMENT_TARGET = {IOS_TARGET};", t)
        return t

    patch_text(pbxproj, patch_pbx, required=False)


    # iOS 原生 Vision OCR 通道（扫车牌/VIN）：ML Kit 中文模型在真机认不出，
    # 改用苹果自带 VNRecognizeTextRequest，Dart 侧 MethodChannel 调用、失败回退 ML Kit
    app_delegate = dest / "ios/Runner/AppDelegate.swift"
    if app_delegate.exists():
        swift_helpers = """
  private var visionOcrChannel: FlutterMethodChannel?
  private var liveScanResult: FlutterResult?
  private var liveScanMode = "plate"
  private var liveScanContainer: UIViewController?
  private var liveScanner: AnyObject?
  private var liveScanFinished = false

  private func registerVisionOcr(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "xiuche/vision_ocr", binaryMessenger: messenger)
    visionOcrChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      let args = call.arguments as? [String: Any]
      if call.method == "recognizeText", let path = args?["path"] as? String {
        self?.recognizeText(path: path, result: result)
      } else if call.method == "scanLive" {
        self?.startLiveScan(
          mode: (args?["mode"] as? String) ?? "plate", result: result)
      } else if call.method == "saveImageToAlbum",
        let data = args?["bytes"] as? FlutterStandardTypedData
      {
        self?.saveImageToAlbum(data: data.data, result: result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }


  // 结账图保存到相册（需 Info.plist 的 NSPhotoLibraryAddUsageDescription）
  private func saveImageToAlbum(data: Data, result: @escaping FlutterResult) {
    guard let image = UIImage(data: data) else {
      result(
        FlutterError(code: "bad_image", message: "图片数据不对", details: nil))
      return
    }
    PHPhotoLibrary.shared().performChanges(
      {
        PHAssetChangeRequest.creationRequestForAsset(from: image)
      },
      completionHandler: { success, error in
        DispatchQueue.main.async {
          if success {
            result(true)
          } else {
            result(
              FlutterError(
                code: "save_failed",
                message: error?.localizedDescription ?? "保存到相册失败",
                details: nil))
          }
        }
      })
  }

  private func cgOrientation(
    _ orientation: UIImage.Orientation
  ) -> CGImagePropertyOrientation {
    switch orientation {
    case .up: return .up
    case .down: return .down
    case .left: return .left
    case .right: return .right
    case .upMirrored: return .upMirrored
    case .downMirrored: return .downMirrored
    case .leftMirrored: return .leftMirrored
    case .rightMirrored: return .rightMirrored
    @unknown default: return .up
    }
  }

  // 苹果原生 Vision 文字识别：车牌（含省份汉字）+ VIN 字母数字
  private func recognizeText(path: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      guard let self = self,
        let image = UIImage(contentsOfFile: path),
        let cgImage = image.cgImage
      else {
        DispatchQueue.main.async {
          result(
            FlutterError(code: "no_image", message: "读不到图片", details: nil))
        }
        return
      }
      let request = VNRecognizeTextRequest { request, error in
        if let error = error {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "vision_error",
                message: error.localizedDescription,
                details: nil))
          }
          return
        }
        let observations =
          (request.results as? [VNRecognizedTextObservation]) ?? []
        let lines = observations.compactMap {
          $0.topCandidates(1).first?.string
        }
        DispatchQueue.main.async {
          result(lines.joined(separator: "\\n"))
        }
      }
      request.recognitionLevel = .accurate
      request.recognitionLanguages = ["zh-Hans", "en-US"]
      request.usesLanguageCorrection = false
      request.minimumTextHeight = 0.01
      request.customWords = [
        "京", "津", "沪", "渝", "冀", "豫", "云", "辽", "黑", "湘", "皖", "鲁",
        "新", "苏", "浙", "赣", "鄂", "桂", "甘", "晋", "蒙", "陕", "吉", "闽",
        "贵", "粤", "青", "藏", "川", "宁", "琼", "警", "学", "挂", "领", "使",
        "港", "澳",
      ]
      let handler = VNImageRequestHandler(
        cgImage: cgImage,
        orientation: self.cgOrientation(image.imageOrientation),
        options: [:])
      do {
        try handler.perform([request])
      } catch {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "vision_error",
              message: error.localizedDescription,
              details: nil))
        }
      }
    }
  }

  // MARK: - 实时扫描（VisionKit DataScanner，恢复旧原生版自动扫车牌/VIN）

  private func startLiveScan(mode: String, result: @escaping FlutterResult) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else {
        result(
          FlutterError(code: "unavailable", message: "实时扫描不可用", details: nil))
        return
      }
      guard #available(iOS 16.0, *) else {
        result(
          FlutterError(
            code: "unavailable",
            message: "这台手机系统不支持实时扫描，用拍照识别", details: nil))
        return
      }
      guard DataScannerViewController.isSupported else {
        result(
          FlutterError(
            code: "unavailable",
            message: "这台手机不支持实时扫描，用拍照识别", details: nil))
        return
      }
      let status = AVCaptureDevice.authorizationStatus(for: .video)
      if status == .denied || status == .restricted {
        result(
          FlutterError(
            code: "camera_denied",
            message: "没给相机权限，去设置里打开，或用拍照识别", details: nil))
        return
      }
      if status == .notDetermined {
        AVCaptureDevice.requestAccess(for: .video) { granted in
          DispatchQueue.main.async {
            if granted {
              self.presentLiveScanner(mode: mode, result: result)
            } else {
              result(
                FlutterError(
                  code: "camera_denied",
                  message: "没给相机权限，去设置里打开，或用拍照识别", details: nil))
            }
          }
        }
        return
      }
      self.presentLiveScanner(mode: mode, result: result)
    }
  }

  @available(iOS 16.0, *)
  private func presentLiveScanner(
    mode: String, result: @escaping FlutterResult
  ) {
    guard liveScanResult == nil else {
      result(
        FlutterError(code: "busy", message: "正在扫描中", details: nil))
      return
    }
    guard DataScannerViewController.isAvailable else {
      result(
        FlutterError(
          code: "unavailable",
          message: "实时扫描暂时不可用（相机权限或设备限制），用拍照识别",
          details: nil))
      return
    }
    guard let presenter = Self.topViewController() else {
      result(
        FlutterError(
          code: "unavailable", message: "打不开相机页面，用拍照识别",
          details: nil))
      return
    }
    liveScanResult = result
    liveScanMode = mode
    liveScanFinished = false
    let types: Set<DataScannerViewController.RecognizedDataType> =
      mode == "vin"
      ? [
        .text(),
        .barcode(
          symbologies: [.code39, .code93, .code128, .dataMatrix, .pdf417, .qr]),
      ]
      : [.text()]
    let scanner = DataScannerViewController(
      recognizedDataTypes: types,
      qualityLevel: .balanced,
      recognizesMultipleItems: true,
      isHighFrameRateTrackingEnabled: false,
      isHighlightingEnabled: true)
    scanner.delegate = self
    let container = UIViewController()
    container.view.backgroundColor = .black
    container.addChild(scanner)
    container.view.addSubview(scanner.view)
    scanner.view.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      scanner.view.topAnchor.constraint(equalTo: container.view.topAnchor),
      scanner.view.bottomAnchor.constraint(
        equalTo: container.view.bottomAnchor),
      scanner.view.leadingAnchor.constraint(
        equalTo: container.view.leadingAnchor),
      scanner.view.trailingAnchor.constraint(
        equalTo: container.view.trailingAnchor),
    ])
    scanner.didMove(toParent: container)
    let bar = UIView()
    bar.backgroundColor = UIColor.black.withAlphaComponent(0.55)
    bar.translatesAutoresizingMaskIntoConstraints = false
    container.view.addSubview(bar)
    let cancel = UIButton(type: .system)
    cancel.setTitle("取消", for: .normal)
    cancel.setTitleColor(.white, for: .normal)
    cancel.titleLabel?.font = .boldSystemFont(ofSize: 17)
    cancel.translatesAutoresizingMaskIntoConstraints = false
    cancel.addTarget(
      self, action: #selector(cancelLiveScan), for: .touchUpInside)
    bar.addSubview(cancel)
    let title = UILabel()
    title.text =
      mode == "vin"
      ? "把车架号对准框内，识别到自动填入" : "把车牌对准框内，识别到自动填入"
    title.textColor = .white
    title.font = .boldSystemFont(ofSize: 17)
    title.textAlignment = .center
    title.numberOfLines = 2
    title.translatesAutoresizingMaskIntoConstraints = false
    bar.addSubview(title)
    NSLayoutConstraint.activate([
      bar.topAnchor.constraint(
        equalTo: container.view.safeAreaLayoutGuide.topAnchor),
      bar.leadingAnchor.constraint(equalTo: container.view.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: container.view.trailingAnchor),
      bar.heightAnchor.constraint(equalToConstant: 64),
      cancel.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 16),
      cancel.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
      title.leadingAnchor.constraint(
        equalTo: cancel.trailingAnchor, constant: 8),
      title.trailingAnchor.constraint(
        equalTo: bar.trailingAnchor, constant: -16),
      title.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
    ])
    liveScanner = scanner
    liveScanContainer = container
    container.modalPresentationStyle = .fullScreen
    presenter.present(container, animated: true) { [weak self] in
      do {
        try scanner.startScanning()
      } catch {
        self?.finishLiveScan(
          error: FlutterError(
            code: "scan_failed", message: "相机启动失败，用拍照识别",
            details: error.localizedDescription))
      }
    }
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap {
      $0 as? UIWindowScene
    }
    let windows = scenes.flatMap { $0.windows }
    let window = windows.first { $0.isKeyWindow } ?? windows.first
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  private func finishLiveScan(
    value: String? = nil, corrected: Bool = false, error: FlutterError? = nil
  ) {
    guard !liveScanFinished else { return }
    liveScanFinished = true
    if #available(iOS 16.0, *),
      let scanner = liveScanner as? DataScannerViewController
    {
      scanner.stopScanning()
    }
    let result = liveScanResult
    let container = liveScanContainer
    liveScanResult = nil
    liveScanContainer = nil
    liveScanner = nil
    let complete: () -> Void = {
      guard let result = result else { return }
      if let error = error {
        result(error)
      } else if let value = value {
        result(["value": value, "corrected": corrected])
      } else {
        result(nil)
      }
    }
    if let container = container,
      container.presentingViewController != nil
    {
      container.dismiss(animated: true, completion: complete)
    } else {
      complete()
    }
  }

  @objc private func cancelLiveScan() {
    finishLiveScan()
  }

  // 提取规则与旧原生版 PlateExtractor / VinDecoder 一致
  private func extractPlateLive(_ text: String) -> String? {
    let t = text.uppercased().filter {
      !$0.isWhitespace && $0 != "·" && $0 != "." && $0 != "-" && $0 != "•"
    }
    let pattern =
      "[京津沪渝冀豫云辽黑湘皖鲁新苏浙赣鄂桂甘晋蒙陕吉闽贵粤青藏川宁琼][A-Z][A-Z0-9]{4}[A-Z0-9警学挂领使港澳][A-Z0-9]?"
    guard let regex = try? NSRegularExpression(pattern: pattern) else {
      return nil
    }
    let ns = t as NSString
    let candidates = regex.matches(
      in: t, range: NSRange(location: 0, length: ns.length)
    ).map { ns.substring(with: $0.range) }
    return candidates.first { $0.count == 8 } ?? candidates.first
  }

  private func extractVinLive(_ text: String) -> (String, Bool)? {
    let scalars = text.uppercased().unicodeScalars.filter {
      let v = Int($0.value)
      return (v >= 65 && v <= 90) || (v >= 48 && v <= 57)
    }
    let t = String(String.UnicodeScalarView(scalars))
    guard t.count >= 17 else { return nil }
    let chars = Array(t)
    func valid(_ v: String) -> Bool {
      v.count == 17 && !v.contains("I") && !v.contains("O")
        && !v.contains("Q")
    }
    for start in 0...(chars.count - 17) {
      let window = String(chars[start..<(start + 17)])
      if valid(window) { return (window, false) }
    }
    for start in 0...(chars.count - 17) {
      let window = String(chars[start..<(start + 17)])
      let fixed =
        window
        .replacingOccurrences(of: "O", with: "0")
        .replacingOccurrences(of: "I", with: "1")
        .replacingOccurrences(of: "Q", with: "0")
      if fixed != window && valid(fixed) { return (fixed, true) }
    }
    return nil
  }

  func handleLiveTexts(_ texts: [String]) {
    guard !liveScanFinished else { return }
    var all = texts
    if texts.count > 1 {
      all.append(texts.joined())
      all.append(texts.joined(separator: " "))
    }
    for text in all {
      if liveScanMode == "vin" {
        if let hit = extractVinLive(text) {
          finishLiveScan(value: hit.0, corrected: hit.1)
          return
        }
      } else if let plate = extractPlateLive(text) {
        finishLiveScan(value: plate)
        return
      }
    }
  }
"""

        swift_extension = """
@available(iOS 16.0, *)
extension AppDelegate: DataScannerViewControllerDelegate {
  func dataScanner(
    _ dataScanner: DataScannerViewController,
    didAdd addedItems: [RecognizedItem],
    allItems: [RecognizedItem]
  ) {
    emitLiveItems(allItems)
  }

  func dataScanner(
    _ dataScanner: DataScannerViewController,
    didUpdate updatedItems: [RecognizedItem],
    allItems: [RecognizedItem]
  ) {
    emitLiveItems(allItems)
  }

  private func emitLiveItems(_ items: [RecognizedItem]) {
    let texts = items.compactMap { item -> String? in
      switch item {
      case .text(let text):
        return text.transcript
      case .barcode(let barcode):
        return barcode.payloadStringValue
      @unknown default:
        return nil
      }
    }
    if !texts.isEmpty {
      DispatchQueue.main.async { [weak self] in
        self?.handleLiveTexts(texts)
      }
    }
  }
}
"""

        def patch_app_delegate(t):
            if "scanLive" in t:
                return t
            if "vision_ocr" in t:
                raise RuntimeError(
                    "AppDelegate 已有旧 Vision 通道但缺 scanLive，"
                    "请用全新 flutter create 工程重跑 prepare")
            if "import Vision" not in t:
                t = t.replace(
                    "import UIKit",
                    "import UIKit\nimport Vision\nimport VisionKit\n"
                    "import AVFoundation\nimport Photos",
                    1,
                )
            if "import VisionKit" not in t:
                raise RuntimeError("AppDelegate 找不到 import UIKit 锚点，无法加 VisionKit")
            # 新模板：隐式引擎初始化时注册插件，在其后挂 OCR 通道
            anchor = "GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)"
            if anchor in t:
                t = t.replace(
                    anchor,
                    anchor
                    + "\n    if let registrar = engineBridge.pluginRegistry"
                    + '.registrar(forPlugin: "VisionOcr") {'
                    + "\n      registerVisionOcr(messenger: registrar.messenger())"
                    + "\n    }",
                    1,
                )
            elif "GeneratedPluginRegistrant.register(with: self)" in t:
                # 老模板兜底：AppDelegate 自己就是 plugin registry
                t = t.replace(
                    "GeneratedPluginRegistrant.register(with: self)",
                    "GeneratedPluginRegistrant.register(with: self)\n"
                    + '    if let registrar = self.registrar(forPlugin: "VisionOcr") {\n'
                    + "      registerVisionOcr(messenger: registrar.messenger())\n"
                    + "    }",
                    1,
                )
            else:
                raise RuntimeError(
                    "AppDelegate 找不到插件注册锚点，Vision 通道未挂上，"
                    "打包中止以免扫车牌静默失效")
            # 辅助方法插进 AppDelegate 类内（最后一个右花括号之前）
            idx = t.rstrip().rfind("}")
            if idx <= 0:
                raise RuntimeError("AppDelegate 结构异常，找不到类结尾花括号")
            t = t[:idx] + swift_helpers + t[idx:]
            # DataScanner delegate 以 extension 形式追加到文件末尾
            t = t.rstrip() + "\n" + swift_extension
            return t

        patch_text(app_delegate, patch_app_delegate)
    else:
        log("警告: 找不到 ios/Runner/AppDelegate.swift，跳过 Vision OCR 补丁")

    # 4) 图标：从仓库现有 1024 图标生成双端尺寸
    icon_path = Path(args.icon) if args.icon else None
    if icon_path and icon_path.exists():
        try:
            from PIL import Image

            im = Image.open(icon_path).convert("RGB")
            side = min(im.size)
            left = (im.width - side) // 2
            top = (im.height - side) // 2
            im = im.crop((left, top, left + side, top + side))
            densities = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
            for name, px in densities.items():
                out = dest / f"android/app/src/main/res/mipmap-{name}/ic_launcher.png"
                out.parent.mkdir(parents=True, exist_ok=True)
                im.resize((px, px), Image.LANCZOS).save(out)
            iconset = dest / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
            contents = iconset / "Contents.json"
            if contents.exists():
                data = json.loads(contents.read_text(encoding="utf-8"))
                for entry in data.get("images", []):
                    filename = entry.get("filename")
                    size = entry.get("size", "")
                    scale = entry.get("scale", "1x")
                    if not filename or "x" not in size:
                        continue
                    base = float(size.split("x")[0])
                    factor = float(scale.replace("x", "") or 1)
                    px = int(round(base * factor))
                    im.resize((px, px), Image.LANCZOS).save(iconset / filename)
            log("双端图标已生成")
        except ImportError:
            log("警告: 没装 Pillow，跳过图标生成（用 flutter 默认图标）")
    else:
        log("警告: 没找到图标文件，跳过图标生成（用 flutter 默认图标）")

    log("完成")


if __name__ == "__main__":
    main()
