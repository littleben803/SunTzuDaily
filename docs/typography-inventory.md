# 孙子兵法日历 App 字体

iPhone 与 iPad 共用 [SunTzuTheme.TypeScale](../ios-client/Packages/SunTzuDailyCore/Sources/SunTzuDailyCore/Theme/SunTzuTypeScale.swift)。[App 入口](../ios-client/Native/App/SunTzuDailyApp.swift) 注入主题和当前内容语言。[主题环境](../ios-client/Packages/SunTzuDailyCore/Sources/SunTzuDailyCore/Theme/SunTzuTheme.swift) 读取局部语言和动态字号。页面通过 `@Environment(\.sunTzuTheme)` 取得 `theme.type`，普通文字默认继承 `text`。

| 使用场景 | 随包资源 | 规则 |
| --- | --- | --- |
| 中文界面和阅读 | SourceHanSerifSC-Bold.otf | 思源宋体 SC，现有资源只有 Bold。用字号、间距与颜色区分层级 |
| 英文界面和阅读 | SourceSerif4.ttf | Source Serif 4 可变字体，按角色设置 400 至 700 字重，光学尺寸随字号限制在 8 至 60 |
| 日历数字、价格、步骤序号 | LibreBodoni.ttf | Libre Bodoni 可变字体，固定 700 |

## 字号与层级

基准值单位为 pt。App 的文字样式按角色使用 UIFontMetrics 缩放。英文列表示 Source Serif 4 字重。自绘画布独立按构图比例排字。

| 主题角色 | 基准值 | 英文字重 | 主要用途 |
| --- | ---: | ---: | --- |
| display | 30 | 700 | 引导大标题、两处付费标题 |
| heading | 24 | 700 | 一级页面标题、设置指南标题 |
| navigation | 18 | 600 | 设置二级标题、本地协议小标题 |
| subtitle | 17 | 600 | 小标题、漫画卡片、主操作、付费按钮 |
| text | 17 | 400 | 阅读正文、设置列表、付费权益、协议正文 |
| action | 15 | 600 | 分段按钮、年月、普通操作 |
| caption | 13 | 500 | 出处、星期、分组标题、日期说明 |
| note | 13 | 400 | 提示、版本、购买协议和恢复购买 |
| label | 12 | 600 | 底部标签和侧栏 |
| quote / compactQuote | 32 / 21 | 700 | 今日摘句、紧凑卡片、详情及收藏 |
| date / step | 34 / 17 | 数字 | 日历数字、指南序号 |
| price / priceStatus | 32 / 17 | 数字 / 500 | StoreKit 金额、加载与已解锁等状态 |

## 使用约定

- 年月、月日等混排调用 `dateText(_:role:)`。保留格式化结果，只切换日期数字的字体。
- 两处付费页都对原始 `displayPrice` 使用 `price(showingAmount:)`。保持币种符号和区域格式。加载、不可用和已解锁等文案采用当前语言的说明样式。
- 设置的本地协议按现有 HTML 的纯文本标题与段落排版，遇到其他标记或实体时回退到完整网页。Apple 在线许可协议、系统弹窗和系统菜单由各自的渲染器管理。
- SF Symbols 使用 `symbol`。引导示意图、壁纸和插画使用 `canvas`、`canvasNumber` 与固定画布尺寸。Widget 扩展保留既有布局和字重，由共享适配层调用同一套字体注册逻辑。
- Debug 下从「设置 → 调试 → SwiftUI 状态预览 → 字体」检查中英文标题、日期、示例价格、价格状态、摘句和正文。示例价格只用于核对字形。微调页的字号修改只影响当前预览。
