# Xray-2go 一键安装脚本库

本仓库提供 Xray VMess 一键部署方案，专为高速与安全设计。

---

## ⚡ 快速安装

```bash
curl -sL https://raw.githubusercontent.com/opengaoling/xray-vmess/main/install.sh -o install.sh && bash install.sh
```

---

## 📖 功能说明

安装后自动生成随机高位端口（50000+）的两个 VMess 节点（共用同一 UUID）：

- **VMess TCP**：直连节点，适合直接通过 IP 高速连接。
- **VMess WS**：WebSocket 节点，带随机路径（如 `/a1b2c3d4`），适合套 Cloudflare CDN 或配合反代使用。
- **Caddy 前置反代 + 自动 TLS 证书**：内置 Caddy 作为前置反代（监听 80/443），添加域名后自动申请与续期 HTTPS 证书，并将对应 WebSocket 路径流量反代至本地 Xray WS 端口，同时提供伪装回落页面与 `VMess WS+TLS (443)` 分享链接和二维码。

安装完成后输出分享链接与二维码，同时保存到 `${XRAY_ETC_DIR}/share_link.txt`。

菜单功能：
- 安装 / 卸载 Xray（含 Caddy 服务）
- 更换端口（TCP 与 WS 端口分别更换，自动校验格式、占用与重复，自动同步防火墙规则与 Caddyfile）
- 查看分享链接（含已配置域名的 VMess WS+TLS 443 链接）
- 添加域名（Caddy 前置反代 + 自动申请 HTTPS 证书，支持多域名、DNS 校验、端口冲突检查与证书签发验证）
- 删除域名
- 查看域名与证书状态
- 开启 / 关闭 BBR

## 🌐 Caddy 前置反代与自动证书使用步骤

1. 将域名（如 `proxy.example.com`）的 DNS A/AAAA 记录解析到 VPS IP。
2. 安装脚本时直接按提示输入域名，或运行 `xr` 选择菜单 `5. Add Domain (Caddy Auto TLS)`。
3. 脚本会自动安装 Caddy、放行 `80` / `443` 端口、生成并校验 `Caddyfile`、启动 `xray-caddy` 服务并自动申请 TLS 证书。
4. 完成后自动输出 `VMess WS+TLS`（443 端口）节点链接与二维码。

## 📖 套 Cloudflare 部署示例

1. 安装脚本，记下 VMess WS 端口与随机路径（如 `/a1b2c3d4`）。
2. Cloudflare 解析域名到 VPS IP（灰云直连，或橙云走 CDN；如使用 Caddy 443 反代建议 Cloudflare SSL/TLS 模式设为 **Full** / **Full (strict)**）。
3. 客户端使用 VMess WS 或 VMess WS+TLS 分享链接，地址填域名。

## 🔥 防火墙持久化

- 脚本会把 VMess TCP、WS 端口以及启用 Caddy 后的 `80` / `443` 端口写入 `/etc/iptables/rules.v4`（或对应系统防火墙）。
- 如果服务器在 Oracle Cloud、AWS、GCP 等云平台，还需要在云控制台的安全组/安全列表中放行对应 TCP 端口（使用 Caddy 自动证书需放行 TCP `80` 和 `443`）。

## 🍎 macOS 支持

- 支持 macOS Intel 与 Apple Silicon。
- macOS 会下载 `Xray-macos-64.zip` 或 `Xray-macos-arm64-v8a.zip`，并使用用户级 `launchd` 服务管理进程。
- macOS 不使用 iptables；如启用了系统防火墙，请在系统设置中允许 Xray 入站连接，或按需手动配置 `pf`。

---

## 📄 许可说明
本项目基于 Xray-core。请在遵守当地法律法规的前提下使用。
