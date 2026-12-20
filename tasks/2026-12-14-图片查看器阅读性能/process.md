归属：projects/图片查看器
本轮范围：千图阅读 P0、P1 优化

1. **[状态]** 进行中
2. **[决策-01]** 用户指定 4 GiB 图片缓存上限，兼顾高内存游戏。改造可视控件、可视优先、缓存、方向预取与多级解码。修改前 Release 核心回归 87/87。
3. **[验收]** Release 构建 0 警告 0 错误，核心 98/98，通过逻辑字节计数验证 4 GiB 边界、替换、淘汰及预取顺序。
4. **[验收]** 离屏 WPF 窗口打开 1000 项混合比例 JPEG 流式 ZIP，采样点绑定 2～5 项。索引 500 预览升级、回首页命中同一位图、缩放、横铺快滚至 900、手动降至 128 MiB 后跳转 650、文件夹 JPG/PNG/WebP、重开图包及关窗独占检查均通过。复跑在 _local 下执行 python generate.py 和 dotnet run --project probe -c Release。已移除临时大包。
5. **[风险]** 未实测游戏同开或真实系统低内存压力，未测帧率与进程内存峰值。缓存预算仅覆盖估算位图开销。
6. **[状态]** 待验收

## 已改范围

- [缓存与预取](../../projects/图片查看器/src/ImageViewer.Core/ReadingCache.cs)、[阅读调度与解码](../../projects/图片查看器/src/ImageViewer/Reading.cs)
- [主窗口](../../projects/图片查看器/src/ImageViewer/MainWindow.xaml.cs)、[布局](../../projects/图片查看器/src/ImageViewer/MainWindow.xaml)
- [核心回归](../../projects/图片查看器/tests/ImageViewer.Tests/Program.cs)、[项目约定](../../projects/图片查看器/canon.md)、[验证方法](../../knowledge/WPF长列表虚拟化与位图缓存验证.md)
- [测试数据生成](_local/generate.py)、[窗口验证](_local/probe/Program.cs)、[工程](_local/probe/Probe.csproj)、[日志](_local/probe.log)

7. 用户追加自动播放和调速。沿用主窗口及底部进度栏，按 P 切换，默认 8 秒一屏，0.25～4 倍。更新项目约定。Release 构建无警告错误。使用[离屏窗口验证](_local/playback/Program.cs)在约 600 ms 内测得竖铺 1 倍移动 43.3、4 倍移动 173.8 个设备无关像素，暂停位置保持，横铺末尾自动停。
8. **[状态]** 待验收
