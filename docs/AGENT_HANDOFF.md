# Agent Handoff（跨设备接力开发与运维交接文档）

本文档用于帮助在其他设备（另一台 Windows、MacBook）上接力的 AI Agent 快速掌握本项目背景、已完成状态、硬性约束和后续优化方向。

---

## 1. 设备与基础设施全景
- **VPS**：1 台新加坡 Oracle Cloud（ARM64 / aarch64，4 核 24GB RAM，150GB 存储，Ubuntu 24.04 LTS），旧的第三方脚本（`ygkkk`、`kjkkk`、`mtg` 容器等）已全部清理，目前仅运行 `vps-sing-box.service` 和 `vps-sub.service`。
- **桌面端**：2 台 Windows 电脑（家/办公室）+ 1 台 MacBook，均使用 **Clash Verge Rev**（内置 `verge-mihomo` 内核）。
- **移动端**：iPhone，使用 **Shadowrocket（小火箭）**。

---

## 2. 已完成事项（截至 2026-12-06）
1. **VPS 端重构与 v2.9.0 完整形态（`vps/vps.sh`，快捷命令已统一为 `sb`）**：
   - 官方 `SagerNet/sing-box` 单核常开 **4 协议**（`VLESS-Reality` + `Hysteria2` 默认自适应 BBR 兼容千兆家宽/校园网/5G + `TUIC v5` + `AnyTLS` 官方 `stop=8` 填充抗特征），4 主力节点锁定 IPv4 + 真域名严验签、2 IPv6 专线独立走 IPv6，并支持**可选 Cloudflare CDN 复活甲兜底节点**（菜单 `11 → 4` / `sb --cdn`，独立 `CDN_UUID`，含云商安全列表端口提醒）。
   - **安全、权限与稳定性全面加固**：修复 `RETURN` trap 退出 Bug、修复 `iptables` 重复插规则与默认 `DROP` 漏放行、修复 `sing-box` 在 DNS `resolve` 前后双层拦截 `ip_is_private`、全量 YAML 字符串加引号防纯数字 `short-id` 炸订阅、新机先安装 `sb` 再启 systemd、更新内核前先校验配置、菜单 `1` 重置二次确认、`/etc/vps-proxy` 收紧 `0700`/`0600`、隐藏 `SUB_TOKEN` 出进程命令行、`vps-sub` 加 systemd 沙盒 + 并发连接上限 + `vnstat` 15 秒缓存并尊重用户手动关闭状态、升级与体检自动检测公网 IP 变动。
   - **证书续签巡检与多端告警推送（菜单 `11 → 6` / `sb --cert-notify` / `sb --cert-watchdog`）**：每日零常驻 cron 静默巡检主力及 CDN 证书到期日，剩 ≤ 25 天自动抢救失败后推送告警，支持 **Telegram Bot / iPhone Bark / 企业微信群机器人**，消息头固定附带自定义机器备注名（如 `[新加坡甲骨文]`）便于多机区分。
   - **客户端全端升级（跨网络与校园网专项优化）**：
     - Clash Verge Rev `Script.js` 实现 **用途解耦 + 校园网禁 UDP 自动回退 TCP**（`📺 影音自动` `fallback` 优先 `🎬 极速流媒体`、UDP 失效自动切 `⚡ 自动测速` TCP）、全部测速换 `https://www.gstatic.com/generate_204` 防认证页劫持、8 规则集改经 `proxy: "🚀 节点选择"` 直拉 GitHub 官方源、彻底消除空地区/非亚洲前缀误入 `DIRECT` 的 Bug、大文件防偷跑直连（Apple/Windows/Steam 下载 CDN），`dns_config.yaml` 收紧仅监听 `127.0.0.1:1053`；
     - iPhone `shadowrocket/MyRule.conf` 同步升级 HTTPS 测速、校园网 UDP→TCP 回退（`🎬 极速流媒体` 覆盖 `Hy2|Hysteria|TUIC|Reality`）、全规则集切 GitHub 官方源 + 核心域名内置兜底（含 Meta Muse AI）+ `FINAL,DIRECT` 前挂载 Loyalsoldier `gfw.txt`（零国内银行/炒股/微信域名）。
2. **第一台 Windows 电脑优化完成**：
   - 备份原配置（`.bak`），修复原 `config.yaml` 中无效的 `tun.stack: mips` → `mixed`。
   - 开启 `tcp-concurrent: true`（`Merge.yaml`）、优化 `dns_config.yaml`（`fake-ip` + 国内 DoH 加速）、确认 Service Mode + TUN (`Meta`) 正常运行且关闭冗余系统代理。
   - 写入 `Script.js`（已兼容 `SG-Reality` / `SG-Hy2` / `SG-TUIC` 识别极简 4 分组），挂载 8 个 `cdn.jsdelivr.net` 规则集并通过 `verge-mihomo -t` 及实时管道验证全部加载。
3. **iPhone Shadowrocket 配置完成（`shadowrocket/MyRule.conf`）**：
   - 排查替换了原本仅含 2 条 AppleNews 规则的失效配置，定制为「白名单海外应用走代理 + `FINAL,DIRECT`」，100% 保障银行、炒股、微信等国内敏感应用强制直连。

---

## 3. 接力 Agent 必须遵守的硬性约束
1. **严禁提交任何敏感信息到 Git 仓库**：禁止提交真实 VPS IP、订阅 Token、UUID、密钥、SSH 端口、客户端 `profiles.yaml` / `clash-verge.yaml` 等本地文件。
2. **严禁擅自删除或改写用户现有订阅 URL 与节点内容**：在客户端修改 `profiles.yaml` 或 `Script.js` 前，务必先退出客户端或确认不会触发覆盖，并做好 `.bak` 备份。
3. **客户端删除旧订阅时的已知坑**：在 Clash Verge Rev 中删除绑定了 `script: Script` 的旧订阅时，客户端可能连带删除 `uid: Script` 和 `profiles/Script.js`。新增/替换订阅后，务必检查 `profiles.yaml` 中 `uid: Script` 是否存在并重新绑定。
4. **手机端分流底线**：用户明确要求手机端银行、炒股、微信及一切未指定国内软件 **绝对不走代理**，因此 `shadowrocket/MyRule.conf` 必须保持 `FINAL,DIRECT` 架构，新增海外应用时仅在 `FINAL,DIRECT` 之前追加规则。
5. **Windows 修改 Clash Verge Rev 时注意断网窗口**：停止 `clash-verge.exe` 会导致当前机器代理瞬间断开，务必在同一自动化脚本里尽快重启客户端，避免长时间中断。

---

## 4. 后续可继续迭代的方向（Roadmap）
- [ ] **同步到另外两台电脑**：在第二台 Windows 与 MacBook 上，直接按 `README.md` 同步 `Script.js`、`Merge.yaml`、`dns_config.yaml` 并确认开启 `Service Mode + TUN (stack: mixed)` 及 `enable_dns_settings: true`（注意：千万不要改动或删除用户现有订阅 URL）。
- [x] **VPS 端 Cloudflare 域名 + 真 TLS 证书 + HTTPS 订阅**：已在 `vps.sh` v2.6 菜单 `11`（`sb --bind-domain`）完整实现（`acme.sh` + CF DNS-01 自动签发/续签 + 原生 HTTPS 订阅）。
- [ ] **新增第二台廉价美国 VPS 时**：在新机运行 `README.md` 一键命令，随后执行 `sb` → 按 `5`（自动识别 `US` + 32MB BDP + 实测 Brutal）、按 `7`（体检 AI/Netflix 解锁，受限时按 `6` 开原生 WARP）、按 `10`（一键安全加固）。
- [ ] **Shadowrocket 规则维护**：按用户后续新增的海外 App（如 GitHub、TikTok、Spotify 等）在 `shadowrocket/MyRule.conf` 的 `FINAL,DIRECT` 上方按需增补 `RULE-SET` 或 `DOMAIN-SUFFIX`，推送后用户只需在小火箭点一下远程配置「更新」即可同步。
