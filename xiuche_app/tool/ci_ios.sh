#!/usr/bin/env bash
# 苹果打包（未签名 IPA）：CI 里由 .github/workflows/build-dual.yml 调用
# 改打包逻辑改这个文件就行（在 xiuche_app/ 下，我能直接推，不用再动 workflow）
set -euo pipefail

pip3 install --quiet --break-system-packages pillow || pip3 install --quiet pillow
flutter create --platforms=ios --org com.songbin --project-name banpen_memo build_ios

python3 xiuche_app/tool/prepare_project.py \
  --source xiuche_app --dest build_ios \
  --icon BanpenMemo/Assets.xcassets/AppIcon.appiconset/icon-1024.png

cd build_ios
flutter pub get
flutter build ios --release --no-codesign
mkdir -p Payload
cp -R build/ios/iphoneos/Runner.app Payload/
zip -qry "$GITHUB_WORKSPACE/修车管家-苹果未签名.ipa" Payload
ls -lh "$GITHUB_WORKSPACE/修车管家-苹果未签名.ipa"
