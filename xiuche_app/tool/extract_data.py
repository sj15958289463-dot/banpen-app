#!/usr/bin/env python3
"""从第三版 Swift 源码提取预设项目 / 故障码 / 分类模板 / WMI 表，生成 Dart 数据文件。
用法: python3 extract_data.py [BanpenMemoApp.swift 路径] [输出 dart 路径]
默认读 ~/workspace/your_files/BanpenMemoApp.swift，写 ../lib/src/data_catalog.dart
"""
import json
import re
import sys
from pathlib import Path

src_path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.home() / "workspace/your_files/BanpenMemoApp.swift"
out_path = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parent.parent / "lib/src/data_catalog.dart"
text = src_path.read_text(encoding="utf-8")


def dart_str(s: str) -> str:
    return json.dumps(s, ensure_ascii=False).replace("$", "\\$")


# ---- 预设项目: .init("分类", "部位", "名称", 价格, "关键词") ----
presets = re.findall(
    r'\.init\("([^"]+)",\s*"([^"]+)",\s*"([^"]+)",\s*([0-9]+(?:\.[0-9]+)?),\s*"([^"]*)"\)',
    text,
)
# ---- 故障码: .init("P0010", "标题", "分类") ----
faults = re.findall(r'\.init\("([PBCU][0-9A-F]{4})",\s*"([^"]+)",\s*"([^"]+)"\)', text)

# ---- 分类模板: "分类": ("原因", "检查", "部件"), ----
tpl_block = text.split("static let templates", 1)[1].split("static func lookup", 1)[0]
templates = re.findall(
    r'"([^"]+)":\s*\(\s*"((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"\s*\)',
    tpl_block,
    re.S,
)

# ---- WMI 表 ----
wmi_block = text.split("static let wmiTable", 1)[1].split("static func maker", 1)[0]
wmi = re.findall(r'"([A-Z0-9]{3})":\s*"([^"]+)"', wmi_block)

print(f"预设 {len(presets)} 项，故障码 {len(faults)} 条，模板 {len(templates)} 类，WMI {len(wmi)} 条")
assert len(presets) >= 90, "预设提取数量异常"
assert len(faults) >= 390, "故障码提取数量异常"
assert len(templates) >= 20, "模板提取数量异常"
assert len(wmi) >= 50, "WMI 提取数量异常"

lines = []
lines.append("// 由 tool/extract_data.py 从第三版 Swift 源码自动提取生成，请勿手改。")
lines.append("// 重新生成: python3 tool/extract_data.py")
lines.append("part of '../main.dart';")
lines.append("")
lines.append("const List<Preset> kPresets = [")
for cat, part, name, price, kw in presets:
    p = float(price)
    p = str(int(p)) if p == int(p) else str(p)
    lines.append(
        f"  Preset({dart_str(cat)}, {dart_str(part)}, {dart_str(name)}, {p}, {dart_str(kw)}),"
    )
lines.append("];")
lines.append("")
lines.append("const List<FaultInfo> kFaults = [")
for code, title, cat in faults:
    lines.append(f"  FaultInfo({dart_str(code)}, {dart_str(title)}, {dart_str(cat)}),")
lines.append("];")
lines.append("")
lines.append("const Map<String, List<String>> kFaultTemplates = {")
for cat, causes, checks, parts in templates:
    lines.append(
        f"  {dart_str(cat)}: [{dart_str(causes)}, {dart_str(checks)}, {dart_str(parts)}],"
    )
lines.append("};")
lines.append("")
lines.append("const Map<String, String> kWmiTable = {")
for code, maker in wmi:
    lines.append(f"  {dart_str(code)}: {dart_str(maker)},")
lines.append("};")
lines.append("")

out_path.parent.mkdir(parents=True, exist_ok=True)
out_path.write_text("\n".join(lines), encoding="utf-8")
print(f"已写入 {out_path}（{out_path.stat().st_size} 字节）")
