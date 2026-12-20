# Clash Verge 分流验证

在 Windows Clash Verge 2.5.10 上，[本次实测](../tasks/2026-12-14-Hitun分流覆写/process.md)发现专属策略组仍可经上级组落到直连。判断网站走哪条线路时，应沿策略组追到最终节点，再用实际请求的源端口核对 Mihomo 连接记录里的规则和完整链路。

1. 先比对同一网址经当前配置和独立代理的结果。未登录页面的 HTTP 200 只能证明网页可达。
2. 子域专用规则放在通用后缀前。例如 YouTube 的 youtubei.googleapis.com 应优先于 googleapis.com。
3. 本次通过内核接口切换策略组后，订阅的 selected 仍为旧值。分开检查订阅覆写、保存的选项和运行时选择。重启、更新订阅后的行为需另外验证。
