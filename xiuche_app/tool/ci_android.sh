#!/usr/bin/env bash
# 安卓打包：CI 里由 .github/workflows/build-dual.yml 调用
# 改打包逻辑改这个文件就行（在 xiuche_app/ 下，我能直接推，不用再动 workflow）
set -euo pipefail

# 失败时把关键错误行打成 GitHub annotation，方便无日志权限时也能定位
LOG_FILE="$(mktemp)"
exec > >(tee "$LOG_FILE") 2>&1
trap 'ec=$?; if [ $ec -ne 0 ]; then echo "::error::BUILD FAILED exit=$ec"; grep -iE "error|exception|failed|FAILURE|What went wrong|Caused by|\[!\]|could not|unable|specs satisfying|incompatible|requires a higher|deployment target" "$LOG_FILE" | tail -40 | while IFS= read -r l; do echo "::error::$l"; done; tail -60 "$LOG_FILE" | while IFS= read -r l; do echo "::error::TAIL $l"; done; fi' EXIT

pip install --quiet pillow
flutter create --platforms=android --org com.songbin --project-name banpen_memo build_android

if [ -n "${ANDROID_KEYSTORE_BASE64:-}" ]; then
  echo "$ANDROID_KEYSTORE_BASE64" | base64 -d > "$RUNNER_TEMP/release.keystore"
  export ANDROID_KEYSTORE_PATH="$RUNNER_TEMP/release.keystore"
fi

# 一个 App：商家+维修单+设置（账本在设置里）
OUT="$GITHUB_WORKSPACE"
rm -rf "$OUT/修车管家-安卓版.apk"

build_one() {
  local app_name="$1" bundle_id="$2" flavor="$3" outfile="$4"
  APP_NAME="$app_name" BUNDLE_ID="$bundle_id" python3 xiuche_app/tool/prepare_project.py \
    --source xiuche_app --dest build_android \
    --icon BanpenMemo/Assets.xcassets/AppIcon.appiconset/icon-1024.png
  (cd build_android && flutter pub get && \
    flutter build apk --release --dart-define=APP_FLAVOR="$flavor")
  cp build_android/build/app/outputs/flutter-apk/app-release.apk "$OUT/$outfile"
  ls -lh "$OUT/$outfile"
}

build_one "修车管家" "com.songbin.banpenmemo" "retail" "修车管家-安卓版.apk"
(cd build_android && flutter analyze --no-fatal-warnings --no-fatal-infos)
