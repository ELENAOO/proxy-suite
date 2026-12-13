# Proxy Suite 项目完整需求与开发交接文档

> v2.11.0 用户要求电脑端一键订阅更新。VPS 刷新时读取公开 policy.json 和 personal.list，合入原订阅。维护者更改旧版扩展或 DNS 模板时应重新生成并检查 policy.json。仅针对单机自建订阅。第三方规则库独立更新。实机部署状态需另行核实，以下历史记录不代表已安装新版。

> **2026-12-13 用户最新确认（方案 A）**：电脑与手机统一默认直连，使用 `rules/personal.list` 共用个人域名。旧版第 7、9 节中的电脑默认走节点仅为历史记录。保留平台特有功能、原分组和订阅。仅修改客户端规则，VPS 原始订阅未变，需加载 Clash 扩展。第 19 节为当时的设备状态，不能据此认定新规则已经部署。

> **文档用途**：供下一位接手本项目的 AI 编程助手与项目维护者完整了解项目背景、全部历史需求演化、已踩坑记录、架构决策、当前代码真实状态、仓库与真实环境的差异以及开发红线。
>
> **文档生成日期**：2026-12-13（基于仓库 commit `110b07b` 与截至当日的完整可用历史对话记录整理）。
>
> **严正说明**：
> 1. 本文档严格脱敏，**不包含**任何真实服务器 IPv4/IPv6、真实域名、密码、API Token、Bot Token、Chat ID、UUID、私钥、完整订阅链接、自定义敏感端口或个人本机用户名路径。
> 2. 本文档严格区分以下四类信息来源，接手 AI **绝对不得**将【AI 自己的推测与建议】误当作【用户明确要求】执行：
>    - **`【用户明确要求】`**：用户本人在历史对话中明确提出、确认或拍板的硬性需求与否决项。
>    - **`【历史测试验证结果】`**：历史对话中经实际操作、终端回显、抓包/探测、测速或用户实测反馈确认的事实结果。
>    - **`【当前代码实际行为】`**：经直接审计当前 GitHub 仓库代码（commit `110b07b`）核实的真实实现逻辑。
>    - **`【AI 自己的推测与建议】`**：前序或当前 AI 基于工程经验给出的分析、推测或可选建议（仅供参考，未获用户确认前禁止擅自落地）。
> 3. 凡历史对话与仓库中无确切依据、无法核实的内容，均明确标注为 **`未知`**，绝不编造。
> 4. 本仓库保留原有的 [`docs/AGENT_HANDOFF.md`](AGENT_HANDOFF.md) 作为简明跨设备快速接力指引，本文档（`docs/PROJECT_REQUIREMENTS.md`）为其完整深度需求与决策档案。

---

## 1. 项目的开发初衷、使用场景与个人使用需求

### 1.1 开发初衷
- **`【用户明确要求】`** 项目最初起于用户希望将 Windows 电脑上的 Clash Verge Rev 分流规则与运行流畅度优化到接近 macOS 的顺滑体验，随后自然扩展到 iPhone 小火箭（Shadowrocket），并进一步决定将自建新加坡 VPS 上原本拼凑使用的第三方脚本（`ygkkk`、`kjkkk`、Docker `mtg` 容器等）彻底清理，重构为一套**完全贴合自身习惯、功能精简、易于管理、跨四台设备统一同步**的自建代理与分流套件。
- **`【用户明确要求】`** 用户自述“不懂底层细节，只会提需求、按步骤操作”，非常依赖将整套配置托管在公开 GitHub 仓库（`ELENAOO/proxy-suite`），以便在不同电脑上通过 AI 编程助手接力维护、一键拉取更新，避免重复手工折腾。

### 1.2 核心使用场景与日常应用
- **`【用户明确要求】`** 多场景日常网络切换：
  1. **家里千兆宽带 Wi-Fi**（使用频率最高、对高网速/看高清视频与下载需求最大）；
  2. **学校办公环境 / 校园网**（网速较慢、可能存在 UDP 限流/封禁或认证页劫持，同时需要正常访问校园内网资源）；
  3. **外出手机运营商网络（5G/蜂窝流量）**（带宽动态波动）。
- **`【用户明确要求】`** 核心需代理的海外软件与服务：
  - AI 工具：ChatGPT (`openai.com` / `chatgpt.com`)、Claude (`claude.ai` / `anthropic.com`)、Gemini (`gemini.google.com` / `aistudio.google.com`)、**Meta Muse AI** (`meta.ai` / `muse.ai` / `ai.meta.com`)、Grok、Perplexity、Poe、Cursor；
  - 社交与通讯：X / Twitter、Telegram（含群组视频加载）、Instagram、WhatsApp；
  - 影音与日常海外服务：YouTube、Netflix、Disney+、Twitch、Google 全家桶、Gmail、GitHub（含规则更新拉取）、一般被墙海外网站（如 Reddit、Wikipedia 等）。
- **`【用户明确要求】`** 绝对不能误走代理的国内敏感与日常场景：
  - 国内银行 App、炒股软件、微信、校园内网及所有未墙国内软件/网站，必须 **100% 国内直连**。

### 1.3 个人使用习惯与审美偏好
- **`【用户明确要求】`** **极度偏好简洁直观，反感套娃策略组**：用户只有 1 台主力 VPS、共几个协议节点，平时习惯**手动直接点选节点**，不希望在客户端里维护“AI 专用 / 极速流媒体 / 全球直连 / 影音自动”等多层套娃分组。
- **`【用户明确要求】`** **节点与订阅命名视觉友好**：节点名去掉冗长字母前缀（如 `SG-`），改用**国旗 Emoji + 协议 + 清晰中文用途**（如 `🇸🇬 Reality-日常稳定`、`🇸🇬 Hy2-家宽极速`）；订阅卡片/分组名使用**国旗 Emoji + 运营商名**（如 `🇸🇬 Oracle`，未来扩充美国机自动变 `🇺🇸 RackNerd`）。
- **`【用户明确要求】`** **运维交互极简**：偏爱在 FinalShell 中用极短命令（`sb`）调出纯数字中文菜单一键操作（如 `sb → 8` 一键同步更新、`sb → 5` 一键智能调优），不希望手动跑繁琐脚本。
- **`【用户明确要求】`** **零打扰异常告警**：日常正常运行不发废话通知，仅在异常（证书续签失败、流量超阈值、服务崩溃、公网 IP 变动）时通过 Telegram 推送提醒，且消息必须带**机器标识**以区分未来多台 VPS。

---

## 2. 服务器、电脑、手机及网络环境

### 2.1 VPS 服务器环境
- **`【历史测试验证结果】`** 主力服务器（共 1 台）：
  - **云厂商与地区**：Oracle Cloud（甲骨文云），新加坡区域。
  - **账号与计费属性**：原免费账号已升级为按量付费（PAYG），当前配置处于 Always Free 免费额度内；用户核对过历史账单为 `0`（免费状态），且控制台显示 4 核 24GB 始终满足免费标准；PAYG 账号按甲骨文政策豁免免费账号的 30 天闲置回收规则。
  - **硬件规格**：ARM64（`aarch64`），4 OCPU、24 GB RAM（实测 `23972 MB`）、约 150 GB 磁盘空间。
  - **网络能力**：具备独立公网 IPv4（`<VPS_IPV4>`）与独立公网 IPv6（`<VPS_IPV6>`）；VPS 国际出口单线程实测约 `1208 Mbps`；每月免费出站流量配额 `10 TB`（`10240 GB`，自然月 1 号重置）。
  - **操作系统与内核**：`Ubuntu 24.04.5 LTS`，初始内核 `GNU/Linux 6.17.0-1014-oracle aarch64`，2026-12-05 系统更新重启后升级为 `GNU/Linux 7.0.0-1017-oracle aarch64`。
  - **管理方式**：用户使用 **FinalShell** 通过自定义 SSH 端口（`<SSH_PORT>`）以 `root` 身份登录管理。
  - **旧环境清理情况**：原本运行的第三方脚本（`ygkkk`、`kjkkk`、Docker 容器 `ghcr.io/9seconds/mtg:2` 等）已于 2026-12-05 清理。
- **`【用户明确要求】`** 域名与 Cloudflare 托管：
  - 用户自有域名托管在 **Cloudflare**；
  - 已配置主力直连真证书子域名 `<PRIMARY_DOMAIN>`（**灰云仅 DNS**，仅保留单条 `A` 记录指向 `<VPS_IPV4>`，已删除 `AAAA` 记录），通过 `acme.sh` + Cloudflare DNS-01 签发 Let's Encrypt ECC-256 真证书（到期日 `2027-03-05`，已挂自动续签）；
  - 已于 Cloudflare 控制台预先配置好备用 CDN 复活甲子域名 `<CDN_DOMAIN>`（**橙云已代理** `A` 记录指向 `<VPS_IPV4>`，SSL/TLS 模式 `Full`，WebSockets `ON`），经 Google DoH 实测解析生效。
- **`【用户明确要求】`** 未来备用 VPS 意向（尚未购买）：
  - 预算倾向 ¥100/年左右或更低（“够用情况下价格越低越好”），要求独立 IPv4 + 完整 KVM 虚拟化；
  - 地区明确**不考虑香港**，优先美国西海岸或日本（AI 分析后推荐美西如 RackNerd / CloudCone / ColoCrossing，用户尚未下单）。

### 2.2 客户端设备环境
- **`【用户明确要求】`** 共 4 台终端设备：
  1. **家用 Windows 电脑（第一台 Windows）**：
     - **`【历史测试验证结果】`** 系统 `Microsoft Windows 11 专业版`（`10.0.26300`，64 位）；客户端 **Clash Verge Rev `2.5.10`**，内置内核 **`Mihomo Meta v1.19.33 windows amd64 with go1.26.10` (`with_gvisor`)**。
  2. **学校/办公室 Windows 电脑（第二台 Windows）**：
     - 客户端为 Clash Verge Rev；具体 Windows 版本与客户端版本号 **`未知`**。
  3. **MacBook（1 台）**：
     - 客户端为 Clash Verge Rev；具体芯片型号、macOS 版本与客户端版本号 **`未知`**。
  4. **iPhone（1 台）**：
     - 客户端为 **Shadowrocket（小火箭）**；具体机型、iOS 版本与小火箭版本号 **`未知`**。

### 2.3 网络环境与实测数据
- **`【用户明确要求】`** + **`【历史测试验证结果】`** **家里宽带**：标称 `1000 Mbps`（千兆宽带），支持原生 IPv6；2026-12-06 用户实测结果：
  - 电脑端：下载 **`517 Mbps`**，上传 **`113 Mbps`**；
  - 手机端：下载 **`764 Mbps`**，上传 **`118 Mbps`**。
  - IPv4/IPv6 晚高峰历史特征：新加坡主力节点实测延迟约 `75~101 ms`，IPv6 专线节点实测约 `86 Mbps`；曾发现某免费域名后缀在国内宽带被 TCP SNI 阻断，更换至现用主力域名后缀后恢复正常。
- **`【用户明确要求】`** **学校办公校园网**：网速明显低于千兆家宽，存在潜在 UDP 限制/封禁及校园网内网访问需求；实际带宽与是否封禁 UDP/5223 端口 **`未知`**（未提供实测日志）。
- **`【用户明确要求】`** **手机蜂窝网络**：国内运营商流量（具体运营商与套餐速率 **`未知`**）。

---

## 3. 用户曾经明确提出过的所有功能需求（按时间演化汇总）

以下条目全部属于 **`【用户明确要求】`**：

1. **Windows Clash Verge Rev 无损优化（2026-12-05）**
   - 保留现有订阅 URL 和节点内容的前提下，先备份配置再写入扩展脚本 `Script.js`，排查并优化 Windows 下 TUN/Service Mode/DNS 设置，达到接近 macOS 的流畅体验。
2. **iPhone 小火箭定制白名单分流规则（2026-12-05）**
   - 将 X/Twitter、Telegram、各类 AI（GPT/Claude/Gemini 等）、Gmail、Google、Instagram、WhatsApp、YouTube 走代理；
   - 银行、炒股、微信及所有国内敏感/常规软件**坚决直连**；
   - 规则上传到 GitHub，支持小火箭通过远程 URL 一键拉取更新，免手动编辑。
3. **定制极简自建 VPS 脚本与聚合订阅（2026-12-05）**
   - 清理旧第三方脚本（`ygkkk`、`kjkkk`、`mtg` 等），量身定制单核 `sing-box` 极简脚本；
   - 节点名称简洁且标注清晰用途，全自动安装；
   - 提供**聚合订阅链接 + 二维码**，让 4 台设备一键同步拉取全部节点，而非逐条导入；
   - 搭建并公开 GitHub 仓库（`ELENAOO/proxy-suite`），仓库主页置顶一键安装/无损升级命令，方便其他电脑及接力 AI 协作。
4. **增强协议与网络优化（v2.0 ~ v2.4）**
   - 接入 AnyTLS 作为常开抗封备用协议、支持 IPv6 专线节点、内置网络体检（三网回程/解锁/测速）、内置原生 WARP 解锁管理（支持自定义域名）；
   - 将 VPS 快捷指令从 `vps` 改为 **`sb`**；
   - 菜单增加「一键拉取 GitHub 最新脚本并无损更新」（菜单 `8`）；
   - 菜单增加「一键智能全自动调优」（菜单 `5`）；
   - 解决在 `sb` 菜单内做调整/更新时 FinalShell SSH 断连的痛点（要求尽可能不中断 SSH 连接）。
5. **安全、隐私、稳定性加固（v2.5）**
   - 采纳服务端拦截 BT/P2P + 私有内网隔离、AnyTLS 官方填充方案、Reality 低扎堆 SNI 优选、VPS 一键安全加固（Fail2ban + 自动安全补丁 + journald 日志封顶）、服务端加密 DoH、客户端 Chrome 指纹与 YouTube QUIC 拦截等 8 项加固。
6. **自有域名绑定 + 真 TLS 证书 + 原生 HTTPS 订阅（v2.6）**
   - 利用用户 Cloudflare 托管的自有域名签发 Let's Encrypt 真证书、取消自签 `skip-cert-verify`、升级为 HTTPS 订阅；
   - 由 AI 协助通过浏览器在 Cloudflare 后台完成 DNS 与 API Token 配置；
   - 确认新 HTTPS 订阅生效后，移除客户端旧的无域名 HTTP 订阅（不想保留冗余）。
7. **月流量配额统计、客户端进度条显示与手动校准（v2.7）**
   - 针对甲骨文每月 10TB（及未来其他 VPS 的月配额），增加实时剩余流量统计并在 Clash/小火箭卡片显示；
   - 支持**手动输入云商后台真实已用 GB 进行校准**，后续在此基础上累加、下个计费周期自动归零。
8. **老牌机场级体验升级 + 可选 CDN 复活甲 + 大文件直连（v2.8）**
   - 采纳单链接 UA 自适应订阅、订阅友好命名、24h 自动更新头、可选 Cloudflare CDN 复活甲兜底节点、Apple/Windows/Steam 大文件下载直连；
   - *(注：当时曾同意试用“节点用途解耦”多分组，但后续实测后明确撤回并改为极简方案，见第 4 节。)*
9. **新增 Meta Muse AI 走代理（v2.8.1）**
   - 因手机打开 Meta Muse AI 报“网络代理不对”，明确要求将 Meta Muse AI 加入代理规则。
10. **跨模型审查（Claude + ChatGPT 6.2）筛选后的稳定性与多网络修复（v2.9.0）**
    - 修复 `unbound variable`、`iptables` 重复规则、`ip_is_private` 顺序、YAML 引号等全部真实 Bug；
    - 适配家里 1000M / 校园网 / 5G 切换，将 Hy2 默认改为自适应 BBR；
    - 小火箭增加公开被墙网站清单（GFWList）以便自动覆盖新海外网站/App，同时不破坏国内直连；
    - 规则集改为通过代理从稳定源拉取；
    - 收紧订阅服务权限（目录/文件权限 + systemd 沙盒 + 隐藏 Token + 尊重关闭状态）；
    - 新增证书续签失败自动推送通知，并接入用户自建 **Telegram Bot**，且明确要求**告警消息必须标注是哪台机器**。
11. **去套娃极简化 + 国旗 Emoji 命名 + 运营商自动订阅名 + 家宽专享 Hy2（v2.10.0 ~ v2.10.1）**
    - **去掉所有套娃分组**：Clash 自建单机仅留极简手选，小火箭彻底去掉分组直接单节点用，且明确确认**国内直连/银行/微信/未墙网站规则 100% 保留**；
    - **去掉 `SG-` 字母前缀，统一改为国旗 Emoji**（如 `🇸🇬 Reality-日常稳定`，未来美国机自动 `🇺🇸 ...`）；
    - **订阅卡片/分组名自动改为「国旗 Emoji + 运营商」**（如 `🇸🇬 Oracle`，未来美国机 `🇺🇸 RackNerd`），且要求 Clash Verge Rev 与 iPhone 小火箭均自动生效；
    - **单独提供一个供家里千兆宽带专用的高速 Hy2 节点**（同端口双模式，基于用户实测 517/113M 与 764/118M 设定稳妥 Brutal 速率 `80/300 Mbps`）；
    - 优化小火箭在「配置」模式下点更新配置报网络错误的问题。
12. **四合一静默运维巡检告警 + Cloudflare CDN 复活甲准备（v2.10.2）**
    - 同意在原有 Telegram 证书续签巡检基础上，顺带扩展 80%/90% 月流量防偷跑预警、节点服务崩溃自动拉起自愈、公网 IPv4 变动提醒；
    - 同意由 AI 在 Cloudflare 控制台配好 CDN 复活甲橙云域名记录，后续由用户在 FinalShell 一次性升级并开启。
13. **小火箭苹果推送（APNs）优化（commit `110b07b`，2026-12-13）**
    - 因 iPhone 上 Meta Muse AI 锁屏/后台收不到通知，同意将 `push.apple.com` 置顶直连及 `skip-proxy` / `always-real-ip` 完整优化更新进 `shadowrocket/MyRule.conf`。

---

## 4. 用户明确拒绝过或试用后否决的设计方案及原因

以下每一项均来自 **`【用户明确要求】`**（明确拒绝或实测后否决）：

| 被拒绝 / 否决的方案 | 决策阶段 | 明确原因 |
| :--- | :--- | :--- |
| **购买 iOS 付费客户端 Stash** | 2026-12-05 | 用户手机已拥有 Shadowrocket，不想额外花钱购买新客户端。 |
| **每次上网前手动运行本地测速选优脚本**（`best-node.ps1` / `best-node.sh`） | 2026-12-05 (v2.3 → v2.4) | 用户表示“太麻烦了，不可能每次使用前都手动跑一下”，且客户端不支持订阅刷新时自动弹窗给出真实下载速率冠军。 |
| **VPS 一键备份与迁移功能** | 2026-12-05 (v2.5) 及 2026-12-06 (v2.9.0) **两次明确拒绝** | 用户认为即使重装系统或换新机，重新跑一遍一键安装脚本并重新扫码订阅也不麻烦，不需要增加备份/恢复复杂度。 |
| **住宅 IP / 家宽落地（“加速宽”）** | 2026-12-06 | 额外付费且当前甲骨文新加坡 IP 原生解锁 AI 与流媒体正常，无必要。 |
| **SOCKS5 / 自定义链式落地代理** | 2026-12-06 | 单机直飞最快最稳，现有内置免费 WARP（菜单 `6`）已足够应急解锁，暂不需要增加服务端链式代理复杂度。 |
| **多套娃策略组（节点用途解耦）**：Clash 端的 `🤖 AI 专用` / `🎬 极速流媒体` / `🛡️ 稳定防跳IP` / `🎯 全球直连` 与小火箭的 6 个 `[Proxy Group]` | 2026-12-06 (v2.8~v2.9 试用 → **v2.10.0 彻底移除**) | **实测体验差**：单机只有几个同 IP 节点，用户基本都是手动点选，多层分组显得“很鸡肋、不方便、怪异”；小火箭本身也以单节点使用为主。 |
| **强制禁用无域名 HTTP / 自签引导模式**（来自 ChatGPT 6.2 审查建议） | 2026-12-06 | 主力机已绑定真证书，保留无域名模式是为了未来新购测试小鸡在未绑域名前也能快速跑通，不应自断后路。 |
| **给 `sub_server.py` 前置 Nginx / Caddy 反代**（来自 ChatGPT 6.2 审查建议） | 2026-12-06 | 仅 4 台自用设备低频刷新，已有 systemd 沙盒 + 并发上限 + 缓存，常驻 Nginx 属于过度工程且易抢占 443 端口。 |
| **自建 Release 签名清单、禁止从 GitHub `main` 一键自更新**（来自 ChatGPT 6.2 审查建议） | 2026-12-06 | 个人维护仓库，强行加签名发版流程会让每次加个域名都极度繁琐，现有语法校验 + `sing-box check` 已足够。 |
| **删除 `Subscription-Userinfo` 响应头的 `expire` 字段**（来自 ChatGPT 6.2 审查建议） | 2026-12-06 | 用户依赖客户端卡片上的该日期直观查看“下次流量清零重置日”。 |
| **开启 Windows TUN `strict-route: true` 与关闭 TUIC `0-RTT`**（来自 ChatGPT 6.2 审查建议） | 2026-12-06 | `strict-route: true` 在 Windows 校园网/局域网下极易导致教务内网或本地服务断网；`0-RTT` 是 TUIC 秒开的核心优势。 |
| **甲骨文实例从 4 核 24G 降配为 2 核 12G** | 2026-12-06 | 控制台实测确认 4 核 24G 始终满足 Always Free 标准，无必要降配重折腾。 |
| **再注册第二个甲骨文免费账号 / 薅 AWS、GCP 免费服务器** | 2026-12-06 | 评估风控与折腾成本后放弃。 |
| **香港地区备用 VPS** | 2026-12-06 | 用户明确表示备用机“不考虑香港”，亚洲仅考虑日本，或选美国。 |
| **在现有 Cloudflare 主账号部署 `cmliu/edgetunnel`** | 2026-12-11 | 存在 CF 条款封号连坐主力域名的高风险，用户评估后转向关注低价独立备用 VPS（暂未部署）。 |

---

## 5. 当前核心功能设计原因与当初解决的问题

| 功能 / 设计决策 | 当初解决的具体问题 | 来源分类 |
| :--- | :--- | :--- |
| **单核 `sing-box` 4 协议主力架构**（VLESS-Reality + Hysteria2 + TUIC v5 + AnyTLS） | 替代早期多脚本混装与冗余协议；Reality(TCP) 保障校园网禁 UDP 与极致稳抗封，Hy2/TUIC(UDP) 拉高晚高峰吞吐与秒开体验，AnyTLS(TCP + `stop=8` 填充) 作为第 4 道抗特征防线。 | `【当前代码实际行为】` + `【用户明确要求】` |
| **Hy2 同端口双模式共存**（`ignore_client_bandwidth: false` → `Hy2-家宽极速 80/300M` + `Hy2-自适应 BBR`） | 解决两难矛盾：早期 `do_auto_tune` 把 VPS 出口速率塞进 Brutal 导致校园网/5G 严重丢包限速；改为全局 BBR 后用户又希望家里 1000M 宽带能暴力跑满。利用 `sing-box` 客户端协商特性，**不开新端口、不改云防火墙**即可同时提供两种节点。 | `【当前代码实际行为】` + `【历史测试验证结果】` + `【用户明确要求】` |
| **主力 4 节点绑定 IPv4 + 真域名 SNI 严验签；IPv6 节点独立直连 IPv6** | 解决早期双栈域名（`A + AAAA`）导致主力节点（尤其 AnyTLS）优先走运营商不稳定的 IPv6 路线并触发频繁 `EOF`/断流的问题，同时 100% 保留真证书严校验与独立 IPv6 晚高峰通道。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **AnyTLS 客户端 `tfo: false` 与 `min-idle-session: 0`** | 解决客户端空连接池/TFO 引发的 AnyTLS `EOF` 连接失败。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **`sub_server.py` 子线程 TLS 握手（8s 超时）+ 12 并发信号量 + 15s 缓存 + 读 `env` 隐藏 Token + systemd 严格沙盒** | 解决公网扫描器半开连接卡死主线程导致的 Clash `fail to fetch`；解决 `ps aux` 暴露 Token 与 root 裸跑风险；`RestrictAddressFamilies` 显式保留 `AF_NETLINK` 解决沙盒下 `ip route` 无法探测默认网卡的问题。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **单一 RFC 5987 `Content-Disposition` + `Profile-Title: base64:...` + 小火箭正文首行 `REMARKS=`** | 解决 Clash Verge Rev 遇到双参数 `Content-Disposition` 降级显示 `remote file` 的问题，以及小火箭刷新订阅不会自动更新分组名为 `🇸🇬 Oracle` 的问题。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **`Script.js` 仅直连合法纯 IPv4/IPv6 服务器地址，不直连域名** | 既防止 `sing-box` 重载或 FinalShell 连 VPS IP 时触发 SSH 代理套娃断连，又避免域名型 HTTPS 订阅被强行拉去直连而撞上国内 SNI 阻断导致 `fail to fetch`。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **`sing-box` 路由在 `resolve` 前后双层拦截 `ip_is_private` + 拦截 `bittorrent`** | 防止下载器误走代理触发甲骨文 DMCA 封号，以及防止恶意域名通过 DNS 解析绕过前置私网检查打向回环或云元数据地址（`169.254.169.254`）。 | `【当前代码实际行为】` |
| **`iptables_allow_before_reject` 去重 + 默认 `DROP` 兼容 + 卸载清理** | 解决甲骨文 Ubuntu 默认带 `REJECT` 规则导致普通 `-A` 放行不生效、原查重逻辑漏查 `vps-allow` 注释导致反复插重复规则，以及卸载后残留规则的问题。 | `【当前代码实际行为】` |
| **`do_self_update` 读 GitHub `commits/main.atom` 最新 SHA 拉取** | 解决 `raw.githubusercontent.com` CDN 缓存数分钟导致用户立刻执行 `sb → 8` 拉到旧版本脚本的问题。 | `【当前代码实际行为】` + `【历史测试验证结果】` |
| **仅当 `config.json` SHA-256 变化时才 `SIGHUP` 热重载 `sing-box`** | 解决用户在 `sb` 菜单更新脚本或做非核心修改时 FinalShell SSH 频繁闪断的痛点。 | `【当前代码实际行为】` + `【用户明确要求】` |
| **规则集改为经代理从 GitHub 官方源拉取 + 测速换 HTTPS `gstatic`** | 解决 `cdn.jsdelivr.net` 在国内间歇性抽风导致规则失效，以及校园网认证页劫持 HTTP 测速地址产生假阳性的问题。 | `【当前代码实际行为】` |
| **`dns_config.yaml` 监听收紧为 `127.0.0.1:1053`** | 防止在学校校园网或公共 Wi-Fi 环境下向局域网暴露本机 DNS 端口。 | `【当前代码实际行为】` |
| **Apple / Windows / Steam 下载 CDN 直连 + YouTube UDP 443 拦截** | 防止大体积系统更新与游戏本体下载偷跑 VPS 流量且直连国内 CDN 更快；拦截 YouTube QUIC 防止部分网络环境 UDP 限速导致视频缓冲卡顿。 | `【当前代码实际行为】` |
| **小火箭 `MyRule.conf` 置顶 GitHub/jsDelivr 代理 + `push.apple.com` 直连/真实 IP** | 解决小火箭在「配置」模式下点更新配置报网络错误；优化苹果 APNs 锁屏长连接避免 Fake-IP 与多规则集遍历干扰。 | `【当前代码实际行为】` + `【历史测试验证结果】` |

---

## 6. VPS 脚本（`vps/vps.sh`）的功能清单与设计决策

以下功能与参数均为 **`【当前代码实际行为】`**（版本 `SCRIPT_VERSION="v2.10.2"`，快捷命令 `/usr/local/bin/sb`，配置目录 `/etc/vps-proxy` 权限 `0700`，密钥/配置文件权限 `0600`）：

### 6.1 交互菜单（`sb`）与 CLI 参数清单

| 菜单项 | CLI 快捷参数 | 核心功能 |
| :--- | :--- | :--- |
| `1` | `--install` | 全新一键安装 / 重置（含二次确认防误触）：装依赖、拉最新稳定版 `sing-box`、自动优选低扎堆 Reality SNI、配置 BBR/BDP、生成 4 协议+IPv6+聚合订阅、放行防火墙并注册 systemd 服务 |
| `2` | — | 查看聚合订阅链接（单链接按 UA 自适应，同时支持 `/clash.yaml` 与 `/sub.txt`）及终端二维码 |
| `3` | — | 打印单节点 URI 链接与完整 Clash YAML |
| `4` | — | 订阅服务管理：`1` 开启、`2` 临时关闭（且后续升级与续签**尊重关闭状态**不擅自重启）、`3` 重置 32 位随机 Token（明确提示旧节点密码不受影响）、`4` 自定义订阅显示名（默认自动 `国旗 + 运营商`） |
| `5` | `--auto-tune` | 性能与参数调优：`1` 一键智能全自动调优（探测 CPU/内存、地区码/运营商、三网回程 RTT 决定 `asia=16M`/`us=32M`/`<512M=8M` BDP 档位、探测 IPv6、优选 Reality SNI、保持 Hy2 自适应 BBR 不乱填 Brutal、检测 AI 原生解锁、哈希未变不重载内核）；`2` 手动高级微调（含地区、运营商、BDP、IPv6、家宽极速 Brutal 开关与上下行值、Salamander 混淆、端口跳跃、各协议端口与 SNI） |
| `6` | — | WARP 原生 WireGuard 解锁管理（支持额外自定义走 WARP 的域名，默认包含 OpenAI/Anthropic/Gemini/Netflix/`ip.sb`） |
| `7` | `--check` | 一键网络体检（三网回程识别、AI/流媒体解锁探测、单线程出口测速、公网 IP 变动检测） |
| `8` | `--self-update` | 穿透 GitHub CDN 缓存一键拉取最新 `vps.sh` 并执行无损升级（`--upgrade`） |
| `9` | — | 更新官方 `sing-box` 内核（优先走无限流 `releases.atom`，**先用新内核校验现有 `config.json` 通过后再覆盖**） |
| `10` | `--harden` | 一键系统安全加固（`journald` 100MB/14天封顶、`fail2ban` 保护当前 SSH 端口、自动安全更新，并核验服务真实生效状态） |
| `11` | `--bind-domain` / `--cdn` / `--cert-notify` | 域名与运维子菜单：`1` CF DNS-01 申请主力 ECC-256 真证书（隐藏输入 `CF_Token`）；`2` 解绑恢复自签；`3` 查看证书与 cron；`4` 开启/配置 CF CDN 复活甲（仅允许 CF 端口 `2053/2083/2087/2096/8443`，独立 `CDN_UUID`，自动复用 `CF_Token` 签独立证书并提示云防火墙放行）；`5` 关闭 CDN；`6` 配置四合一静默巡检与通知（Telegram / Bark / 企业微信，带自定义机器标识） |
| `12` | `--traffic` | 基于 `vnstat` 的月出站流量配额管理（默认 `10240 GB` / 每月 `1` 号重置）：支持输入云商后台真实已用 GB 手动校准（同周期叠加、换周期自动归零）、自定义配额与重置日、清除校准、查看明细 |
| `13` | — | 查看 `vps-sing-box` 与 `vps-sub` 状态/日志并可选重启 |
| `14` | — | 彻底卸载（二次确认，清理服务、脚本、sysctl、NAT 跳跃规则、`vps-allow` 防火墙规则、cron 巡检与 `/etc/vps-proxy`） |
| *(内部)* | `--setup` / `--upgrade` / `--apply-hop` / `--cert-watchdog` | 无损安装/升级入口、systemd `ExecStartPre` 端口跳跃挂载、每日 `04:17` cron 四合一静默巡检入口 |

### 6.2 服务端生成节点清单与关键默认参数
- **`【当前代码实际行为】`** 默认生成节点（新加坡 Oracle 机自动识别国旗 `🇸🇬`、运营商 `Oracle`）：
  1. `🇸🇬 Reality-日常稳定`：VLESS + Reality + Vision + TCP Fast Open（IPv4，低扎堆 SNI 池自动优选，`www.apple.com` 仅作全不可达兜底）；
  2. `🇸🇬 Hy2-家宽极速`：Hysteria2 Brutal（默认开启 `HY2_HOME_ENABLE=1`，默认 **`80 Mbps` 上行 / `300 Mbps` 下行** + 端口跳跃，IPv4）；
  3. `🇸🇬 Hy2-自适应`：Hysteria2 自适应 BBR（省略上下行带宽 + 端口跳跃 + 可选 Salamander 混淆，IPv4，与家宽极速共用同一 UDP 端口）；
  4. `🇸🇬 TUIC-秒开备用`：TUIC v5（BBR + `zero_rtt_handshake: true`，IPv4）；
  5. `🇸🇬 AnyTLS-抗封备用`：AnyTLS（常开 + 官方 `stop=8` padding 方案，客户端 `tfo: false` + `min-idle-session: 0`，IPv4）；
  6. `🇸🇬 Reality-IPv6晚高峰`：VLESS-Reality（直连 IPv6，需有公网 IPv6）；
  7. `🇸🇬 Hy2-IPv6极速`：Hysteria2 自适应 BBR + IPv6 端口跳跃（直连 IPv6，需有公网 IPv6）；
  8. `🇸🇬 CDN-复活备用`（可选，默认关闭 `CDN_ENABLE=0`）：VLESS + WebSocket + TLS（独立 `CDN_UUID`，默认端口 `2053`，`udp: false`）。
- **`【当前代码实际行为】`** 每日 `04:17` 四合一静默巡检（`do_cert_watchdog`）：
  1. 检测 `vps-sing-box` 存活，异常停止时自动尝试重启并按成功/失败推送告警；
  2. 检测月出站流量是否达到 **80% / 90%**（同周期每档仅提醒一次，防刷屏）；
  3. 检测公网 IPv4 是否与 `env` 记录不一致（每 23 小时最多报一次）；
  4. 检测主力证书与 CDN 证书剩余有效期（`<= 25` 天先主动执行 `acme.sh --cron` 抢救一次，仍失败则告警：25~8 天每 3 天报一次，`<= 7` 天每天报一次；续签成功时仅在 `NOTIFY_ON_SUCCESS=1` 时报平安）。

---

## 7. Clash Verge Rev 的配置需求与分流原则

### 7.1 策略组原则
- **`【用户明确要求】`** + **`【当前代码实际行为】`**
  - **自建单机场景**（`Script.js` 通过识别国旗/前缀 + `Reality|Hy2|TUIC|AnyTLS|CDN` 或 `甲骨文`/`instance-` 且仅命中 0~1 个地区）：
    - 彻底取消所有套娃分组，仅生成 1 个主控选择组 **`🚀 节点选择`**（列出全部节点 + 1 个可选 `⚡ 自动测速` + `DIRECT`）以及 1 个后台测速组 **`⚡ 自动测速`**；
    - **`⚡ 自动测速` 明确排除**匹配 `/CDN|复活|家宽极速/i` 的节点（防止外出连校园网/5G 时误切到 Brutal 节点或低速 CDN 兜底节点）；
    - 用户在 `🚀 节点选择` 手选任意节点，全局所有走代理的流量（AI / YouTube / 海外网站）统一走该节点。
  - **多地区 / 第三方机场场景**（未来同时导入多国 VPS 或机场订阅，命中 `>= 2` 个地区时）：
    - 自动展开 `🚀 节点选择`、`🤖 AI 专用`（排除香港节点，且永不混入 `DIRECT`）、`⚡ 自动测速` 及各非空地区自动测速组（港/新/日/美/台）。
  - **过滤与指纹**：自动过滤机场信息节点（`/到期|剩余|流量|永久|重要提示|官网|\[国内\]/i`）；为 `vless`/`vmess`/`trojan`/`anytls` 节点默认补齐 `client-fingerprint: chrome`。
  - **测速地址**：统一使用 `https://www.gstatic.com/generate_204`（防止校园网认证页劫持 HTTP 测速）。

### 7.2 分流规则优先级（`clash-verge/Script.js`）
- **`【当前代码实际行为】`** 严格按以下自上而下顺序匹配：
  1. `vpsDirectRules`：仅对合法纯 IPv4/IPv6 的代理服务器地址加 `IP-CIDR(...,DIRECT,no-resolve)`（最多 20 条），防止 SSH 代理套娃断连且不误伤域名型 HTTPS 订阅；
  2. `RULE-SET,private,DIRECT` + `RULE-SET,lancidr,DIRECT,no-resolve`（私有域名与局域网 IP 直连）；
  3. `RULE-SET,reject,REJECT`（广告/追踪拦截）；
  4. `bulkDownloadDirectRules`（Apple 系统更新与 App Store 资源、Windows Update、Steam 游戏本体下载 CDN 强制直连，Steam 商店与社区仍走代理）；
  5. `AND,((NETWORK,UDP),(DST-PORT,443),(RULE-SET,youtube)),REJECT`（拦截 YouTube QUIC，强制回落 TCP 防卡顿）；
  6. `meta.ai` / `muse.ai` / `ai.meta.com` + `RULE-SET,ai` → 走 `aiTarget`（自建单机即 `🚀 节点选择`，多地区为 `🤖 AI 专用`）；
  7. `RULE-SET,direct,DIRECT` + `RULE-SET,cncidr,DIRECT,no-resolve` + `GEOIP,CN,DIRECT,no-resolve`（国内域名与国内 IP 100% 直连）；
  8. `MATCH,🚀 节点选择`（黑名单兜底模式：其余未命中直连的境外流量全部走代理）。
- **`【当前代码实际行为】`** 所有 `rule-providers` 均通过 `proxy: "🚀 节点选择"` 从 GitHub 官方源（`Loyalsoldier/clash-rules` 与 `MetaCubeX/meta-rules-dat`）每 24 小时拉取，不再依赖 `cdn.jsdelivr.net`。

### 7.3 DNS、Merge 与 TUN 核心要求
- **`【当前代码实际行为】`** + **`【历史测试验证结果】`**
  - `Merge.yaml`：开启 `tcp-concurrent: true`、`unified-delay: true`、`find-process-mode: strict`、`store-selected: true`、`store-fake-ip: true`。
  - `dns_config.yaml`：`listen: 127.0.0.1:1053`、`enhanced-mode: fake-ip`、`ipv6: true`、`respect-rules: true`、`cache-algorithm: arc`；国外域名走 Cloudflare/Google DoH，国内（`geosite:cn,private`）与 `proxy-server-nameserver`/`direct-nameserver` 走阿里/腾讯 DoH，保留常见局域网/QQ/微信/Windows 连通性检测 `fake-ip-filter`。
  - `config.tun.example.yaml`：Windows / macOS 均推荐开启 **Service Mode + TUN**，`stack: mixed`、`auto-route: true`、`strict-route: false`、`dns-hijack: [any:53]`，`allow-lan: false`，并关闭冗余系统代理开关。

---

## 8. Shadowrocket（小火箭）的配置需求与分流原则

### 8.1 核心分流架构（白名单代理 + 被墙清单 + `FINAL,DIRECT`）
- **`【用户明确要求】`** + **`【当前代码实际行为】`**（[`shadowrocket/MyRule.conf`](../shadowrocket/MyRule.conf)）：
  - **彻底零策略组**：配置文件中不包含任何 `[Proxy Group]`，所有需要代理的规则全部指向 `PROXY`（即用户在小火箭首页直接点选的那一个节点）。
  - **顶部基础规则**：
    - `DOMAIN-SUFFIX,push.apple.com,DIRECT`（置顶苹果 APNs 推送直连，跳过后续规则集）；
    - `github.com` / `githubusercontent.com` / `githubassets.com` / `jsdelivr.net` → `PROXY`（确保「配置」模式下点「更新配置」与拉取规则集全部直走代理，不再报网络错误）；
    - `blackmatrix7` `Lan.list` → `DIRECT`。
  - **显式白名单海外应用（全部走 `PROXY`）**：
    1. AI 软件：`openai.com`、`chatgpt.com`、`claude.ai`、`anthropic.com`、`gemini.google.com`、`aistudio.google.com`、`x.ai`、`perplexity.ai`、`poe.com`、`cursor.com`、`cursor.sh`、`meta.ai`、`muse.ai`、`ai.meta.com`、`challenges.cloudflare.com`，以及 `blackmatrix7` 的 OpenAI / Claude / Anthropic / Gemini 规则集；
    2. X / Twitter（域名 + 规则集）；
    3. Telegram（域名 + 规则集）；
    4. Instagram & WhatsApp（规则集 + Meta 登录与媒体 CDN：`fbcdn.net`、`fbsbx.com`、`facebook.com`、`fb.com`、`fb.me`、`meta.com`、`cdninstagram.com`）；
    5. 影音流媒体（YouTube / Netflix / Disney+ / Twitch 域名 + YouTube/Netflix 规则集）；
    6. Google 全家桶与 Gmail（域名 + Google 规则集）；
  - **通用被墙网站兜底**：`Loyalsoldier/surge-rules` 的 `gfw.txt` → `PROXY`（**`【历史测试验证结果】`** 曾实测共约 4487 条，国内银行/炒股/微信命中 0 条；`apple.com` / `push.apple.com` 命中 0 条）。
  - **最终兜底**：**`FINAL,DIRECT`**（一切未命中上述规则的国内 App、银行、炒股、微信、校园内网与未墙网站 100% 强制国内直连）。

### 8.2 `[General]` 底层参数与推荐 App 设置
- **`【当前代码实际行为】`**：
  - `bypass-system = true`；
  - `skip-proxy` 包含局域网段、`*.crashlytics.com`、Apple Siri 相关域以及 `captive.apple.com, push.apple.com, *.push.apple.com`；
  - `always-real-ip = localhost, *.local, captive.apple.com, push.apple.com, *.push.apple.com`；
  - `tun-excluded-routes` 仅排除局域网与保留地址（未排除 `17.0.0.0/8`）；
  - `dns-server` 使用腾讯/阿里 DoH + `223.5.5.5` / `119.29.29.29`，`fallback-dns-server = system`，`ipv6 = true`，`prefer-ipv6 = false`，`dns-direct-system = false`，`private-ip-answer = true`。
- **`【用户明确要求】`** + **`【AI 自己的推测与建议】`** 客户端推荐设置：首页「全局路由」保持 **`配置`**；开启「设置 → 订阅 → **通过代理更新**」；延迟测试方法 `CONNECT`；开启 `UDP 转发`；关闭 `按需求连接`。

---

## 9. 手机和电脑刻意保留的行为差异

以下差异为刻意设计，**后续维护切勿强行“拉齐”破坏任一端体验**：

| 维度 | 电脑端（Clash Verge Rev） | 手机端（Shadowrocket） | 刻意保留差异的原因 | 来源分类 |
| :--- | :--- | :--- | :--- | :--- |
| **兜底策略方向** | **黑名单兜底**（国内直连规则 + `GEOIP,CN,DIRECT` + `MATCH,🚀 节点选择`） | **白名单 + GFWList 兜底**（海外应用 + `gfw.txt` 走 `PROXY` + **`FINAL,DIRECT`**） | 手机端装有大量国内银行、炒股、微信与本地敏感 App，用户明确要求手机端必须从架构上保证国内软件绝不误走代理；电脑端需要广泛访问各类海外开发文档与冷门海外网站，`MATCH` 代理更省心。 | `【用户明确要求】` + `【当前代码实际行为】` |
| **策略组结构** | 自建单机保留 1 个手选主组 `🚀 节点选择` + 1 个后台 `⚡ 自动测速`（多地区自动展开地区组） | **0 个 `[Proxy Group]`**，全部走首页单节点 `PROXY` | 小火箭交互天生以首页单节点直选为主，加策略组反而怪异冗余；Clash Verge Rev 需通过 `Script.js` 挂主控组并给用户保留 `⚡ 自动测速` 备选。 | `【用户明确要求】` + `【当前代码实际行为】` |
| **大文件下载与广告/QUIC 规则** | 包含广告拦截（`reject`）、Apple/Win/Steam 下载 CDN 直连、YouTube UDP 443 拦截 | 未包含 `reject` 广告集与 YouTube QUIC 拦截规则（App Store/系统更新靠 `FINAL,DIRECT` 天然直连） | 手机端追求规则极致轻快、防误杀国内 App 内嵌内容与低内存占用（iOS NetworkExtension 内存上限严格）。 | `【当前代码实际行为】` + `【AI 自己的推测与建议】` |
| **订阅自动命名机制** | 依赖 HTTP 响应头 `Content-Disposition: attachment;filename*=UTF-8''...` 与 `Profile-Title: base64:...` | 依赖 HTTP 响应头 + **在 Base64 正文首行动态注入 `REMARKS=🇸🇬 Oracle`** | 实测发现 Clash Verge Rev 与小火箭解析订阅名称的机制不同，且 Clash 刷新已有卡片不会覆盖旧标题，小火箭需靠 `REMARKS=` 自动刷新分组名。 | `【历史测试验证结果】` + `【当前代码实际行为】` |

---

## 10. 用户对网速、延迟、稳定性、安全性、隐私性的要求

- **网速与延迟**：
  - **`【用户明确要求】`** 家里千兆宽带是最高频且对网速要求最高的场景（希望充分发挥高带宽看视频/下载），但同时要在校园网与 5G 下不卡顿丢包；
  - **`【用户明确要求】`** 非常关注 Telegram 视频加载慢、晚高峰速度平淡等问题，希望用节点名称清晰指示不同网络该点哪个节点（在家千兆点 `🇸🇬 Hy2-家宽极速`，校园网/日常点 `🇸🇬 Reality-日常稳定`，出门 5G 点 `🇸🇬 Hy2-自适应`）。
- **稳定性**：
  - **`【用户明确要求】`** 非常重视**长期稳定使用与防账号风控**（担心 AI / Twitter 频繁跳 IP 被封号；担心甲骨文 30 天闲置回收；担心超 10TB 免费流量被反薅扣费）；
  - **`【用户明确要求】`** 极度反感在 `sb` 菜单内做常规维护或更新时把当前 FinalShell SSH 连接踢断；
  - **`【用户明确要求】`** 希望服务挂了、流量快超了、IP 变了或证书续签失败能通过 Telegram 自动提醒，平时正常运行零打扰。
- **安全性与隐私性**：
  - **`【用户明确要求】`** 公开 GitHub 仓库必须 **100% 脱敏，严禁泄露任何个人 IP、域名、Token、密钥、订阅链接**；
  - **`【用户明确要求】`** 希望尽量消除明文/自签风险（已升级真 TLS 证书严验签 + HTTPS 订阅 + 目录 `0700`/文件 `0600` + `vps-sub` 沙盒加固 + `fail2ban` + 服务端 DoH + 拦截 BT 防 DMCA + 双层私网拦截 + 本机 DNS 仅监听 `127.0.0.1`）；
  - **`【用户明确要求】`** 手机银行/炒股/微信等敏感隐私流量绝不经由境外节点转发。

---

## 11. 曾经出现过的故障、错误及最终处理结果

以下全部记录均来自 **`【历史测试验证结果】`**：

| # | 故障现象 | 根因定位 | 最终处理结果 |
| :--- | :--- | :--- | :--- |
| 1 | Windows Clash Verge Rev 体验不如 macOS、TUN 异常 | 原 `config.yaml` 中存在无效参数 `tun.stack: mips`，且系统代理与 TUN 并存 | 修正为 `tun.stack: mixed`，开启 Service Mode + TUN 与 DNS 覆写，关闭冗余系统代理。 |
| 2 | 电脑端停止 `clash-verge.exe` 时操作中断 | 停掉代理进程瞬间导致本机外网/工具连接断开 | 后续规范化：停/启客户端放同一自动化脚本内最小化断网窗口。 |
| 3 | 删除旧订阅后 `Script.js` 被清空/重置 | Clash Verge Rev 删除绑定了 `script: Script` 的旧订阅时，会连带清除或重置脚本文件 | 写入交接注意事项；**注意：经 2026-12-13 核查，当前家用 Windows 电脑在 2026-12-06/07 重导订阅后再次触发了此问题（见第 19 节）**。 |
| 4 | iPhone 小火箭原始规则几乎无效 | 原来仅挂了 2 条规则的 `AppleNews.list`，第二条链接已 404 失效 | 编写定制版 `shadowrocket/MyRule.conf` 并托管至 GitHub Raw。 |
| 5 | 小火箭下载/更新远程配置报 TLS 错误 / 网络错误 | 「配置」模式下 `raw.githubusercontent.com` / `jsdelivr.net` 落入 `FINAL,DIRECT` 遭墙阻断 | 在 `MyRule.conf` 顶部置顶 GitHub 与 jsDelivr 走 `PROXY`，并指引开启小火箭「通过代理更新」。 |
| 6 | FinalShell 执行 `sb` 调优或升级后直接“连接断开” | ① SSH 流量走了代理，内核重启即断连；② 未变动配置也强行重启 `sing-box` | ① `Script.js` 自动直连 VPS 纯 IP；② `vps.sh` 对比 `config.json` SHA-256，无变化跳过重载，有变化用 `SIGHUP` 热重载。 |
| 7 | `sing-box` 1.13/1.14 新内核启动报错 | 缺少 `route.default_domain_resolver` 字段 | `v2.5.1` 补全该字段并增加原子 `sing-box check` 预校验。 |
| 8 | `sb → 8` 自更新拉取不到刚推送的最新代码 | `raw.githubusercontent.com` 存在数分钟 CDN 缓存 | `v2.5.2` 改由 `commits/main.atom` 提取最新 commit SHA 穿透缓存拉取。 |
| 9 | `AnyTLS` 节点在 Windows 与小火箭均报连接失败 / `EOF` / `timeout`；Clash 刷新订阅报 `fail to fetch`（多层叠加故障） | ① `sub_server.py` 主线程做 TLS 握手被公网扫描器半开连接卡死；② 主力域名同时有 `A` 和 `AAAA`，客户端优先走运营商不稳定的 IPv6 触发 `EOF`；③ `Script.js` 误把域名也加入直连导致订阅强走直连；④ 最初绑定的免费域名后缀已被国内防火墙加入 TCP SNI 阻断黑名单 | ① `v2.7.2` 将 TLS 握手移入子线程 + 8s 超时 + 双栈监听；② `v2.7.1` 主力 4 节点锁定 IPv4 + 真域名 SNI 严验签，AnyTLS 设 `tfo: false` & `min-idle-session: 0`，并在 CF 删除主力域名 `AAAA` 记录（保留 IPv6 节点直连 IPv6）；③ `Script.js` 仅直连纯 IP；④ 切换至用户另一干净域名并重新签发 ECC-256 真证书，全部恢复秒通。 |
| 10 | `acme.sh` 签发真证书后 `reloadcmd` 踢断 SSH，导致保存 `TLS_DOMAIN` 未执行完 | 重载 `sing-box` 时断开了当时的会话 | 手动补写 `TLS_DOMAIN` 并重载后解决。 |
| 11 | iPhone 打开 Meta Muse AI 提示“网络代理不对” | 原规则未包含 `meta.ai` / `muse.ai` / `ai.meta.com`，落入 `FINAL,DIRECT` | 补入 `MyRule.conf` 与 `Script.js` 后正常对话。 |
| 12 | `vps.sh` 新机安装/自更新在 `set -u` 下报 `tmpdir: unbound variable` | `install_sing_box` 与 `do_self_update` 使用 `trap 'rm -rf "${tmpdir}"' RETURN` 在函数返回后作用域异常 | `v2.9.0` 彻底移除 `RETURN` trap，改为显式清理（已通过测试复现并验证修复）。 |
| 13 | 配置 Telegram 告警时拿不到 Chat ID 及 `getUpdates` 报 `404 Not Found` | 第三方 `@userinfobot` 已改名为 `UnisGuardBot` 不再返回 ID；随后拼错官方 URL 路径 | 改用用户自建 Bot 的官方 `https://api.telegram.org/bot<TOKEN>/getUpdates` 成功拿回 Chat ID，并验证推送消息带机器标识送达。 |
| 14 | Clash Verge Rev 订阅卡片显示 `remote file`、小火箭分组名未自动变 `🇸🇬 Oracle` | 双参数 `Content-Disposition` 触发 Clash 降级；小火箭需靠 Base64 正文首行 `REMARKS=` 识别分组名 | `v2.10.1` 修正为单一 RFC 5987 头 + `Profile-Title` + 动态注入 `REMARKS=`；用户重导后 Clash 端恢复正常（见第 19 节关于后续再次出现 `remote file` 截图的说明）。 |
| 15 | iPhone 后台/锁屏收不到 Meta Muse AI 推送通知（2026-12-13） | 经对照测试（微信通知正常、全局代理收不到、彻底关闭小火箭仍收不到），**已 100% 排除代理与小火箭规则原因** | **尚未确认解决**（见第 14 节）。 |

---

## 12. 曾经尝试过但效果不好的方案

1. **手动运行本地测速选优脚本**（`v2.3` 曾引入）：**`【历史测试验证结果】`** + **`【用户明确要求】`** 体验繁琐，用户不可能每次使用前先运行脚本，最终在 `v2.4` 移除。
2. **用 VPS 自身国际出口测速值（`~1208 Mbps`）自动计算客户端 Hy2 Brutal 带宽**（`v2.4` 曾采用）：**`【历史测试验证结果】`** 原理性缺陷——Brutal 应按本地客户端接收能力设定，按 VPS 出口硬推 `300M` 会导致校园网/5G 严重丢包并诱发运营商 UDP 限速；已在 `v2.9.0`/`v2.10.0` 彻底改为默认自适应 BBR + 独立 `Hy2-家宽极速` 节点。
3. **单机多套娃策略组解耦**（`v2.5` ~ `v2.9.0` 曾采用，含 `🤖 AI 专用` / `🎬 极速流媒体` / `🛡️ 稳定防跳IP` / `🎯 全球直连` 及小火箭 6 策略组）：**`【历史测试验证结果】`** + **`【用户明确要求】`** 用户实测认为单机同 IP 下完全鸡肋、切换别扭，已在 `v2.10.0` 彻底推翻精简。
4. **使用 `cdn.jsdelivr.net` 拉取 Clash / 小火箭规则集**（早期版本）：**`【历史测试验证结果】`** 国内网络波动大、偶发拉取失败；已在 `v2.9.0` 统一改为经代理拉取 GitHub 官方源。
5. **给主力节点绑定双栈域名（`A + AAAA`）并让 `Script.js` 自动直连域名**（`v2.6` ~ `v2.7.0`）：**`【历史测试验证结果】`** 触发运营商 IPv6 线路 EOF 与国内 SNI 阻断导致 AnyTLS 断流及订阅 `fail to fetch`；已在 `v2.7.1` ~ `v2.7.2` 修正。
6. **使用第一个免费后缀域名作主力 TLS 证书域名**：**`【历史测试验证结果】`** 经 `openssl` 实测该免费后缀已被国内 TCP SNI 阻断，更换为现用主力域名后彻底恢复。

---

## 13. 当前已经验证有效的功能和配置

以下条目均属于 **`【历史测试验证结果】`**（注：仓库最新提交已到 `v2.10.2` + `110b07b`，部分最新提交在实机上的部署同步状态见第 19 节）：

1. **新加坡 Oracle ARM64 VPS 基础服务稳定运行**：4 协议（Reality / Hy2 / TUIC / AnyTLS）+ 2 条 IPv6 专线节点均可连通；ChatGPT / Gemini 原生直出干净（无需开 WARP）；月流量统计 `vnstat` + 手动校准 + 客户端 `Subscription-Userinfo` 进度条显示已实测生效（Clash 卡片已实测显示约 `24.6GB / 10.0TB` 与 `2027-01-01`）。
2. **主力真 TLS 证书与原生 HTTPS 订阅**：Let's Encrypt ECC-256 证书签发成功（有效期至 `2027-03-05`），已接入 `acme.sh` 自动续签，所有主力节点取消 `skip-cert-verify`。
3. **Telegram 机器人告警通道**：用户已成功创建个人 Bot、拿到 Chat ID 并绑定到 VPS，实测收到带机器标识的测试推送消息。
4. **Cloudflare 控制台侧 CDN 复活甲前置配置**：已实测新建橙云 `A` 记录 `<CDN_DOMAIN> -> <VPS_IPV4>`（原灰云主力记录完好未动），SSL/TLS 为 `Full`、WebSockets 为 `ON`，经 Google DoH 实测已解析至 Cloudflare 边缘 IP。
5. **本地与仓库代码自动化静态校验**：
   - `vps/vps.sh` 通过 `bash -n`、内嵌 Python `py_compile` 及多组 `SubHandler` 单元测试；
   - `clash-verge/Script.js` 与 `dns_config.yaml` 历史通过 `verge-mihomo.exe -t` 配置校验；
   - `shadowrocket/MyRule.conf` 校验无全角逗号、远端 `gfw.txt` 实测无国内敏感金融/微信/苹果推送误伤；
   - 全仓库敏感信息正则扫描 `secret_hits=0`。
6. **小火箭国内直连与白名单体验**：实测开启小火箭锁屏时，微信及其他常见 App 推送与国内直连均正常；Meta Muse AI 打开与前台对话正常；远程更新配置在开启「通过代理更新」+ 顶部规则补全后正常。

---

## 14. 尚未解决的问题和已知不足

### 14.1 尚未解决的问题
1. **iPhone 端 Meta Muse AI 后台/锁屏收不到推送通知**（2026-12-13 发生，状态：**未闭环**）
   - **`【历史测试验证结果】`** 已在 `MyRule.conf` 完成 `push.apple.com` 置顶直连 + `skip-proxy` + `always-real-ip` 优化并刷新；随后对照测试确认：微信/其他 App 锁屏推送正常，但 Muse 在「配置模式（Reality TCP）」「全局代理模式」及「彻底关闭小火箭」三种状态下均未收到通知。
   - **`【AI 自己的推测与建议】`** 高度怀疑系首次打开 Muse 时因 `muse.ai` 未走代理报错，导致初始 APNs Device Token 未能上传至 Meta 服务端，或 Muse iOS 新版自身存在推送 Bug。已建议用户保持代理开启后**卸载重装 Muse** 重新注册推送权限，用户尚未反馈该操作结果。
2. **VPS 端升级 `v2.10.2` 与开启 CDN 复活甲尚未完成验收**
   - **`【历史测试验证结果】`** 截至 2026-12-06 晚用户明确表示“FinalShell 还没更新，配好后一次性更新”；截至 2026-12-13 未见用户反馈已在 FinalShell 执行 `sb → 8` 升级至 `v2.10.2` 及执行 `sb → 11 → 4` 开启 CDN 复活甲。
   - **`【AI 自己的推测与建议】`** 开启 CDN 复活甲后若测速 `timeout`，最常见原因是甲骨文云控制台安全列表（Security List）尚未手动放行入站 `TCP 2053` 端口。
3. **2026-12-11 用户截图显示 Clash Verge Rev 卡片名再次呈现 `remote file`**
   - **`【历史测试验证结果】`** 用户于 2026-12-11 发送了一张 Clash 卡片显示 `remote file`（`24.6GB / 10.0TB`、`2027-01-01`）的截图，但未文字说明背景，具体是未升级 `v2.10.1+`、仅点击刷新未重导，还是存在新的 `Content-Disposition` 兼容问题，目前 **`未知`**。
4. **另外两台电脑（学校 Windows + MacBook）尚未同步最新配置**
   - **`【历史测试验证结果】`** 仅在家用 Windows 上做过同步配置（且家用 Windows 目前出现 `Script.js` 被重置的问题，见第 19 节）；学校 Windows 与 MacBook 的同步状态为**未完成**。
5. **备用 VPS 尚未采购**
   - **`【用户明确要求】`** 仍在观望低价高性价比美西/日本备用机（暂未下单）。

### 14.2 已知不足与代码/文档小瑕疵
1. **仓库内版本号与文档轻微滞后（`【当前代码实际行为】`）**：
   - `vps/vps.sh` 第 3 行注释仍写 `v2.10.0`，而第 10 行实际 `SCRIPT_VERSION="v2.10.2"`；
   - `README.md` 第 29、43 行仍标 `v2.10.0`；
   - `docs/AGENT_HANDOFF.md` 仍停留在 `2026-12-06` / `v2.10.0`，且第 25 行仍残留早期 `SG-Reality` / `cdn.jsdelivr.net` 描述。
2. **无法做到“每次切网自动测真实下载带宽并选出最快节点”**：
   - **`【AI 自己的推测与建议】`** 受限于 Clash / 小火箭原生机制，客户端内置 `url-test` 仅测 HTTP 204 握手延迟，无法自动执行大文件吞吐测速（且自动跑带宽测速会严重消耗流量并触发运营商限速），目前只能靠清晰节点命名（家宽/校园/5G 场景名）由用户一眼手选。
3. **`shadowrocket/MyRule.conf` 中 `tun-excluded-routes` 未排除 `17.0.0.0/8`**：
   - **`【当前代码实际行为】`** 目前保持标准局域网排除；**`【AI 自己的推测与建议】`** 鉴于微信等其他 App 锁屏推送正常，当前不应盲目把 `17.0.0.0/8` 加进去，否则未来若在校园网遭遇 5223 阻断将无法通过改规则走代理挽救。

---

## 15. 用户明确要求绝对不能改变的内容（项目红线）

以下红线全部源自 **`【用户明确要求】`**，后续任何 AI 接手维护**必须无条件遵守**：

1. **公开仓库绝对零泄密**：`ELENAOO/proxy-suite` 是公开仓库，**严禁**提交真实服务器 IPv4/IPv6、真实域名、Cloudflare API Token、Telegram Bot Token / Chat ID、UUID、密码、私钥、SSH 端口、完整订阅 URL 或客户端本地 `profiles.yaml` / `verge.yaml` / `clash-verge.yaml`。
2. **禁止擅自删除、篡改或重写用户现有客户端订阅 URL 与节点内容**：操作任意电脑的 Clash Verge Rev 前必须先做 `.bak` 备份，且绝不能擅自删改用户的订阅条目。
3. **手机端（Shadowrocket）国内直连底线不可动摇**：`shadowrocket/MyRule.conf` 必须保持 **`FINAL,DIRECT`** 架构，确保银行、炒股、微信及所有国内软件 100% 强制国内直连；新增海外软件只能追加在 `FINAL,DIRECT` 之前。
4. **严禁恢复多层套娃策略组**：自建单机场景下，Clash Verge Rev 必须维持极简单主控分组（`🚀 节点选择`），小火箭必须维持**零 `[Proxy Group]`**（首页单节点直选 `PROXY`），不得擅自塞回 `AI 专用` / `极速流媒体` / `全球直连` 等冗余分组。
5. **保持国旗 Emoji 节点命名与「国旗 + 运营商」订阅命名**：不得改回冗长的 `SG-` 字母前缀或 `SG-VPS` 命名。
6. **保留 `Hy2-家宽极速`（Brutal 80/300M）与 `Hy2-自适应`（BBR）同端口双模式共存**：满足家里千兆高吞吐与校园网/5G 不丢包双需求。
7. **VPS 快捷命令保持为 `sb`**：不得改回旧的 `vps` 或复杂命令名。
8. **保留 `Subscription-Userinfo` 流量进度条（含手动校准与 `expire` 下次重置日）**。
9. **尊重用户手动关闭 `vps-sub` 订阅服务的状态**：脚本升级或证书续签绝不能擅自重启已被用户关闭的订阅服务。
10. **告警推送必须带自定义机器标识**，且正常运行时零打扰。
11. **未经用户确认禁止擅自改动架构、加回已否决的功能（如一键备份迁移、SOCKS5 链式代理、Nginx 反代）或直接推送/改服务器**；新需求应先列出清晰清单获用户确认后再动手。

---

## 16. 软件版本、系统版本及兼容性注意事项

### 16.1 已核实的软硬件版本清单
| 组件 / 设备 | 已核实版本 | 信息来源 |
| :--- | :--- | :--- |
| VPS 操作系统 | `Ubuntu 24.04.5 LTS` (`aarch64` / ARM64) | `【历史测试验证结果】` |
| VPS Linux 内核 | `6.17.0-1014-oracle` → 升级后 `7.0.0-1017-oracle` | `【历史测试验证结果】` |
| VPS 代理内核 `sing-box` | 历史曾见 `1.10.7`、`1.12.0`、`1.14.0`（脚本拉取最新稳定版，目前实际运行确切小版本 **`未知`**） | `【历史测试验证结果】` / `【当前代码实际行为】` |
| VPS 管理脚本 `vps/vps.sh` | 仓库最新版 `v2.10.2`（VPS 实机运行版本推测仍为 `v2.10.1` 或更早，确切值 **`未知`**） | `【当前代码实际行为】` / `【历史测试验证结果】` |
| 家用 Windows 操作系统 | `Microsoft Windows 11 专业版` `10.0.26300` (64 位) | `【历史测试验证结果】` |
| 家用 Windows Clash Verge Rev | `2.5.10`（内置内核 `Mihomo Meta v1.19.33 windows amd64 with go1.26.10`，编译标签 `with_gvisor`） | `【历史测试验证结果】` |
| 学校 Windows / MacBook / iPhone OS 及客户端版本 | **`未知`** | — |

### 16.2 关键兼容性注意事项（踩坑提炼）
1. **`sing-box` 1.12+ / 1.13+ / 1.14+ 配置语法**：
   - **`【当前代码实际行为】`** 必须保留 `route.default_domain_resolver`；`rules` 使用新版 `action` 语法（`sniff` / `reject` / `resolve` / `route`）；WARP 使用新版 `endpoints` (`type: wireguard`) 而非已废弃的 outbound wireguard；更新内核前必跑 `new_bin check -c config.json`。
2. **甲骨文 Ubuntu ARM64 系统限制**：
   - **`【当前代码实际行为】`** 绝不随意替换甲骨文原厂内核（仅通过 `/etc/sysctl.d/99-vps-bbr.conf` 调优 BBR + fq + BDP）；
   - 防火墙默认带 `REJECT` 兜底规则，放行端口必须用 `iptables_allow_before_reject` 插在 `REJECT`/`DROP` 之前；且**云商控制台安全列表（Security List）与系统 iptables 相互独立**，新开端口（如 CDN `2053`）必须两头同时放行。
3. **systemd 沙盒与 `ip route` 兼容**：
   - **`【当前代码实际行为】`** `vps-sub.service` 开启 `RestrictAddressFamilies` 时**必须包含 `AF_NETLINK`**，否则 `sub_server.py` 调用 `ip route show default` 获取默认网卡会失败导致流量统计归零。
4. **Clash Verge Rev / Mihomo 兼容性**：
   - **`【历史测试验证结果】`** Windows TUN 栈必须是 `mixed` 或 `gvisor`（`mips` 无效）；
   - **`【当前代码实际行为】`** `clash.yaml` 中 `uuid`、`password`、`public-key`、`short-id`、`server`、`sni` 等必须全部加双引号，防止纯数字或科学计数法格式被 YAML 解析为数值导致加载崩溃；
   - **`【历史测试验证结果】`** `Content-Disposition` 须用单一 RFC 5987 格式 `attachment;filename*=UTF-8''...` + `Profile-Title: base64:...`，双参数会触发部分版本降级为 `remote file`；
   - **`【历史测试验证结果】`** 删除旧订阅极易连带删除或重置 `profiles/Script.js` 及 per-profile 脚本绑定（详见第 19 节）。
5. **Shadowrocket（iOS）兼容性**：
   - **`【当前代码实际行为】`** 规则文件严禁出现中文全角逗号 `，`；刷新订阅自动更新分组名需在 Base64 正文首行写入 `REMARKS=<订阅名>`；支持 AnyTLS（需新版小火箭）与 Hysteria2 端口跳跃（`&mport=`）及带宽参数（`&upmbps=&downmbps=`）。
6. **PowerShell / Bash 跨平台开发注意**：
   - **`【当前代码实际行为】`** 本机开发环境为 Windows PowerShell 5.1（不支持 `&&` 链式语法），`vps/vps.sh` 为 Linux Bash 脚本（`set -euo pipefail`，必须保持 LF 换行，禁止写入 CRLF，严禁在函数内对局部变量使用 `trap ... RETURN`）。

---

## 17. 每个文件的职责及相互关系

### 17.1 仓库文件清单与职责（`【当前代码实际行为】`）

| 文件路径 | 核心职责 | 与其他文件的关系 |
| :--- | :--- | :--- |
| [`vps/vps.sh`](../vps/vps.sh) | 整套项目的 VPS 服务端全栈管理脚本（2868 行，`v2.10.2`）。负责安装/升级 `sing-box`、内核 BDP 调优、防火墙与端口跳跃管理、生成 `/etc/vps-proxy/config.json` / `clash.yaml` / `links.txt` / `sub.txt`、部署并沙盒化 `sub_server.py`、Cloudflare DNS-01 证书申请、CDN 复活甲、WARP 解锁、`vnstat` 月流量统计校准与四合一静默巡检告警。 | **所有客户端的源头**：生成下发给 Clash Verge Rev 的 `clash.yaml`（命名规则需与 `Script.js` 的单机正则严格对齐）和下发给小火箭的 `sub.txt`（附带 `REMARKS=`）；脚本自带的 `sb → 8` 直接从本仓库 `main` 分支拉取自身。 |
| [`clash-verge/Script.js`](../clash-verge/Script.js) | Clash Verge Rev 全局扩展分流脚本（219 行）。在客户端加载 VPS 订阅的 `clash.yaml` 之后动态重写 `proxy-groups`、`rule-providers`、`rules`、`sniffer` 与节点指纹。 | **强耦合 `vps/vps.sh` 的节点命名规范**：`selfHostedRegex` 依赖 `国旗Emoji + Reality/Hy2/TUIC/AnyTLS/CDN` 判断单机模式；`excludeFromAutoRegex` 依赖 `/CDN\|复活\|家宽极速/i` 将特定节点移出 `⚡ 自动测速` 池。 |
| [`clash-verge/Merge.yaml`](../clash-verge/Merge.yaml) | Clash Verge Rev 全局 Merge 模板（7 行）。注入 `tcp-concurrent`、`unified-delay`、`find-process-mode: strict`、`store-selected`、`store-fake-ip`。 | 与 `Script.js`、`dns_config.yaml` 共同作用于 Clash Verge Rev 运行时配置。 |
| [`clash-verge/dns_config.yaml`](../clash-verge/dns_config.yaml) | Clash Verge Rev DNS 覆写模板（53 行）。定义仅绑定 `127.0.0.1:1053` 的 Fake-IP + 国内外分流 DoH 配置。 | 需在 Clash Verge Rev 客户端开启 `enable_dns_settings: true`（DNS 覆写）生效，覆盖订阅默认 DNS。 |
| [`clash-verge/config.tun.example.yaml`](../clash-verge/config.tun.example.yaml) | Clash Verge Rev 核心参数与 TUN（`stack: mixed`、`strict-route: false`）参考样板（20 行）。 | 纯参考文档，供新电脑核对客户端基础设置使用，不直接覆盖运行配置。 |
| [`shadowrocket/MyRule.conf`](../shadowrocket/MyRule.conf) | iPhone 小火箭远程分流规则配置（87 行）。包含 `[General]`（含 `skip-proxy` / `always-real-ip` / DoH）与 `[Rule]`（零策略组，白名单 + `gfw.txt` + `FINAL,DIRECT`）。 | 由用户 iPhone 小火箭通过 GitHub Raw 直链直接远程订阅更新，与 VPS 下发的 `sub.txt` 节点列表配合工作。 |
| [`README.md`](../README.md) | 公开仓库主页文档：置顶 VPS 一键安装/升级命令、目录说明、架构总览及 Windows/macOS 客户端安全同步命令。 | 面向用户与跨设备 AI 的总入口文档（当前版本号文字轻微滞后于 `vps.sh` 的 `v2.10.2`）。 |
| [`docs/AGENT_HANDOFF.md`](AGENT_HANDOFF.md) | 原有的简明跨设备接力开发交接文档（44 行，停留在 2026-12-06 / `v2.10.0` 状态）。 | 保留作为轻量速览；本文档 `PROJECT_REQUIREMENTS.md` 为完整深度需求档案。 |
| [`docs/PROJECT_REQUIREMENTS.md`](PROJECT_REQUIREMENTS.md) | 本文档。完整项目需求、决策历史、排错档案、差异清单与开发红线。 | 供新接手 AI 全面承接项目的权威需求参考。 |
| [`.gitignore`](../.gitignore) | 忽略所有 `.bak`、`.log`、`.env`、`.pem`、`.key`、`env`、`config.json`、`clash.yaml`、`profiles.yaml`、`verge.yaml` 等本地及敏感文件。 | 防止本地测试或客户端文件误提交导致密钥泄漏的最后一道防线。 |

### 17.2 数据与控制流关系图
```text
GitHub 公开仓库 (ELENAOO/proxy-suite)
 ├── vps/vps.sh ──(sb -> 8 无缓存拉取)──▶ 新加坡 Oracle VPS (/usr/local/bin/sb)
 │                                         ├── /etc/vps-proxy/config.json ──▶ vps-sing-box.service (4协议+IPv6+可选CDN)
 │                                         ├── /etc/vps-proxy/clash.yaml ───┐
 │                                         └── /etc/vps-proxy/links.txt  ───┼──▶ vps-sub.service (HTTPS 沙盒自适应订阅)
 │                                                                          │      ├──(Clash UA + Profile-Title)──▶ Win/Mac Clash Verge Rev
 │                                                                          │      └──(Base64 + REMARKS=)──────────▶ iPhone Shadowrocket
 ├── clash-verge/{Script.js, Merge.yaml, dns_config.yaml} ──(安全同步命令)──▶ Win/Mac Clash Verge Rev 本地配置目录
 └── shadowrocket/MyRule.conf ──(GitHub Raw 远程配置订阅)───────────────────▶ iPhone Shadowrocket
```

---

## 18. 后续 AI 修改项目必须遵守的开发规范

1. **沟通语言与风格**：
   - **`【用户明确要求】`**（含用户全局规则）：所有面向用户的回复、说明、分析与汇报必须使用自然流畅的**简体中文**；代码、命令、路径、URL、原文报错保留原始格式；解释技术原理尽量用大白话和类比，不堆砌生涩术语。
2. **先确认方案、再动手修改**：
   - **`【用户明确要求】`** 凡涉及新增功能、改变默认策略、调整分流行为或大改脚本，必须先列出清晰修改清单说明利弊，获得用户明确确认后再修改代码或推送。
3. **严守零泄密铁线（每次 `git push` 前必检）**：
   - **`【用户明确要求】`** 推送前必须执行敏感词/正则扫描，确认仓库内无真实 IP、真实域名、API Token、Bot Token、UUID、密码、私钥或本地配置文件（`secret_hits=0`）；严禁在 commit message、注释或文档中夹带任何用户真实凭据。
4. **代码质量与推送前必跑校验**：
   - 修改 `vps/vps.sh` 后：必须保持 LF 换行，必跑 `bash -n vps/vps.sh` 以及提取内嵌 Python 代码执行 `py_compile`（必要时跑单元测试验证 HTTP 响应头/YAML/URI 生成）；确保 `set -euo pipefail` 下无未定义变量风险，严禁使用函数级 `trap ... RETURN`；确保 `render_configs` 对节点命名与 `clash-verge/Script.js` 的正则保持同步；
   - 修改 `clash-verge/Script.js` / `Merge.yaml` / `dns_config.yaml` 后：有条件时应使用 `verge-mihomo -t` 校验合成配置，确保单机模式与多地区模式双分支均无报错；
   - 修改 `shadowrocket/MyRule.conf` 后：检查无中文全角逗号 `，`，确认底部维持 `FINAL,DIRECT`；
   - 若同时更新了脚本功能，应同步对齐 `vps/vps.sh` 顶部注释版本、`SCRIPT_VERSION`、`README.md` 与交接文档，避免文档漂移。
5. **操作本机 Clash Verge Rev 规范**：
   - **`【用户明确要求】`** 绝不擅自删除或修改用户现有订阅 URL；修改本地配置前必做 `.bak` 备份；避免长时间终止 `clash-verge.exe` 导致断网；若涉及订阅重建，必须检查 `profiles.yaml` 中 `Script.js` 的关联是否被客户端重置。
6. **避免过度工程（反膨胀原则）**：
   - **`【用户明确要求】`** 本项目定位为**个人 4 设备自用极简代理套件**，不是多租户商业机场平台。任何新建议必须衡量对个人用户的真实收益与维护成本，克制做加法。

---

## 19. 当前 GitHub 仓库与实际部署环境之间已知的差异

以下差异经 2026-12-13 核查确认（**本次未擅自修复任何一项，待用户检查确认后再由后续流程处理**）：

| 部署环境 / 位置 | GitHub 仓库最新状态（commit `110b07b`） | 实际部署环境当前已知状态 | 核实程度 |
| :--- | :--- | :--- | :--- |
| **家用 Windows 电脑（本机）Clash Verge Rev `Script.js`** | 仓库 [`clash-verge/Script.js`](../clash-verge/Script.js) 为完整 219 行 v2.10+ 极简分流脚本（含 1 主分组、大文件直连、Meta Muse、国内直连等） | **`【历史测试验证结果】`** **重要差异（2026-12-13 实测发现）**：本机 `%APPDATA%\io.github.clash-verge-rev.clash-verge-rev\profiles\Script.js`（以及两个 `remote` 订阅绑定的 per-profile 脚本文件）目前为 **96 字节的空默认模板**（`function main(config, profileName) { return config; }`，修改时间 `2026-12-07 19:05` / `2026-12-06 16:00`），推测系 2026-12-06 删除旧订阅重导时触发了 Clash Verge Rev 重置脚本的已知坑！本机 `Merge.yaml` 与 `dns_config.yaml` 则与仓库完全一致。 | **已实机只读核实** |
| **学校/办公室 Windows 电脑（第二台 Windows）** | 最新 `Script.js` / `Merge.yaml` / `dns_config.yaml` | 尚未同步最新仓库配置（仍为旧配置，确切版本 **`未知`**）。 | **历史对话确认未同步** |
| **MacBook** | 最新 `Script.js` / `Merge.yaml` / `dns_config.yaml` | 尚未同步最新仓库配置（确切版本 **`未知`**）。 | **历史对话确认未同步** |
| **新加坡 Oracle VPS 端 `sb` 脚本版本** | 仓库 `vps/vps.sh` 为 **`v2.10.2`**（含四合一静默巡检告警） | 2026-12-06 用户曾确认“FinalShell 还没更新，配好后一次性更新”；截至 2026-12-13 是否已跑 `sb → 8` 升级至 `v2.10.2` **`未知`**。 | **未获实机回显确认** |
| **新加坡 Oracle VPS 端 Cloudflare CDN 复活甲** | `vps.sh` 已支持菜单 `11 → 4` 一键开启；Cloudflare 控制台橙云 `<CDN_DOMAIN>` A 记录已于 2026-12-06 配好并生效 | VPS 端是否已执行 `sb → 11 → 4` 开启以及甲骨文云控制台安全列表是否已放行入站 `TCP 2053` **`未知`**（推测尚未完成）。 | **未获实机回显确认** |
| **iPhone Shadowrocket 规则 `MyRule.conf`** | 仓库最新 commit `110b07b`（含 `push.apple.com` 置顶直连 + `skip-proxy` + `always-real-ip`） | 用户于 2026-12-13 已在小火箭点击更新并测试。 | **用户口头确认已更新** |
| **仓库内部文档文字一致性** | `vps/vps.sh` `SCRIPT_VERSION="v2.10.2"`；`MyRule.conf` 已含 APNs 优化 | `vps.sh` 第 3 行注释、`README.md` 与 `docs/AGENT_HANDOFF.md` 仍部分标注 `v2.10.0` 及旧描述（因本次任务要求不改动任何现有文件而原样保留）。 | **已直接读代码核实** |

---

## 20. 对下一位接手 AI 非常重要的补充信息

1. **接手后的最高优先级检查建议（`【AI 自己的推测与建议】`，需先征得用户同意再操作）**：
   - **第一优先**：协助用户恢复**家用 Windows 电脑**上被 Clash Verge Rev 重置为空模板的 `profiles/Script.js`（及核对 `profiles.yaml` 中当前生效订阅的 `script` 绑定，同时确认用户 2026-12-11 截图里 `remote file` 卡片名的具体状态）；
   - **第二优先**：跟进用户在 FinalShell 执行 `sb → 8`（升级到 `v2.10.2` 启用四合一静默巡检告警）与 `sb → 11 → 4`（开启 Cloudflare CDN 复活甲并按需在甲骨文安全列表放行入站 `TCP 2053`）；
   - **第三优先**：跟进 iPhone 卸载重装 Meta Muse AI 后的推送测试结果；
   - **第四优先**：适时协助将最新客户端配置同步到学校 Windows 与 MacBook，以及在合适时机顺手把 `vps.sh` 顶部注释、`README.md` 和 `AGENT_HANDOFF.md` 的版本号对齐到最新状态。
2. **理解用户的“真正决策模型”（`【AI 自己的推测与建议】`）**：
   - 用户并不是盲目堆功能的极客，而是非常务实的个人重度使用者：他愿意采纳**真正解决痛点且零/低维护成本**的安全与稳定性改进（例如真证书、流量校准、带机器名的 Telegram 静默告警、家宽/自适应双模式 Hy2），但会果断拒绝任何**增加日常操作负担或视觉噪音**的设计（例如手动测速脚本、多层套娃分组、复杂备份流程）。提出任何优化建议时，务必先用生活化语言讲清“对你日常使用到底有什么实际好处、会不会变麻烦”。
3. **关于 `ELENAOO/proxy-suite` 的多机扩展预留（`【当前代码实际行为】`）**：
   - 当前架构已经为未来购入第二台廉价美西/日本备用 VPS 做好了平滑扩展准备：新机只需跑一遍 `README.md` 置顶一键命令即可自动按地区与归属命名（如 `🇺🇸 RackNerd`）、按高延迟自动选 32MB BDP、接入同一个 Telegram Bot 并填不同机器标识；而 Clash 端的 `Script.js` 在检测到 `>= 2` 个地区时会自动从单机极简模式平滑切换为多地区分组模式。
4. **Cloudflare 浏览器操作背景（`【历史测试验证结果】`）**：
   - 用户对 Cloudflare 后台不太熟悉，历史上的 DNS 变更（主力灰云记录切换、删 `AAAA` 记录、新增 CDN 橙云记录）均由用户先在浏览器登录后交由 AI 协助完成。若未来需要操作 Cloudflare，注意切勿给主力直连子域名 `<PRIMARY_DOMAIN>` 开启橙云，且切勿在同一主账号下部署违反服务条款的 Workers 代理项目。
