const GITHUB_REPO = "yxxbc/MyType";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;

    // 0. 干净地址和下载别名。
    if (path === "/download" || path === "/download/") {
      return Response.redirect(new URL("/dl", url).toString(), 302);
    }
    if (path === "/changelog" || path === "/changelog/") {
      const target = new URL("/changelog.html", url);
      return env.ASSETS.fetch(new Request(target, request));
    }

    // 版本清单给 App 检查更新用：不要被 CDN 缓存太久，发版后要尽快看到。
    if (path === "/releases/latest.json") {
      const res = await env.ASSETS.fetch(request);
      const headers = new Headers(res.headers);
      headers.set("Content-Type", "application/json; charset=utf-8");
      headers.set("Cache-Control", "public, max-age=60, must-revalidate");
      headers.set("Access-Control-Allow-Origin", "*");
      return new Response(res.body, { status: res.status, headers });
    }

    // 1. 一行安装脚本代理：curl -fsSL https://mytype.yxxbc.bid/install.sh | bash
    if (path === "/install.sh") {
      const upstream = `https://raw.githubusercontent.com/${GITHUB_REPO}/main/install.sh`;
      const res = await fetch(upstream, {
        headers: { "User-Agent": "MyType-Site/1.0" },
        cf: { cacheEverything: true, cacheTtl: 300 },
      });
      if (!res.ok) {
        return new Response("安装脚本暂时不可用", { status: 502 });
      }
      const headers = new Headers(res.headers);
      headers.set("Content-Type", "text/x-shellscript; charset=utf-8");
      headers.set("Cache-Control", "public, max-age=300");
      return new Response(res.body, { status: 200, headers });
    }

    // 2. 自托管下载短链：
    //    /dl 或 /dl/latest           -> 最新版 macOS .pkg
    //    /dl/SHA256SUMS               -> 最新版校验和
    //    /dl/<file>                   -> 最新版指定资产
    //    /dl/<tag>/<file>             -> 指定 tag 的资产
    if (path === "/dl" || path === "/dl/" || path.startsWith("/dl/")) {
      const sub = path.replace(/^\/dl\/?/, "");
      let upstream;
      let downloadName = null;

      if (!sub || sub === "latest") {
        // 先读站点自托管的 latest.json 拿最新版本号和文件名
        let pkgName = null;
        let tag = null;
        try {
          const manifestRes = await env.ASSETS.fetch(new Request(new URL("/releases/latest.json", url.origin)));
          if (manifestRes.ok) {
            const data = await manifestRes.json();
            if (data?.tag && data?.package) {
              tag = data.tag;
              pkgName = data.package;
            }
          }
        } catch {
          // ignore
        }
        if (tag && pkgName) {
          upstream = `https://github.com/${GITHUB_REPO}/releases/download/${tag}/${pkgName}`;
          downloadName = pkgName;
        } else {
          upstream = `https://github.com/${GITHUB_REPO}/releases/latest`;
        }
      } else if (sub.includes("/")) {
        const [tag, ...rest] = sub.split("/");
        const file = rest.join("/");
        if (!tag || !file) {
          return new Response("Not Found", { status: 404 });
        }
        upstream = `https://github.com/${GITHUB_REPO}/releases/download/${tag}/${file}`;
        downloadName = file.split("/").pop();
      } else {
        upstream = `https://github.com/${GITHUB_REPO}/releases/latest/download/${sub}`;
        downloadName = sub;
      }

      const res = await fetch(upstream, {
        redirect: "follow",
        headers: { "User-Agent": "MyType-Site/1.0" },
        cf: { cacheEverything: true, cacheTtl: 3600 },
      });

      if (!res.ok) {
        return new Response("安装包暂时不可用，请稍后再试", { status: res.status === 404 ? 404 : 502 });
      }

      const headers = new Headers();
      const ct = res.headers.get("content-type");
      if (ct) headers.set("Content-Type", ct);
      const cl = res.headers.get("content-length");
      if (cl) headers.set("Content-Length", cl);
      if (downloadName && downloadName.endsWith(".pkg")) {
        headers.set("Content-Disposition", `attachment; filename="${downloadName}"`);
      }
      headers.set("Cache-Control", "public, max-age=3600");
      return new Response(res.body, { status: 200, headers });
    }

    return env.ASSETS.fetch(request);
  },
};
