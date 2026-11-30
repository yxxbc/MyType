#!/usr/bin/env python3
"""把一次 GitHub Release 同步到官网版本清单。

Release 工作流发布后运行：

    scripts/update-website-manifest.py \
        --version 0.8.0 --tag v0.8.0 --date 2026-02-01 \
        --sums /tmp/release/SHA256SUMS \
        --notes docs/releases/v0.8.0.md \
        --manifest website/public/releases/latest.json

只改清单，不部署；提交到 main 后由 website.yml 部署。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
from datetime import date
from pathlib import Path

SITE = "https://mytype.yxxbc.bid"

# 和 scripts/check-changelog.sh 保持一致：这些词不能出现在用户能看到的更新说明里。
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


def clean_inline(text: str) -> str:
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)  # markdown 链接只留文字
    text = text.replace("**", "").replace("__", "")
    text = text.replace("`", "")
    text = re.sub(r"\s+", " ", text)
    return text.strip(" \t-")


def changelog_from_notes(path: Path) -> list[str]:
    items: list[str] = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith(("从旧版升级后", "普通用户下载")):
            continue
        match = re.match(r"^[-*]\s+(.+)", line)
        if match:
            items.append(clean_inline(match.group(1)))
        elif not line.startswith("|") and not line.startswith(">"):
            # 没有用列表写的旧发版说明：把普通段落也收进来。
            items.append(clean_inline(line))
    items = [item for item in items if item]
    if not items:
        raise SystemExit(f"{path}: 没有读到任何更新说明")
    for item in items:
        for pattern, label in FORBIDDEN:
            if re.search(pattern, item):
                raise SystemExit(f"{path}: 出现不该给用户看的{label}：{item}")
        if len(item) > 90:
            raise SystemExit(f"{path}: 这一条太长了（{len(item)} 字）：{item}")
    return items


def package_sha256(sums_path: Path, package: str) -> str:
    for line in sums_path.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) < 2:
            continue
        digest, name = parts[0], parts[1].lstrip("*")
        if name == package:
            if not re.fullmatch(r"[0-9a-fA-F]{64}", digest):
                break
            return digest.lower()
    raise SystemExit(f"{sums_path}: 没有找到 {package} 的 SHA256")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--date", default=date.today().isoformat())
    parser.add_argument("--sums", required=True, type=Path)
    parser.add_argument("--notes", required=True, type=Path)
    parser.add_argument("--manifest", default=Path("website/public/releases/latest.json"), type=Path)
    args = parser.parse_args()

    if not re.fullmatch(r"[0-9][0-9A-Za-z._+~^-]*", args.version):
        raise SystemExit(f"版本号不合法：{args.version}")
    if args.tag != f"v{args.version}" and args.tag != args.version:
        raise SystemExit(f"tag 和版本号不一致：{args.tag} / {args.version}")

    package = f"MyType-{args.version}-macos.pkg"
    download_url = f"{SITE}/dl/{args.tag}/{package}"
    release = {
        "version": args.version,
        "tag": args.tag,
        "date": args.date,
        "package": package,
        "sha256": package_sha256(args.sums, package),
        "downloadUrl": download_url,
        "changelog": changelog_from_notes(args.notes),
    }

    manifest: dict = {}
    if args.manifest.is_file():
        manifest = json.loads(args.manifest.read_text(encoding="utf-8"))

    releases = [entry for entry in manifest.get("releases", [])
                if entry.get("version") != args.version]
    releases.insert(0, release)

    manifest.update(release)
    manifest["releases"] = releases
    args.manifest.parent.mkdir(parents=True, exist_ok=True)
    args.manifest.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
                             encoding="utf-8")
    print(f"已更新 {args.manifest}：{args.tag}，{len(release['changelog'])} 条更新说明")


if __name__ == "__main__":
    main()
