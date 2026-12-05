# Agent Handoff（跨设备接力开发与运维交接文档）

本文档用于帮助在其他设备（另一台 Windows、MacBook）上接力的 AI Agent 快速掌握本项目背景、已完成状态、硬性约束和后续优化方向。

---

## 1. 设备与基础设施全景
- **VPS**：1 台新加坡 Oracle Cloud（ARM64 / aarch64，4 核 24GB RAM，150GB 存储，Ubuntu 24.04 LTS），旧的第三方脚本（`ygkkk`、`kjkkk`、`mtg` 容器等）已全部清理，目前仅运行 `vps-sing-box.service` 和 `vps-sub.service`。
- **桌面端**：2 台 Windows 电脑（家/办公室）+ 1 台 MacBook，均使用 **Clash Verge Rev**（内置 `verge-mihomo` 内核）。
- **移动端**：iPhone，使用 **Shadowrocket（小火箭）**。

---

## 2. 已完成事项（截至 2026-12-05）
1. **VPS 端重构与 v2.4 工程打磨完成（`vps/vps.sh`，快捷命令已统一为 `sb`）**：
   - 官方 `SagerNet/sing-box` 单核常开 **4 协议**（`VLESS-Reality` + `Hysteria2` + `TUIC v5` + `AnyTLS`），全链路启用 **TCP Fast Open (TFO 0-RTT)** 与 TUIC `reduce_rtt`，通过 `releases.atom` 优先拉取稳定版防 GitHub API 限流。
   - Hysteria2 开启 **Brutal 抗丢包带宽参数** + `20000-29999` UDP 端口跳跃（重启自恢复）+ 可选 `salamander` 混淆。
   - **一键智能全自动调优（菜单 `5` / `sb --auto-tune`）**：自动探测本机硬件（CPU/内存）、地区前缀、三网延迟、真实出口带宽与公网 IPv6 连通性，全自动配置最佳 BDP / Hy2 Brutal / 双栈参数并 SIGHUP 热重载零断流（原逐项修改折叠至高级子菜单）。
   - **内存自适应 BDP 调优**（`<512MB` 限 8MB 防 OOM，大内存机按 `asia` 16MB / `us` 32MB，不替换官方内核）+ 裸 `iptables`/`ip6tables` 自动插队放行到 `REJECT`/`DROP` 之前 + `SIGHUP` 热重载零断流 + `readline` 方向键菜单 + 聚合订阅服务 `nginx` 响应头伪装。
   - 自动检测公网 IPv6 生成 **IPv6 晚高峰专属节点**，内置 **一键网络体检（菜单 `7` / `sb --check`）**、**原生 WARP 解锁（支持自定义域名，菜单 `6`）** 与 **GitHub 一键自更新（菜单 `8` / `sb --self-update`）**；升级时自动清理旧 `/usr/local/bin/vps`。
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
- [ ] **同步到另外两台电脑**：在第二台 Windows 与 MacBook 上完成 Clash Verge Rev 的 `Script.js`、`Merge.yaml`、`dns_config.yaml` 与 `tun.stack: mixed` 同步（可编写跨平台一键同步脚本 `scripts/sync-clash-verge.ps1` 和 `scripts/sync-clash-verge.sh`）。
- [ ] **VPS 端增强**：
  - 如后续绑定了自有域名，可为 `vps-sub.service` 增加 HTTPS（TLS / Caddy 反代）加密订阅传输。
  - 可在 `vps.sh` 中增加一键检测本地端口连通性、流量统计或定时备份 `/etc/vps-proxy/` 配置功能。
  - 若未来需要支持 `AnyTLS` 或新增备用机场聚合，可在 `vps.sh` 与 `clash-verge/Script.js` 中扩展。
- [ ] **Shadowrocket 规则维护**：按用户后续新增的海外 App（如 GitHub、TikTok、Spotify 等）在 `shadowrocket/MyRule.conf` 的 `FINAL,DIRECT` 上方按需增补 `RULE-SET` 或 `DOMAIN-SUFFIX`。
