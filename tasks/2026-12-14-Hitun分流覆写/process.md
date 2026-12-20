归属：本机 Clash Verge / Hitun
本轮范围：独立覆写及实际分流验证

1. **[状态]** 进行中。原代理总组直连，Google 与 YouTube 在当前线路 TLS 失败，独立美国线路访问成功。
2. [决策-1] Google、Gemini、OpenAI 默认美国 Large 03，YouTube 与普通国外兜底新加坡 Large 03，保留原国内及专用规则。独立 Google 组，YouTube 例外优先。
3. [验收] 内核校验通过，运行时链路与保存选项已核对。Google、Gemini、ChatGPT 返回 200，Google 账号 302，YouTube、GitHub 200，百度直连 200，哔哩哔哩复测直连 302。未验证登录态、重启或订阅更新。
4. **[状态]** 待验收
## 已改范围
1. 本机 Hitun 订阅的 [规则副本](_local/rdlYBpTqgkYo.yaml)、[组副本](_local/ghDRmwga6BSj.yaml)、profiles.yaml 对应选择及 clash-verge.yaml 运行配置。[原设置备份](_local/backup/)。
2. [分流验证经验](../../knowledge/Clash%20Verge%20分流验证.md)
5. **[状态]** 进行中。[决策-2] 改用 Hitun 独立脚本，解决订阅保存的旧直连选择问题。
6. [验收] 在 Hitun 右键菜单打开扩展脚本并保存，Clash Verge 重新生成 2503 条规则。原 selected 仍记录直连，但总代理实际 116 个候选不含直连。Google、Gemini、ChatGPT 美国 200，YouTube 和 GitHub 新加坡 200，百度直连 200。独立模拟节点乱序和首选移除通过。未实际远程更新，未改可可云。
7. **[状态]** 待验收
## 已改范围
1. [订阅扩展脚本副本](_local/Hitun.js)、[迁移前备份](_local/pre-script/)、[校验](_local/check_script.py)、[安装](_local/install.py)。Hitun 原规则与组覆写恢复空模板。
8. **[状态]** 进行中。[决策-3] 原厂路由不支持现有协议时，在本机创建双订阅分流，兼顾 iPhone。
9. [验收] Clash Verge 新建并启用双订阅智能分流，引用本地两个订阅文件。内核加载 113 + 25 个节点，169 条规则。Google、ChatGPT 经 Hitun 美国03，YouTube、GitHub 经可可云日本2，百度直连均 200。新加坡3 兜底路由已确认，维基百科该次请求返回 403。未测视频播放、登录和真实更新。
10. [验收] iPhone 选择 Shadowrocket。生成无凭据配置，用本机 138 个候选交叉检查，四个筛选各命中唯一目标。手机未实测。路由器不变，局域网代理关闭。
11. **[状态]** 待验收
## 已改范围
1. Clash Verge 本地配置 LYvDHcdP1YIN.yaml、[副本](_local/dual.yaml)、[验证脚本](_local/verify_live.py)、[小火箭配置生成](_local/shadow.py)。Shadowrocket-Hitun-Keke.conf 位于用户下载目录。
12. **[状态]** 进行中。独立临时实例低流量验证用户提供的家庭订阅，不改活动配置。
13. [验收] 原文件含单个 WireGuard 节点及 AmneziaWG 参数，临时目录首次校验超时，复用本地地理库后 Mihomo 1.19.33 校验通过。关闭临时 TUN，仅回环强制节点，Cloudflare trace 200，JP 且出口与入口解析一致，Google generate_204 返回 204。内核上下行分别 1363 和 8094 字节，不含外层封装和订阅获取。未测速。临时实例及目录已清理，原双订阅仍启用。
14. **[状态]** 待验收
## 已改范围
1. [读取](_local/home_read.py)、[临时验证](_local/home_probe.py) 仅本地，无订阅密钥。未改 Clash 配置。
15. [验收] 再次经临时隧道确认 JP 出口与服务器解析一致，统计 5177 字节。本机 7897 不可达，改由本机直连复查解析地址。ProxyCheck 与 IPQuery 均为 0 分，JP SoftBank AS17676，未标 VPN/代理/机房。ProxyCheck 为 Business，住宅属性未证实。[查询脚本](_local/home_reputation.py)。未更改代理设置。
16. [决策] 在当前双订阅配置新增本机文件型 CHL 节点 chl宽带，Google 与 Gemini、OpenAI 与 ChatGPT 默认选它，保留 YouTube、日本线路、共享第三方美国线路及 HomeSlowHK。只取节点，未导入对方 TUN 或 DNS 全局设置。原配置备份在 Clash Verge 数据目录 backup-chl-20261214-211234。
17. [验收] 持久配置与当前内核规则、组和提供方一致。Google、Gemini、ChatGPT 经 chl宽带 返回 200，账号 302。API 未带凭据，模型列表分别返回 401 和 403。YouTube、GitHub 日本2，百度直连。未修改手机。[安装](_local/chl_setup.py)、[验证](_local/chl_verify.py)。**[状态]** 待验收
