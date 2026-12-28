import Foundation

/// Built-in mobile split-routing rule presets aligned with the `mynix` Mihomo ruleset.
/// When `geosite.dat` is absent on device, the Go core transparently rewrites `GEOSITE,*`
/// entries and `geosite:cn,private` DNS policy to lightweight domain fallbacks at runtime.
enum MehoRulePresets {
    static let lanDirectRules: [String] = [
        "IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
        "IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
        "IP-CIDR,172.16.0.0/12,DIRECT,no-resolve",
        "IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
        "IP-CIDR,169.254.0.0/16,DIRECT,no-resolve",
        "IP-CIDR6,::1/128,DIRECT,no-resolve",
        "IP-CIDR6,fc00::/7,DIRECT,no-resolve",
        "IP-CIDR6,fe80::/10,DIRECT,no-resolve",
        "DOMAIN-SUFFIX,local,DIRECT",
        "DOMAIN-SUFFIX,lan,DIRECT",
    ]

    static let invalidBlockRules: [String] = [
        "DOMAIN-REGEX,^[^.]+$,REJECT",
        "DOMAIN-SUFFIX,example,REJECT",
        "DOMAIN-SUFFIX,invalid,REJECT",
        "IP-CIDR,192.0.2.0/24,REJECT,no-resolve",
        "IP-CIDR,198.51.100.0/24,REJECT,no-resolve",
        "IP-CIDR,203.0.113.0/24,REJECT,no-resolve",
        "IP-CIDR6,2001:db8::/32,REJECT,no-resolve",
    ]

    static let ntpDirectRules: [String] = [
        "AND,((NETWORK,UDP),(DST-PORT,123)),DIRECT",
    ]

    /// Exact mobile-applicable WeChat domain set (avoids blanket `qq.com` wildcard).
    static let wechatDirectRules: [String] = [
        "DOMAIN-SUFFIX,qpic.cn,DIRECT",
        "DOMAIN-SUFFIX,qlogo.cn,DIRECT",
        "DOMAIN-SUFFIX,vweixinthumb.tc.qq.com,DIRECT",
        "DOMAIN-SUFFIX,wx.gtimg.com,DIRECT",
        "DOMAIN-SUFFIX,up-hl.3g.qq.com,DIRECT",
        "DOMAIN-SUFFIX,yun-hl.3g.qq.com,DIRECT",
        "DOMAIN-SUFFIX,wechat.com,DIRECT",
        "DOMAIN-SUFFIX,wechatlegal.net,DIRECT",
        "DOMAIN-SUFFIX,wechatos.net,DIRECT",
        "DOMAIN-SUFFIX,wechatpay.com,DIRECT",
        "DOMAIN-SUFFIX,weixin.com,DIRECT",
        "DOMAIN-SUFFIX,weixin.qq.com,DIRECT",
        "DOMAIN-SUFFIX,weixinbridge.com,DIRECT",
        "DOMAIN-SUFFIX,weixinsxy.com,DIRECT",
        "DOMAIN-SUFFIX,servicewechat.com,DIRECT",
        "DOMAIN-SUFFIX,wx.qq.com,DIRECT",
        "DOMAIN-SUFFIX,wxapp.tc.qq.com,DIRECT",
        "DOMAIN-SUFFIX,wxs.qq.com,DIRECT",
        "DOMAIN-SUFFIX,tenpay.com,DIRECT",
        "DOMAIN-SUFFIX,iot-tencent.com,DIRECT",
        "DOMAIN-SUFFIX,lbs.gtimg.com,DIRECT",
        "DOMAIN-SUFFIX,map.qq.com,DIRECT",
        "DOMAIN,apd-pcdnwxlogin.teg.tencent-cloud.net,DIRECT",
        "DOMAIN,btrace.qq.com,DIRECT",
        "DOMAIN,dldir1.qq.com,DIRECT",
        "DOMAIN,slife.xy-asia.com,DIRECT",
        "DOMAIN,soup.v.qq.com,DIRECT",
        "DOMAIN,vweixinf.tc.qq.com,DIRECT",
        "DOMAIN,weixin110.qq.com,DIRECT",
        "DOMAIN,wup.imtt.qq.com,DIRECT",
    ]

    static let xiaohongshuDirectRules: [String] = [
        "DOMAIN-SUFFIX,redelight.cn,DIRECT",
        "DOMAIN-SUFFIX,rnote.com,DIRECT",
        "DOMAIN-SUFFIX,xhscdn.com,DIRECT",
        "DOMAIN-SUFFIX,xhscdn.net,DIRECT",
        "DOMAIN-SUFFIX,xhslink.com,DIRECT",
        "DOMAIN-SUFFIX,xhsrcdn.com,DIRECT",
        "DOMAIN-SUFFIX,xiaohongshu.com,DIRECT",
    ]

    static let cnGeoDirectRules: [String] = [
        "GEOSITE,steam@cn,DIRECT",
        "GEOSITE,cn,DIRECT",
        "DOMAIN-SUFFIX,dittocdn.com,DIRECT",
        "GEOSITE,microsoft@cn,DIRECT",
        "GEOSITE,onedrive,DIRECT",
        "GEOSITE,sharepoint,DIRECT",
    ]

    static var cnAppsDirectRules: [String] {
        wechatDirectRules + xiaohongshuDirectRules + cnGeoDirectRules
    }

    static let appleDirectRules: [String] = [
        "DOMAIN-SUFFIX,tv.apple.com,PROXY",
        "DOMAIN-SUFFIX,apple.news,PROXY",
        "GEOSITE,apple,DIRECT",
        "GEOSITE,icloud,DIRECT",
        "IP-CIDR,17.0.0.0/8,DIRECT,no-resolve",
    ]

    static let overseasProxyRules: [String] = [
        "DOMAIN-SUFFIX,github.com,PROXY",
        "DOMAIN-SUFFIX,github.io,PROXY",
        "DOMAIN-SUFFIX,githubcopilot.com,PROXY",
        "DOMAIN-SUFFIX,githubusercontent.com,PROXY",
        "DOMAIN-SUFFIX,githubassets.com,PROXY",
        "DOMAIN-KEYWORD,github,PROXY",
        "DOMAIN-SUFFIX,google.com,PROXY",
        "DOMAIN-SUFFIX,googleapis.com,PROXY",
        "DOMAIN-SUFFIX,googlevideo.com,PROXY",
        "DOMAIN-SUFFIX,googleusercontent.com,PROXY",
        "DOMAIN-SUFFIX,gstatic.com,PROXY",
        "DOMAIN-SUFFIX,antigravity.google,PROXY",
        "DOMAIN-SUFFIX,youtube.com,PROXY",
        "DOMAIN-SUFFIX,ytimg.com,PROXY",
        "DOMAIN-SUFFIX,youtu.be,PROXY",
        "DOMAIN-SUFFIX,nixos.org,PROXY",
        "DOMAIN-SUFFIX,flathub.org,PROXY",
        "DOMAIN-SUFFIX,tailscale.com,PROXY",
        "DOMAIN-SUFFIX,tailscale.io,PROXY",
        "DOMAIN-SUFFIX,nip.io,PROXY",
        "DOMAIN-SUFFIX,telegram.org,PROXY",
        "DOMAIN-SUFFIX,t.me,PROXY",
        "DOMAIN-SUFFIX,spotify.com,PROXY",
        "DOMAIN-SUFFIX,scdn.co,PROXY",
        "DOMAIN-SUFFIX,x.com,PROXY",
        "DOMAIN-SUFFIX,twitter.com,PROXY",
        "DOMAIN-SUFFIX,twimg.com,PROXY",
        "DOMAIN-SUFFIX,t.co,PROXY",
        "DOMAIN-SUFFIX,openai.com,PROXY",
        "DOMAIN-SUFFIX,chatgpt.com,PROXY",
        "DOMAIN-SUFFIX,anthropic.com,PROXY",
        "DOMAIN-SUFFIX,claude.ai,PROXY",
        "DOMAIN-SUFFIX,discord.com,PROXY",
        "DOMAIN-SUFFIX,discordapp.com,PROXY",
        "DOMAIN-SUFFIX,reddit.com,PROXY",
        "DOMAIN-SUFFIX,redd.it,PROXY",
        "DOMAIN-SUFFIX,wikipedia.org,PROXY",
        "DOMAIN-SUFFIX,threads.net,PROXY",
        "DOMAIN-SUFFIX,instagram.com,PROXY",
        "DOMAIN-SUFFIX,bsky.app,PROXY",
        "GEOSITE,gfw,PROXY",
    ]

    /// Applied only when Country Direct is CN so non-CN geo modes (JP/US/etc.) stay direct.
    static let cnNonCNGeoProxyRules: [String] = [
        "GEOSITE,geolocation-!cn,PROXY",
    ]

    /// Prior built-in Meho rules stripped cleanly on re-apply to prevent duplicates or ordering drift.
    static let legacyManagedRules: [String] = [
        "DOMAIN-SUFFIX,apple.com,DIRECT",
        "DOMAIN-SUFFIX,icloud.com,DIRECT",
        "DOMAIN-SUFFIX,cdn-apple.com,DIRECT",
        "DOMAIN-SUFFIX,mzstatic.com,DIRECT",
        "DOMAIN-SUFFIX,aaplimg.com,DIRECT",
        "DOMAIN-SUFFIX,qq.com,DIRECT",
        "DOMAIN-SUFFIX,gtimg.cn,DIRECT",
        "DOMAIN-SUFFIX,taobao.com,DIRECT",
        "DOMAIN-SUFFIX,tmall.com,DIRECT",
        "DOMAIN-SUFFIX,alicdn.com,DIRECT",
        "DOMAIN-SUFFIX,aliyuncs.com,DIRECT",
        "DOMAIN-SUFFIX,alipay.com,DIRECT",
        "DOMAIN-SUFFIX,jd.com,DIRECT",
        "DOMAIN-SUFFIX,360buyimg.com,DIRECT",
        "DOMAIN-SUFFIX,bilibili.com,DIRECT",
        "DOMAIN-SUFFIX,hdslb.com,DIRECT",
        "DOMAIN-SUFFIX,biliapi.net,DIRECT",
        "DOMAIN-SUFFIX,douyin.com,DIRECT",
        "DOMAIN-SUFFIX,bytedance.com,DIRECT",
        "DOMAIN-SUFFIX,toutiao.com,DIRECT",
        "DOMAIN-SUFFIX,baidu.com,DIRECT",
        "DOMAIN-SUFFIX,bdstatic.com,DIRECT",
        "DOMAIN-SUFFIX,zhihu.com,DIRECT",
        "DOMAIN-SUFFIX,weibo.com,DIRECT",
        "DOMAIN-SUFFIX,163.com,DIRECT",
        "DOMAIN-SUFFIX,126.net,DIRECT",
        "DOMAIN-SUFFIX,meituan.com,DIRECT",
        "DOMAIN-SUFFIX,dianping.com,DIRECT",
        "DOMAIN-SUFFIX,steamcontent.com,DIRECT",
        "DOMAIN-SUFFIX,steamserver.net,DIRECT",
    ]

    static let allManagedUpper: Set<String> = Set(
        (lanDirectRules
            + invalidBlockRules
            + ntpDirectRules
            + cnAppsDirectRules
            + appleDirectRules
            + overseasProxyRules
            + cnNonCNGeoProxyRules
            + legacyManagedRules)
            .map { $0.uppercased() }
    )
}
