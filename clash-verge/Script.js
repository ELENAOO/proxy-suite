// Clash Verge Rev 全局扩展分流脚本（节点用途解耦：日常自动测速 / AI 稳定防跳IP / 影音极速大带宽 + 大文件防偷跑直连 + CDN 复活甲智能隔离）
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

  // 识别单地区纯自建节点订阅 vs 多地区/机场订阅（命中 >=2 个不同地区自动展开完整地区分组）
  const regionTests = [
    /新加坡|狮城|\bSG\b|Singapore/i,
    /美国|\bUS\b|United States/i,
    /日本|\bJP\b|Japan/i,
    /香港|\bHK\b|Hong Kong/i,
    /台湾|\bTW\b|Taiwan/i,
  ];
  const matchedRegionCount = regionTests.filter((re) => primaryProxies.some((n) => re.test(n))).length;
  const isMultiRegion = matchedRegionCount >= 2;
  const isOracleOnly =
    !isMultiRegion &&
    allProxies.every(
      (name) =>
        name.includes("甲骨文") ||
        name.includes("instance-") ||
        /^(SG|US|JP|HK|TW)-(Reality|Hy2|TUIC|AnyTLS|CDN)/i.test(name)
    );

  // 按地区精确归类（避免“新西兰”误匹配进新加坡，且排除 CDN 兜底节点干扰日常测速）
  const filterByRegex = (regex, pool = primaryProxies) => {
    const matched = pool.filter((name) => regex.test(name));
    return matched.length > 0 ? matched : ["DIRECT"];
  };

  const hkProxies = filterByRegex(/香港|\bHK\b|Hong Kong/i);
  const twProxies = filterByRegex(/台湾|\bTW\b|Taiwan/i);
  const jpProxies = filterByRegex(/日本|\bJP\b|Japan/i);
  const sgProxies = isOracleOnly ? primaryProxies : filterByRegex(/新加坡|狮城|\bSG\b|Singapore/i);
  const usProxies = filterByRegex(/美国|\bUS\b|United States/i);
  const aiPool = isOracleOnly
    ? primaryProxies
    : filterByRegex(
        /新加坡|狮城|\bSG\b|Singapore|日本|\bJP\b|Japan|美国|\bUS\b|United States|台湾|\bTW\b|Taiwan/i
      );

  // 节点用途解耦：
  // 1) AI 稳定序列：优先主力 IPv4（避免 IPv4/IPv6 混跳触发 ChatGPT / Claude 风控）-> IPv6 -> 末尾 CDN 复活兜底
  const aiStableOrder = [
    ...aiPool.filter((n) => !/IPv6/i.test(n)),
    ...aiPool.filter((n) => /IPv6/i.test(n)),
    ...(isOracleOnly ? cdnProxies : []),
  ];

  // 2) 影音极速序列：优先大带宽抗丢包的 Hysteria2 / TUIC 节点（若当前订阅无此类节点则自动回退到全部主力节点）
  const highBwMedia = primaryProxies.filter((n) => /Hy2|Hysteria|TUIC/i.test(n));
  const mediaSpeedProxies = highBwMedia.length > 0 ? highBwMedia : primaryProxies;
  const mediaFallbackTail = primaryProxies.filter((n) => !mediaSpeedProxies.includes(n));

  // 2. 构建策略组
  let proxyGroups;
  if (isOracleOnly) {
    // 自建主力用途解耦分组（日常网页 / AI 稳定防跳IP / 影音极速大带宽互不干扰）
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
        proxies: ["🎬 极速流媒体", "🚀 节点选择", "⚡ 自动测速", ...mediaSpeedProxies, ...mediaFallbackTail],
      },
      {
        name: "🛡️ 稳定防跳IP",
        type: "fallback",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        lazy: false,
        proxies: aiStableOrder,
      },
      {
        name: "🎬 极速流媒体",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        tolerance: 40,
        lazy: false,
        proxies: mediaSpeedProxies,
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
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
    proxyGroups = [
      {
        name: "🚀 节点选择",
        type: "select",
        proxies: [
          "⚡ 自动测速",
          "🛡️ 稳定防跳IP",
          "🤖 AI 专用",
          "🇭🇰 香港节点",
          "🇸🇬 新加坡节点",
          "🇯🇵 日本节点",
          "🇺🇸 美国节点",
          "🇹🇼 台湾节点",
          ...allProxies,
        ],
      },
      {
        name: "🤖 AI 专用",
        type: "select",
        proxies: ["🛡️ 稳定防跳IP", "🇸🇬 新加坡节点", "🇺🇸 美国节点", "🇯🇵 日本节点", ...aiStableOrder],
      },
      {
        name: "📺 影音流媒体",
        type: "select",
        proxies: [
          "🎬 极速流媒体",
          "🚀 节点选择",
          "🇭🇰 香港节点",
          "🇹🇼 台湾节点",
          "🇸🇬 新加坡节点",
          "🇯🇵 日本节点",
          "🇺🇸 美国节点",
        ],
      },
      {
        name: "🛡️ 稳定防跳IP",
        type: "fallback",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        lazy: false,
        proxies: aiStableOrder,
      },
      {
        name: "🎬 极速流媒体",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        tolerance: 40,
        lazy: false,
        proxies: mediaSpeedProxies,
      },
      {
        name: "⚡ 自动测速",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 120,
        tolerance: 30,
        lazy: false,
        proxies: primaryProxies,
      },
      {
        name: "🇭🇰 香港节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: hkProxies,
      },
      {
        name: "🇸🇬 新加坡节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: sgProxies,
      },
      {
        name: "🇯🇵 日本节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: jpProxies,
      },
      {
        name: "🇺🇸 美国节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: usProxies,
      },
      {
        name: "🇹🇼 台湾节点",
        type: "url-test",
        url: "http://www.gstatic.com/generate_204",
        interval: 300,
        proxies: twProxies,
      },
      {
        name: "🎯 全球直连",
        type: "select",
        proxies: ["DIRECT", "🚀 节点选择"],
      },
    ];
  }

  config["proxy-groups"] = proxyGroups;

  // 3. 挂载外部规则集（每 24 小时自动更新，并有本地缓存和 GEOIP,CN 兜底）
  const ruleProviderCommon = { type: "http", behavior: "domain", interval: 86400 };
  config["rule-providers"] = {
    reject: {
      ...ruleProviderCommon,
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/reject.txt",
      path: "./ruleset/reject.yaml",
    },
    direct: {
      ...ruleProviderCommon,
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/direct.txt",
      path: "./ruleset/direct.yaml",
    },
    private: {
      ...ruleProviderCommon,
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/private.txt",
      path: "./ruleset/private.yaml",
    },
    cncidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/cncidr.txt",
      path: "./ruleset/cncidr.yaml",
    },
    lancidr: {
      ...ruleProviderCommon,
      behavior: "ipcidr",
      url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/lancidr.txt",
      path: "./ruleset/lancidr.yaml",
    },
    ai: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/classical/category-ai-!cn.yaml",
      path: "./ruleset/ai.yaml",
    },
    youtube: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/classical/youtube.yaml",
      path: "./ruleset/youtube.yaml",
    },
    netflix: {
      ...ruleProviderCommon,
      behavior: "classical",
      url: "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/classical/netflix.yaml",
      path: "./ruleset/netflix.yaml",
    },
  };

  // 4. 定义分流优先级（VPS 纯 IP 自动直连防 SSH 套娃断连，域名不强行直连防刷新订阅撞 SNI 阻断）
  const vpsDirectRules = [];
  const seenHosts = new Set();
  for (const p of validProxies) {
    const h = p && p.server ? String(p.server).trim() : "";
    if (!h || seenHosts.has(h)) continue;
    seenHosts.add(h);
    if (seenHosts.size > 20) break;
    if (/^\d{1,3}(\.\d{1,3}){3}$/.test(h)) {
      vpsDirectRules.push(`IP-CIDR,${h}/32,🎯 全球直连,no-resolve`);
    } else if (h.includes(":")) {
      vpsDirectRules.push(`IP-CIDR6,${h}/128,🎯 全球直连,no-resolve`);
    }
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
