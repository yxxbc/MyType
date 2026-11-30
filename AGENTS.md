# MyType 项目约定

## 临时目录与清理

跑基准测试、截图之类需要临时目录时：

- 用固定字面路径，例如 `/tmp/mytype-bench`、`/tmp/mytype-shots`，需要干净就先 `rm -rf /tmp/mytype-bench && mkdir -p /tmp/mytype-bench`；
- 不要在 `mktemp -d` 出来的变量上做 `rm -rf "$d"`。

原因：LiteMiyu 对「目标要等运行时才知道的递归删除」（`rm -rf "$VAR"`、`rm -rf $(…)`）一定会弹确认，用户每个实验都得手动批准一次；字面路径（`rm -rf /tmp/mytype-bench`）不会弹。

## 发版与更新日志（硬性要求）

- 每次发版必须有 `docs/releases/<tag>.md`，只用白话文写用户能感知的变化（改了什么、好在哪、怎么用）。
- 禁止内部函数名、结构体名、底层性能指标（P99、ms、MB、RSS 等）和开发术语；`scripts/check-changelog.sh` 会在 Release 工作流里拦截，不通过不发版。
- 官网（`website/public/releases/latest.json`、`/changelog.html`）、App 内更新弹窗、GitHub Release 必须使用同一份发版说明。
- 发版后由 `sync-website-release` 工作流把版本和 SHA256 写进官网清单并部署；官网和 GitHub 的版本、安装包、更新内容必须一致。
- 官网部署走 GitHub Actions（`website.yml`），本机只做 `wrangler dev` 预览，不在本地手动 deploy 上线。
