# 孙子兵法日历的产品与工程边界

产品英文名为 Sun Tzu Daily，计划使用英文商店名 “Sun Tzu Daily: The Art of War” 和简体中文商店名「孙子兵法日历：每日一策」。工程使用英文为开发语言，支持简体中文、繁体中文和英文。

## 应用标识

| 用途 | 值 |
| --- | --- |
| 主 App | `com.ideaboxapps.suntzudaily` |
| Widget 扩展 | `com.ideaboxapps.suntzudaily.widgets` |
| App Group | `group.com.ideaboxapps.suntzudaily` |
| 永久解锁 | `com.ideaboxapps.suntzudaily.fullaccess` |
| 桌面及锁屏组件 Kind | `SunTzuDaily.Desktop`、`SunTzuDaily.LockScreen` |
| 日期链接示例 | `suntzudaily://date/2028-2-29` |

## 已迁移功能

今日卡片支持换日和翻面阅读。年度册可按年份和月份浏览。壁纸工坊支持预览、排版和导出。桌面和锁屏小组件从主应用包读取日历资源，通过日期链接返回主应用。显示偏好和解锁状态通过本项目专用 App Group 共享。

保留一个非消耗型内购。StoreKit 负责购买、恢复、交易验证和撤销后状态刷新。未更改免费范围及付费限制。无新增账号、云同步或自建服务。

仅主 App 的 Release 构建在启动时启用 Firebase Analytics。Debug 不初始化 SDK，不打包 Firebase 配置。Widget 和本地 Swift Package 均不接入。付费墙曝光、购买和恢复统一按 `paywall_source` 区分入口，详见[统计事件和来源表](analytics.md)。

## 运行验收

1. 检查中英文名称、首次引导、今日翻页与详解、年度册、壁纸预览和分享。
2. 在 iPhone 与 iPad 上核对桌面组件和支持的锁屏样式。检查点击组件后的日期、语言和设置同步。
3. 与源应用共存时，核对跳转和偏好隔离。使用独立商品在真机 Sandbox 验证购买、恢复、退款与 Widget 权益变化。

当前资源状态见[占位资源与发行前检查](temporary-assets.md)。
