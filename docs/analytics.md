# 孙子兵法日历统计事件

## 在 GA4 查看各入口的转化

在「管理 → 数据展示 → 自定义定义」创建[事件级自定义维度](https://support.google.com/analytics/answer/14239696?hl=zh-Hans)。维度名称填「付费墙来源」，范围选「事件」，事件参数填 `paywall_source`。流量获取报表中的来源表示获客渠道，不能代替应用内入口。

在「探索」中用「付费墙来源」做行、事件名称做列、事件数做值，筛选 `paywall_viewed`、`purchase_started`、`purchase_succeeded`。若要看用户转化率，按同一入口过滤三个步骤，再做用户漏斗，避免把同一用户多次打开或跨入口购买混在一起。

## 付费墙来源

| paywall_source | 触发位置 |
| --- | --- |
| `onboarding` | 新手引导最后一页 |
| `settings` | 设置中的永久解锁 |
| `app_icon` | 设置 → 外观图标，点击锁定图标进入付费墙。切回默认图标或已解锁后直接切换不触发 |
| `widget_settings` | 设置中开启每日换插画、每日换金句或点击双图预览、小组件解锁提示卡 |
| `today_date_limit` | 今日翻页超出免费范围 |
| `date_link` | 打开受限日期链接，包括小组件跳转。链接本身不区分桌面、锁屏和其他调用方 |
| `favorites_limit` | 免费收藏达到 5 策上限或收藏页解锁横幅 |
| `comic_library` | 漫画书架或试读页内解锁全篇 |
| `today_detail_comic` | 今日详解中的漫画解锁 |
| `yearbook_detail_comic` | 年度册详解中的漫画解锁 |
| `favorites_detail_comic` | 收藏详解中的漫画解锁 |
| `yearbook_year` | 年度册选择年份 |
| `yearbook_month` | 年度册切换月份 |
| `yearbook_detail` | 年度册打开受限日期详解 |
| `playbook` | 锦囊首页的永久解锁入口 |
| `playbook_topic` | 未输入关键词时，专题内的永久解锁入口或受限条目 |
| `playbook_search` | 全局或专题内有关键词时的解锁入口或受限条目 |
| `playbook_detail_comic` | 锦囊详解中的漫画解锁 |
| `yearbook_search` | 旧版年度册检索入口，仅用于历史对照 |
| `share_template` | 日签工坊点击导出进阶模板 |
| `share_watermark` | 日签工坊点击导出无推广水印的日签，优先于模板来源 |
| `wallpaper_preview` | 壁纸预览超出免费范围 |
| `wallpaper_export` | 领完首张免费礼赠后请求导出壁纸 |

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

页面使用手动 `screen_view`，按屏幕名称查看。主标签为 `today`、`comics`、`playbook`、`wallpaper` 和 `settings`。锦囊内切至年度册仍记录 `yearbook`。其他页面为 `onboarding`、`paywall`、`favorites`、`widget_guide`、`today_reading_detail`、`yearbook_reading_detail`、`favorites_reading_detail` 和 `search_reading_detail`。

| 事件 | 含义与参数 |
| --- | --- |
| `onboarding_step_viewed` | 展示引导步骤，`step` 为 widget、reading、comic、wallpaper 或 full_access |
| `onboarding_skipped`、`onboarding_completed` | 跳过或完成引导。记录步骤及 `exit_reason`，分别为 skip、continue_free 或 unlocked |
| `today_previous_day_viewed`、`today_next_day_viewed` | 成功翻到前一天或后一天 |
| `date_link_opened`、`date_link_paywall_requested` | 日期链接获准打开或请求付费墙 |
| `yearbook_year_selected`、`yearbook_month_selected` | 实际切换年份或月份 |
| `widget_display_option_changed` | 用户修改小组件开关，`display_option` 为 `daily_artwork` 或 `daily_quote`，`enabled` 为 `yes` 或 `no` |
| `wallpaper_preview_changed`、`wallpaper_layout_changed` | 切换预览或排版 |
| `wallpaper_free_gift_used` | 首张免费高清壁纸经系统确认已保存或完成分享时记录一次。仅生成文件、取消或失败均不消耗额度 |
| `wallpaper_export_requested`、`wallpaper_export_ready`、`wallpaper_export_failed` | 点击导出、文件生成完成或生成失败。生成完成不代表已保存 |
| `wallpaper_saved_to_photos`、`wallpaper_share_completed` | 系统回调确认保存到相册或完成其他分享操作 |
| `wallpaper_share_cancelled`、`wallpaper_share_failed` | 分享取消或失败 |
| `daily_card_shared` | 分享或保存今日/详解日签成功 |
| `review_store_open_accepted` | 设置页手动点击评分跳转 App Store |
| `daily_reminder_enabled`、`daily_reminder_disabled` | 开启或关闭纯本地每日一策提醒 |
| `language_changed` | 应用内切换显示语言，`language` 为 system、zh-Hans、zh-Hant 或 en |
| `playbook_section_selected` | 顶部切换到 `section`，取值 `playbook` 或 `yearbook` |
| `playbook_topic_opened` | 进入专题，`scenario` 为 planning、negotiation、leadership、breakthrough、defense 或 insight |
| `strategy_searched` | 搜索词从空变为非空时记录一次，`scenario` 为专题标识或 all，不记录搜索词 |
| `playbook_result_tapped` | 点击结果，`scenario` 为专题标识或 all，`access` 为 open 或 locked，`origin` 为 playbook_topic 或 playbook_search |

壁纸排版、导出和分享事件的 `layout` 为 `original`（原稿排版）或 `artwork_only`（仅插画）。自定义事件不传阅读正文、收藏列表、具体日期、图片、交易凭证或用户 ID。

## 构建与隐私

- 主 App 使用 FirebaseAnalyticsCore。Info.plist 初始关闭采集，只有 Release 在启动时初始化并立即启用。Debug 不初始化、不上报、不打包配置。Widget 不链接 SDK。
- 关闭自动页面统计、IDFV 采集、广告网络注册和个性化广告信号。发布前核对 [Firebase 数据采集说明](https://firebase.google.com/docs/ios/app-store-data-collection) 与 App Store Connect 隐私信息，包含 SDK 自动处理的数据。
- Release 和 TestFlight 默认向正式配置上报。检查事件时应隔离测试流量。离线包校验不能证明后台已收数。
