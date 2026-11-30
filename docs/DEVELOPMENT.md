# 开发与发布

面向改代码的人；普通安装看 [README](../README.md)。

## 构建

要 Rust 工具链（`cargo`）和 Xcode 命令行工具（`swiftc`）。

```sh
export PATH="$HOME/.cargo/bin:$PATH"

scripts/make-data.sh     # 雾凇词库 + english.txt + words.lm（联网下载，约一分钟）
scripts/make-wubi.sh     # 五笔 86 码表
macos/build.sh dist/data dist/macos
macos/install.sh dist/macos/MyType-0.8.0-macos.zip
```

产物在 `dist/macos/`：`MyType.app`、`MyType-0.8.0-macos.zip`、`MyType-0.8.0-macos.pkg`。

## 测试

```sh
cargo test -p mytype-core
macos/test.sh
macos/ShellTests/run.sh dist/data   # 有词库数据时
```

## 发布

打 tag 会触发 `.github/workflows/release.yml`：核对 tag 和 `core/Cargo.toml` 的版本、检查
`docs/releases/<tag>.md` 是白话文、生成词库/码表、跑测试、打 pkg/zip、写 `SHA256SUMS`，
然后发 GitHub Release。

Release 发布后，`.github/workflows/sync-website-release.yml` 会下载 `SHA256SUMS`，用
`scripts/update-website-manifest.py` 把版本、校验和、更新内容写进 `website/public/releases/latest.json`，
提交到 main，再触发 `website.yml` 部署。官网、GitHub Release 和 App 内更新因此始终是同一份。

```sh
# core/Cargo.toml 和 voice/Cargo.toml 先改成同一个版本，写 docs/releases/v0.8.0.md
git tag v0.8.0
git push origin v0.8.0
```

发版说明硬性要求：白话文，只写用户能感知的变化；不要内部函数名、结构体名、P99/ms/MB 等指标。
`scripts/check-changelog.sh docs/releases/v0.8.0.md` 可以在本地先检查。

官网部署只走 GitHub Actions（`website.yml`），需要仓库 Secrets `CLOUDFLARE_API_TOKEN`、
`CLOUDFLARE_ACCOUNT_ID`；本机只用 `npx wrangler dev` 预览。

## 仓库

- `core/`：Rust 引擎
- `voice/`：离线语音识别
- `macos/`：Swift 外壳
- `icons/`：图标（`icons/mytype/make-icons.swift` 生成菜单栏 `menu.pdf`、光标提示 `caret@2x.pdf`、程序坞 `app-1024.png`）
- `spec/`：设置契约
- `scripts/`、`tools/`：词库/码表的构建管线

fcitx5 插件、Linux 设置界面和 `wowtype-config`、Nix/deb/rpm 打包、GNOME 主题都删掉了，需要 Linux 版请用上游。

## 和上游的关系

从 [Gloridust/WowType](https://github.com/Gloridust/WowType) 0.4.0（commit `d145a93`）分出来，之后不跟上游同步，自己走。
代码许可照旧（[MIT](../LICENSE-MIT) / [Apache-2.0](../LICENSE-APACHE)），原作者是 Gloridust。

| 项目 | 上游 0.4.0 | 这里 0.7.0 |
|---|---|---|
| 名字 / bundle id / 设置文件 | WowType / `io.github.gloridust…` / `wowtype.conf` | **MyType / `io.github.yxxbc.inputmethod.MyType` / `mytype.conf`** |
| 版本 | 0.4.0 | 从 **0.5.0** 起自己编 |
| 内置更新 | 无 | **设置「关于」页：检查、下载、安装 pkg** |
