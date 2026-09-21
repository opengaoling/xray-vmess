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
- **VMess WS**：WebSocket 节点，带随机路径（`/vmess_xxx`），适合套 Cloudflare CDN 或配合 Nginx 反代使用。

安装完成后输出两条分享链接与二维码，同时保存到 `${XRAY_ETC_DIR}/share_link.txt`。

菜单功能：
- 安装 / 卸载 Xray
- 更换端口（TCP 与 WS 端口分别更换，自动校验格式、占用与重复，自动同步防火墙规则）
- 查看分享链接
- 开启 / 关闭 BBR

## 📖 套 Cloudflare 部署示例

1. 安装脚本，记下 VMess WS 端口与路径（`/vmess_xxx`）。
2. Cloudflare 解析域名到 VPS IP（灰云直连，或橙云走 CDN 并在 Origin Rules 中回源到 WS 端口）。
3. 客户端使用 VMess WS 分享链接，地址填域名。

## 🔥 防火墙持久化

- 脚本会把 VMess TCP 与 WS 两个端口写入 `/etc/iptables/rules.v4`。
- 如果服务器在 Oracle Cloud、AWS、GCP 等云平台，还需要在云控制台的安全组/安全列表中放行对应 TCP 端口。

## 🍎 macOS 支持

- 支持 macOS Intel 与 Apple Silicon。
- macOS 会下载 `Xray-macos-64.zip` 或 `Xray-macos-arm64-v8a.zip`，并使用用户级 `launchd` 服务管理进程。
- macOS 不使用 iptables；如启用了系统防火墙，请在系统设置中允许 Xray 入站连接，或按需手动配置 `pf`。

---

## 📄 许可说明
本项目基于 Xray-core。请在遵守当地法律法规的前提下使用。
