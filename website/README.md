# MyType 官网

静态页面 + 一个很小的 Cloudflare Worker：`mytype.yxxbc.bid`。

- `public/`：页面、样式、演示脚本、404、更新记录
- `src/index.js`：`/dl` 下载短链、`/install.sh` 代理、`/releases/latest.json` 缓存策略
- `wrangler.jsonc`：Worker 配置（名字 `mytype`，自定义域名 `mytype.yxxbc.bid`）

## 本地预览

```sh
cd website
npx wrangler dev
```

## 部署（走 GitHub Actions，不靠本机）

推送到 `main` 且改动 `website/**` 时，`.github/workflows/website.yml` 会调用 wrangler 部署。
仓库 Secrets 里需要：

- `CLOUDFLARE_API_TOKEN`：至少带 `Workers Scripts:Edit`、`Workers Routes:Edit`、`Zone:Read`
- `CLOUDFLARE_ACCOUNT_ID`：Cloudflare 账号 ID

第一次建自定义域名时可以在本机跑一次 `cd website && npx wrangler deploy` 把 `mytype.yxxbc.bid` 接上；
之后不要在本地手动发布，避免本机状态和 CI 不一致。

## 下载与更新记录

- `/dl`、`/dl/latest`：最新版 self-hosted pkg（Worker 从 GitHub Release 取，经 Cloudflare 转发，中国大陆可直接下载）
- `/dl/<tag>/<文件名>`：指定版本的资产，例如 `/dl/v0.7.2/MyType-0.7.2-macos.pkg`
- `/install.sh`：代理仓库根目录的安装脚本；安装脚本也默认从官网短链下载
- `/releases/latest.json`：版本清单，App「关于」检查更新和网站更新记录都读它
- `/changelog`：白话文更新记录页

## 发布与更新日志硬性规范

- **白话文更新日志（硬性要求）**：`docs/releases/<tag>.md`、官网 `public/releases/latest.json` 以及 App 内更新弹窗展示的 changelog **必须使用简单的白话文**，面向普通用户说明“改了什么、好在哪、怎么用”，禁止出现内部函数名、结构体名、底层性能指标、构建参数或开发术语。
- **单一来源**：发版说明写在 `docs/releases/<tag>.md`，Release 工作流发布后由 `scripts/update-website-manifest.py` 生成 `public/releases/latest.json` 并提交到 `main`，网站随后自动部署。
- **必须包含**：`version`、`tag`、`date`、`package`、`sha256`、`downloadUrl`、`changelog`；`changelog` 是字符串数组，每条一句话。
- **发布前检查**：`scripts/check-changelog.sh` 会拦截技术术语；Release 工作流里失败就不发版。

改 `public/` 里的内容后，提交到 `main` 等 GitHub Actions 部署即可；图片来自仓库根目录的 `docs/images/` 和 `icons/mytype/`，更新时复制到 `public/assets/`。
