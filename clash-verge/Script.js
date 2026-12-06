// Clash Verge Rev 全局扩展分流脚本（节点用途解耦 + 校园网UDP自动回退TCP + HTTPS防劫持测速 + 代理拉取GitHub官方规则 + 大文件防偷跑直连 + CDN复活甲智能隔离）
function main(config, profileName) {
  if (!config.proxies || config.proxies.length === 0) return config;

  // 1. 过滤机场订阅中的非节点提示信息，并为 TLS 协议节点统一注入 Chrome 浏览器指纹（兼容 Mihomo v1.19+）
  const infoRegex = /到期|剩余|流量|永久|重要提示|官网|\[国内\]/i;
  const validProxies = config.proxies.filter((p) => p && p.name && !infoRegex.test(p.name));
  for (const p of validProxies) {
    if (["vless", "vmess", "trojan", "anytls"].includes(p.type) && !p["client-fingerprint"]) {
      p["client-fingerprint"] = "chrome";
    }
  }
  const allProxies = validProxies.map((p) => p.name);
  if (allProxies.length === 0) return config;

  // CDN 复活甲兜底节点隔离：平时绝不参与日常自动测速与影音竞速，仅保留在手动列表与防跳IP末尾兜底
  const cdnRegex = /CDN|复活/i;
  const cdnProxies = allProxies.filter((n) => cdnRegex.test(n));
  const nonCdnProxies = allProxies.filter((n) => !cdnRegex.test(n));
  const primaryProxies = nonCdnProxies.length > 0 ? nonCdnProxies : allProxies;

  // 识别单地区纯自建节点订阅 vs 多地区/机场订阅（支持任意 2 位 ISO 地区前缀如 SG/US/JP/CA/DE，命中 >=2 个不同地区自动展开完整地区分组）
  const regionDefs = [
    { name: "🇭🇰 香港节点", regex: /香港|\bHK\b|Hong Kong/i },
    { name: "🇸🇬 新加坡节点", regex: /新加坡|狮城|\bSG\b|Singapore/i },
    { name: "🇯🇵 日本节点", regex: /日本|\bJP\b|Japan/i },
    { name: "🇺🇸 美国节点", regex: /美国|\bUS\b|United States/i },
    { name: "🇹🇼 台湾节点", regex: /台湾|\bTW\b|Taiwan/i },
  ];
  const matchedRegionCount = regionDefs.filter((r) => primaryProxies.some((n) => r.regex.test(n))).length;
  const isMultiRegion = matchedRegionCount >= 2;
  const isOracleOnly =
    !isMultiRegion &&
    allProxies.every(
      (name) =>
        name.includes("甲骨文") ||
        name.includes("instance-") ||
        /^[A-Z]{2}-(Reality|Hy2|TUIC|AnyTLS|CDN)/i.test(name)
    );

  // 严格过滤工具：绝不返回 DIRECT，避免空地区或未知前缀导致 AI/海外流量误直连
  const filterByRegex = (regex, pool = primaryProxies) => pool.filter((name) => regex.test(name));

  const aiMatched = isOracleOnly
    ? primaryProxies
    : filterByRegex(
        /新加坡|狮城|\bSG\b|Singapore|日本|\bJP\b|Japan|美国|\bUS\b|United States|台湾|\bTW\b|Taiwan/i
      );
  const aiPool = aiMatched.length > 0 ? aiMatched : primaryProxies;

  // 节点用途解耦：
  // 1) AI 稳定序列：优先主力 IPv4（避免 IPv4/IPv6 混跳触发 ChatGPT / Claude 风控）-> IPv6 -> 末尾 CDN 复活兜底
  const aiStableOrder = [
    ...aiPool.filter((n) => !/IPv6/i.test(n)),
    ...aiPool.filter((n) => /IPv6/i.test(n)),
    ...cdnProxies,
  ];

  // 2) 影音极速序列：优先大带宽抗丢包的 Hysteria2 / TUIC，并通过「📺 影音自动」(fallback -> ⚡ 自动测速) 实现校园网禁 UDP 时无感自动回退 TCP
  const highBwMedia = primaryProxies.filter((n) => /Hy2|Hysteria|TUIC/i.test(n));
  const hasHighBwMedia = highBwMedia.length > 0;
  const mediaFallbackTail = primaryProxies.filter((n) => !highBwMedia.includes(n));
  const healthUrl = "https://www.gstatic.com/generate_204";

  // 2. 构建策略组
  let proxyGroups;
  if (isOracleOnly) {
    proxyGroups = [
      {
        name: "🚀 节点选择",
        type: "select",
        proxies: ["⚡ 自动测速", "🛡️ 稳定防跳IP", ...allProxies, "DIRECT"],
      },
      {
        name: "🤖 AI 专用",
        type: "select",
        proxies: ["🛡️ 稳定防跳IP", "⚡ 自动测速", ...aiStableOrder],
      },
      {
        name: "📺 影音流媒体",
        type: "select",
        proxies: hasHighBwMedia
          ? ["📺 影音自动", "🎬 极速流媒体", "🚀 节点选择", "⚡ 自动测速", ...highBwMedia, ...mediaFallbackTail]
          : ["⚡ 自动测速", "🚀 节点选择", ...primaryProxies],
      },
      ...(hasHighBwMedia
        ? [
            {
              name: "📺 影音自动",
              type: "fallback",
              url: healthUrl,
              interval: 120,
              lazy: false,
              proxies: ["🎬 极速流媒体", "⚡ 自动测速"],
            },
            {
              name: "🎬 极速流媒体",
              type: "url-test",
              url: healthUrl,
              interval: 120,
              tolerance: 40,
              lazy: false,
              proxies: highBwMedia,
            },
          ]
        : []),
      {
        name: "🛡️ 稳定防跳IP",
        type: "fallback",
        url: healthUrl,
        interval: 120,
        lazy: false,
        proxies: aiStableOrder,
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: healthUrl,
        interval: 120,
        tolerance: 30,
        lazy: false,
        proxies: primaryProxies,
      },
      {
        name: "🎯 全球直连",
        type: "select",
        proxies: ["DIRECT", "🚀 节点选择"],
      },
    ];
  } else {
    // 多地区/第三方机场模式：动态隐藏空地区组，绝不向任何代理组注入 DIRECT
    const activeRegions = regionDefs
      .map((r) => ({ name: r.name, proxies: filterByRegex(r.regex) }))
      .filter((r) => r.proxies.length > 0);
    const activeRegionNames = activeRegions.map((r) => r.name);
    const aiRegionNames = activeRegionNames.filter((n) => !n.includes("香港"));

    proxyGroups = [
      {
        name: "🚀 节点选择",
        type: "select",
        proxies: ["⚡ 自动测速", "🛡️ 稳定防跳IP", "🤖 AI 专用", ...activeRegionNames, ...allProxies],
      },
      {
        name: "🤖 AI 专用",
        type: "select",
        proxies: ["🛡️ 稳定防跳IP", ...aiRegionNames, ...aiStableOrder],
      },
      {
        name: "📺 影音流媒体",
        type: "select",
        proxies: [
          ...(hasHighBwMedia ? ["📺 影音自动", "🎬 极速流媒体"] : []),
          "🚀 节点选择",
          ...activeRegionNames,
        ],
      },
      ...(hasHighBwMedia
        ? [
            {
              name: "📺 影音自动",
              type: "fallback",
              url: healthUrl,
              interval: 120,
              lazy: false,
              proxies: ["🎬 极速流媒体", "⚡ 自动测速"],
            },
            {
              name: "🎬 极速流媒体",
              type: "url-test",
              url: healthUrl,
              interval: 120,
              tolerance: 40,
              lazy: false,
              proxies: highBwMedia,
            },
          ]
        : []),
      {
        name: "🛡️ 稳定防跳IP",
        type: "fallback",
        url: healthUrl,
        interval: 120,
        lazy: false,
        proxies: aiStableOrder,
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: healthUrl,
        interval: 120,
        tolerance: 30,
        lazy: false,
        proxies: primaryProxies,
      },
      ...activeRegions.map((r) => ({
        name: r.name,
        type: "url-test",
        url: healthUrl,
        interval: 300,
        proxies: r.proxies,
      })),
      {
        name: "🎯 全球直连",
        type: "select",
        proxies: ["DIRECT", "🚀 节点选择"],
      },
    ];
  }

  config["proxy-groups"] = proxyGroups;

  // 3. 挂载外部规则集（经代理从 GitHub 官方源稳定拉取，摆脱 jsDelivr 在国内时好时坏，每 24 小时自动更新）
  const ruleProviderCommon = {
    type: "http",
    behavior: "domain",
    interval: 86400,
    proxy: "🚀 节点选择",
  };
  config["rule-providers"] = {
    reject: {
      ...ruleProviderCommon,
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/reject.txt",
      path: "./ruleset/reject.yaml",
    },
    direct: {
      ...ruleProviderCommon,
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/direct.txt",
      path: "./ruleset/direct.yaml",
    },
    private: {
      ...ruleProviderCommon,
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/private.txt",
      path: "./ruleset/private.yaml",
    },
    cncidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/cncidr.txt",
      path: "./ruleset/cncidr.yaml",
    },
    lancidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/lancidr.txt",
      path: "./ruleset/lancidr.yaml",
    },
    ai: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/geosite/classical/category-ai-!cn.yaml",
      path: "./ruleset/ai.yaml",
    },
    youtube: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/geosite/classical/youtube.yaml",
      path: "./ruleset/youtube.yaml",
    },
    netflix: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/geosite/classical/netflix.yaml",
      path: "./ruleset/netflix.yaml",
    },
  };

  // 4. 定义分流优先级（仅对合法纯 IPv4/IPv6 VPS 服务器直连防 SSH 套娃断连，域名不占名额也不强行直连）
  const vpsDirectRules = [];
  const seenIps = new Set();
  const ipv4Re = /^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)$/;
  const ipv6Re = /^[0-9a-fA-F:]+$/;
  for (const p of validProxies) {
    const h = p && p.server ? String(p.server).trim().replace(/^\[|\]$/g, "") : "";
    if (!h || seenIps.has(h)) continue;
    if (ipv4Re.test(h)) {
      seenIps.add(h);
      vpsDirectRules.push(`IP-CIDR,${h}/32,🎯 全球直连,no-resolve`);
    } else if (ipv6Re.test(h) && (h.match(/:/g) || []).length >= 2) {
      seenIps.add(h);
      vpsDirectRules.push(`IP-CIDR6,${h}/128,🎯 全球直连,no-resolve`);
    }
    if (seenIps.size >= 20) break;
  }

  // 大文件下载防偷跑直连（Apple 系统更新/App Store、Windows Update、Steam 游戏本体下载 CDN 均直连满速，Steam 商店社区仍走代理）
  const bulkDownloadDirectRules = [
    "DOMAIN-SUFFIX,updates.cdn-apple.com,🎯 全球直连",
    "DOMAIN-SUFFIX,updates-http.cdn-apple.com,🎯 全球直连",
    "DOMAIN-SUFFIX,appldnld.apple.com,🎯 全球直连",
    "DOMAIN-SUFFIX,swcdn.apple.com,🎯 全球直连",
    "DOMAIN-SUFFIX,swdist.apple.com,🎯 全球直连",
    "DOMAIN-SUFFIX,mzstatic.com,🎯 全球直连",
    "DOMAIN-SUFFIX,aaplimg.com,🎯 全球直连",
    "DOMAIN-SUFFIX,windowsupdate.com,🎯 全球直连",
    "DOMAIN-SUFFIX,update.microsoft.com,🎯 全球直连",
    "DOMAIN-SUFFIX,download.microsoft.com,🎯 全球直连",
    "DOMAIN-SUFFIX,delivery.mp.microsoft.com,🎯 全球直连",
    "DOMAIN-SUFFIX,tlu.dl.delivery.mp.microsoft.com,🎯 全球直连",
    "DOMAIN-SUFFIX,steamcontent.com,🎯 全球直连",
    "DOMAIN-SUFFIX,steamserver.net,🎯 全球直连",
    "DOMAIN-SUFFIX,dl.steam.clngaa.com,🎯 全球直连",
    "DOMAIN-SUFFIX,st.dl.bscstorage.net,🎯 全球直连",
    "DOMAIN-SUFFIX,st.dl.eccdnx.com,🎯 全球直连",
    "DOMAIN-SUFFIX,st.dl.pinyuncloud.com,🎯 全球直连",
    "DOMAIN-SUFFIX,xz.pphimalayanrt.com,🎯 全球直连",
  ];

  // 额外影音流媒体域名补充（与 youtube / netflix 规则集共同归入「📺 影音流媒体」）
  const extraMediaRules = [
    "DOMAIN-SUFFIX,disneyplus.com,📺 影音流媒体",
    "DOMAIN-SUFFIX,bamgrid.com,📺 影音流媒体",
    "DOMAIN-SUFFIX,dssott.com,📺 影音流媒体",
    "DOMAIN-SUFFIX,twitch.tv,📺 影音流媒体",
    "DOMAIN-SUFFIX,ttvnw.net,📺 影音流媒体",
    "DOMAIN-SUFFIX,spotify.com,📺 影音流媒体",
    "DOMAIN-SUFFIX,scdn.co,📺 影音流媒体",
  ];

  config["rules"] = [
    ...vpsDirectRules,
    "RULE-SET,private,🎯 全球直连",
    "RULE-SET,lancidr,🎯 全球直连,no-resolve",
    "RULE-SET,reject,REJECT",
    ...bulkDownloadDirectRules,
    "AND,((NETWORK,UDP),(DST-PORT,443),(RULE-SET,youtube)),REJECT",
    "DOMAIN-SUFFIX,meta.ai,🤖 AI 专用",
    "DOMAIN-SUFFIX,muse.ai,🤖 AI 专用",
    "DOMAIN-SUFFIX,ai.meta.com,🤖 AI 专用",
    "RULE-SET,ai,🤖 AI 专用",
    "RULE-SET,youtube,📺 影音流媒体",
    "RULE-SET,netflix,📺 影音流媒体",
    ...extraMediaRules,
    "RULE-SET,direct,🎯 全球直连",
    "RULE-SET,cncidr,🎯 全球直连,no-resolve",
    "GEOIP,CN,🎯 全球直连,no-resolve",
    "MATCH,🚀 节点选择",
  ];

  // 5. 开启域名嗅探
  config["sniffer"] = {
    enable: true,
    sniff: {
      TLS: { ports: [443, 8443] },
      HTTP: { ports: [80, "8080-8880"], "override-destination": true },
    },
  };

  return config;
}
