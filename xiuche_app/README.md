# 修车管家双端版（Flutter）

一套代码出苹果 + 安卓两个安装包。零售维修单、外包钣喷商家账本、
老板模式（成本/利润/每月毛利）、坚果云加密自动同步、故障码库、
扫车牌/扫车架号、客户扫码看进度、结账图导出。

## 仓库里放什么

只放源码文本，不放生成的 android/ios 工程：

- `lib/main.dart` + `lib/src/*.dart`：全部业务代码（part 文件组织）
- `lib/src/data_catalog.dart`：97 项预设、394 条故障码、33 类模板、65 条 WMI，
  由 `tool/extract_data.py` 从第三版 Swift 源码提取生成，不要手改
- `tool/prepare_project.py`：CI 里 `flutter create` 后把源码拷入并打补丁
  （应用名、包名 `com.songbin.banpenmemo`、权限中文说明、minSdk 24、
  iOS 15.5、面容解锁需要的 FragmentActivity、双端图标）
- `.github/workflows/build-dual.yml`：打包 workflow 的源文件，
  **推仓库时要放到仓库根目录 `.github/workflows/build-dual.yml`**

## 打包

推 `xiuche_app/**` 或手动触发 workflow：

- 安卓 job：`flutter analyze` + `flutter build apk --release`，产物 `修车管家-安卓版.apk`
- 苹果 job：`flutter build ios --release --no-codesign`，产物 `修车管家-苹果未签名.ipa`
  （免费 Apple ID 自签安装，约 7 天续签）

安卓签名：默认用 CI 临时 debug 签名，**每次构建签名不一样，覆盖安装会失败**，
要卸载重装（数据靠同步/备份恢复）。长期用请生成正式 keystore，
把 base64 和密码放进 GitHub Secrets：
`ANDROID_KEYSTORE_BASE64` / `ANDROID_KEYSTORE_PASSWORD` /
`ANDROID_KEY_ALIAS` / `ANDROID_KEY_PASSWORD`，workflow 会自动改用正式签名。
keystore 文件本身务必在仓库外备份，丢了就不能再覆盖升级。

## 同步（坚果云 WebDAV）

- 两台手机在「设置」里填同一个坚果云账号 + 第三方应用密码 + 自己定的同步密码
- 本地优先：无网照常记，保存后约 8 秒自动同步，也可手动同步
- 增量：只传改过的记录和新照片；删除留标记；两边同时改同一条会保留冲突副本让用户选
- 加密：同步密码经 PBKDF2 派生密钥，记录和照片 AES-GCM 加密后才上传，
  坚果云上只有密文（目录 `xiuche-sync/records/*.enc`、`photos/*.enc`）
- 同步密码忘了云端副本解不开（本地数据还在）；换同步密码等于换一套云端数据
- 免费版流量：每月上传 1GB / 下载 3GB，照片同步前压缩，长边 1600

## 数据与防丢

- 本地 `data.json` 原子写；每次保存留快照（滚动 30 份）
- 主文件损坏时保留损坏原件、从快照恢复，绝不静默变空覆盖
- 导出完整备份 zip（数据 + 照片）；导入支持新版 zip 和第三版备份 json
  （含 Swift Codable 日期格式与 base64 照片）
- 客户扫码 payload 只含店名/车牌/车型/状态/日期/项目名时间，
  不含价格、成本、客户电话、备注；与现有 `docs/view.html` 兼容
- 账号身份字段已预留（设置页「账号身份」），微信/手机号登录下一阶段接

## 本地开发

```bash
flutter create --platforms=android,ios --org com.songbin --project-name banpen_memo build_app
python3 xiuche_app/tool/prepare_project.py --source xiuche_app --dest build_app \
  --icon BanpenMemo/Assets.xcassets/AppIcon.appiconset/icon-1024.png
cd build_app && flutter pub get && flutter analyze && flutter run
```

双端打包 workflow 已启用（.github/workflows/build-dual.yml），推 xiuche_app/** 自动出安卓 APK 与苹果未签名 IPA。
