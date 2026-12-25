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

  private func registerVisionOcr(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "xiuche/vision_ocr", binaryMessenger: messenger)
    visionOcrChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      let args = call.arguments as? [String: Any]
      if call.method == "recognizeText", let path = args?["path"] as? String {
        self?.recognizeText(path: path, result: result)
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
"""

        def patch_app_delegate(t):
            if "vision_ocr" in t:
                return t
            if "import Vision" not in t:
                t = t.replace("import UIKit", "import UIKit\nimport Vision\nimport Photos", 1)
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
                log("警告: AppDelegate 找不到插件注册锚点，Vision OCR 通道未挂上")
                return t
            # 辅助方法插进 AppDelegate 类内（最后一个右花括号之前）
            idx = t.rstrip().rfind("}")
            if idx > 0:
                t = t[:idx] + swift_helpers + t[idx:]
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
