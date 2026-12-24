# 孙子兵法日历统计事件

## 在 GA4 查看各入口的转化

在「管理 → 数据展示 → 自定义定义」创建[事件级自定义维度](https://support.google.com/analytics/answer/14239696?hl=zh-Hans)。维度名称填「付费墙来源」，范围选「事件」，事件参数填 `paywall_source`。流量获取报表中的来源表示获客渠道，不能代替应用内入口。

在「探索」中用「付费墙来源」做行、事件名称做列、事件数做值，筛选 `paywall_viewed`、`purchase_started`、`purchase_succeeded`。若要看用户转化率，按同一入口过滤三个步骤，再做用户漏斗，避免把同一用户多次打开或跨入口购买混在一起。

## 付费墙来源

| paywall_source | 触发位置 |
| --- | --- |
| `onboarding` | 新手引导最后一页 |
| `settings` | 设置中的永久解锁 |
| `widget_settings` | 小组件显示选项受限 |
| `today_date_limit` | 今日翻页超出免费范围 |
| `date_link` | 打开受限日期链接，包括小组件跳转。链接本身不区分桌面、锁屏和其他调用方 |
| `favorites_detail` | 打开受限收藏卡片 |
| `comic_library` | 漫画书架内打开受限漫画 |
| `today_detail_comic` | 今日详解中的漫画 |
| `yearbook_detail_comic` | 年度册详解中的漫画 |
| `favorites_detail_comic` | 收藏详解中的漫画 |
| `yearbook_year` | 年度册选择年份 |
| `yearbook_month` | 年度册切换月份 |
| `yearbook_detail` | 年度册打开受限日期详解 |
| `wallpaper_preview` | 壁纸预览超出免费范围 |
| `wallpaper_layout` | 选择受限壁纸排版 |
| `wallpaper_export` | 请求导出壁纸 |

## 购买和恢复

Release 主 App 在直接购买和 `Transaction.updates` 的共同处理点校验商品、验签结果与有效权益，仅对未撤销、本人购买的生产交易在 `finish()` 前调用 `Analytics.logTransaction`。本机只为收入去重保留最近一笔买断交易的 ID。恢复和权益扫描不主动补报。自定义转化事件的入口归因保持独立，不与标准收入相加。Debug 不初始化 Firebase，不发送交易。

以下事件都带 `paywall_source`。统计当前操作的直接结果，待批准购买后续在后台完成时不补记此次购买成功。收入和退款以 Apple 交易记录为准，不要把自定义成功事件与 SDK 自带的购买统计相加。

| 事件 | 触发条件 |
| --- | --- |
| `paywall_viewed` | 付费墙实际显示，已知已解锁时不计，单次展示去重 |
| `purchase_started` | 进入 StoreKit 购买流程，已持有权益或重试加载商品不计 |
| `purchase_succeeded` | 购买后交易验证通过并解锁 |
| `purchase_pending` | 等待批准或支付完成 |
| `purchase_cancelled` | 取消购买 |
| `purchase_verification_failed` | 购买返回后未通过解锁验证 |
| `purchase_failed` | 其他购买失败 |
| `purchase_restore_started` | 发起恢复购买 |
| `purchase_restore_succeeded` | 恢复成功 |
| `purchase_restore_nothing_found` | 无可恢复权益 |
| `purchase_restore_pending` | 等待超时，Apple 仍可能继续同步 |
| `purchase_restore_cancelled` | 取消恢复或取消等待 |
| `purchase_restore_failed` | 其他恢复失败 |

## 页面与操作

页面使用手动 `screen_view`，按屏幕名称查看。主标签为 `today`、`comics`、`wallpaper`、`yearbook` 和 `settings`。其他页面为 `onboarding`、`paywall`、`favorites`、`widget_settings`、`widget_guide`、`today_reading_detail`、`yearbook_reading_detail` 和 `favorites_reading_detail`。

| 事件 | 含义与参数 |
| --- | --- |
| `onboarding_step_viewed` | 展示引导步骤，`step` 为 widget、reading、comic、wallpaper 或 full_access |
| `onboarding_skipped`、`onboarding_completed` | 跳过或完成引导。记录步骤及 `exit_reason`，分别为 skip、continue_free 或 unlocked |
| `today_previous_day_viewed`、`today_next_day_viewed` | 成功翻到前一天或后一天 |
| `date_link_opened`、`date_link_paywall_requested` | 日期链接获准打开或请求付费墙 |
| `yearbook_year_selected`、`yearbook_month_selected` | 实际切换年份或月份 |
| `widget_display_option_changed` | 修改小组件显示选项，`display_option` 仅表示改了哪一项 |
| `wallpaper_preview_changed`、`wallpaper_layout_changed` | 切换预览或排版 |
| `wallpaper_export_requested`、`wallpaper_export_ready`、`wallpaper_export_failed` | 点击导出、文件生成完成或生成失败。生成完成不代表已保存 |
| `wallpaper_saved_to_photos`、`wallpaper_share_completed` | 系统回调确认保存到相册或完成其他分享操作 |
| `wallpaper_share_cancelled`、`wallpaper_share_failed` | 分享取消或失败 |

壁纸排版、导出和分享事件的 `layout` 为 `original`（原稿排版）或 `artwork_only`（仅插画）。自定义事件不传阅读正文、收藏列表、具体日期、图片、交易凭证或用户 ID。

## 构建与隐私

- 主 App 使用 FirebaseAnalyticsCore。Info.plist 初始关闭采集，只有 Release 在启动时初始化并立即启用。Debug 不初始化、不上报、不打包配置。Widget 不链接 SDK。
- 关闭自动页面统计、IDFV 采集、广告网络注册和个性化广告信号。发布前核对 [Firebase 数据采集说明](https://firebase.google.com/docs/ios/app-store-data-collection) 与 App Store Connect 隐私信息，包含 SDK 自动处理的数据。
- Release 和 TestFlight 默认向正式配置上报。检查事件时应隔离测试流量。离线包校验不能证明后台已收数。
