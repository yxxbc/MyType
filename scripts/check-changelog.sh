#!/usr/bin/env bash
# 发版说明白话文检查：App 更新弹窗和官网更新记录都直接展示这些文字，
# 出现内部函数名、结构体名、底层性能指标或开发术语就不许发版。
#
#   scripts/check-changelog.sh docs/releases/v0.8.0.md
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "用法：scripts/check-changelog.sh <发版说明.md> [...]" >&2
  exit 2
fi

python3 - "$@" <<'PY'
import re
import sys
from pathlib import Path

FORBIDDEN = [
    (r"\blibc\b", "libc"),
    (r"\bmmap\b", "mmap"),
    (r"\bRSS\b|\bPSS\b|phys_footprint", "内存指标"),
    (r"\bABI\b", "ABI"),
    (r"\barena\b|\bbucket\b", "内部数据结构"),
    (r"\bcrate\b", "crate"),
    (r"\bsafetensors\b", "模型文件格式"),
    (r"\bNNLM\b|\bLLM\b|\bAPI\b|\bJSON\b", "开发术语"),
    (r"\bP\d{1,3}\b", "分位数指标"),
    (r"\d+(?:\.\d+)?\s?ms\b", "毫秒指标"),
    (r"\b\d+(?:\.\d+)?\s?(?:MB|GB|TB)\b", "容量指标"),
    (r"毫秒|微秒|纳秒", "耗时指标"),
    (r"结构体|函数名|变量名|线程|句柄|堆内存|匿名内存", "代码术语"),
    (r"\bswap\b", "swap"),
    (r"序列化|反序列化|异步|同步原语", "开发术语"),
    (r"束搜索|beam search", "算法术语"),
]

bad = False
for name in sys.argv[1:]:
    path = Path(name)
    if not path.is_file():
        print(f"没有发版说明：{path}", file=sys.stderr)
        bad = True
        continue
    text = path.read_text(encoding="utf-8")
    bullets = [line.strip() for line in text.splitlines()
               if re.match(r"^[-*]\s+\S", line.strip())]
    if len(bullets) < 2:
        print(f"{path}: 至少写 2 条白话文更新（用 - 开头），现在只有 {len(bullets)} 条", file=sys.stderr)
        bad = True
    for line in text.splitlines():
        for pattern, label in FORBIDDEN:
            if re.search(pattern, line):
                print(f"{path}: 出现不该给用户看的{label}：{line.strip()}", file=sys.stderr)
                bad = True
    for line in bullets:
        clean = re.sub(r"^[-*]\s+", "", line)
        if len(clean) > 90:
            print(f"{path}: 这一条太长了（{len(clean)} 字），拆成短句：{clean}", file=sys.stderr)
            bad = True

if bad:
    print("发版说明没通过：请改成面向普通用户的白话文。", file=sys.stderr)
    raise SystemExit(1)
print("发版说明检查通过。")
PY
