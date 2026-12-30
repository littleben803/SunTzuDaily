# 占位资源与发行前检查

## 今日卡片与壁纸

主 App 按月日从 `DailyArtwork/StrategyPortraits/index.json` 取金句、出处、画面及各自排版。今日卡片、壁纸、Widget 和设置预览共用宿主 App 内的 366 张原尺寸 AVIF 手绘（CRF 38）。全年按验收表对应月日，2 月 29 日为 Q060，3 月 1 日始终为 Q061。卡片和收藏直接使用 Q001 至 Q366。平年跳过 Q060。开发版升级后清除旧收藏，不做 ID 转换。今日卡片按语言显示简体中文、繁体中文或英文译文。

正式 AVIF 和索引随工程维护，日常构建无需导入原图。`Brand.xcassets/StrategyComics` 中的 2,017 格漫画采用 AVIF CRF 42，长边最大 1080 px，等比缩小，窄图不放大。保留原有数据集名称和漫画索引（`StrategyIndex.dataset/index.zlib`）。

## 高清原图归档

本机仅保留正式图片对应的 2,383 份源文件，合计 2,333,544,208 字节。仓库根目录下的 `.asset-backups/hd-originals/` 由 Git 忽略，不随 App 打包。换机器或清理工作区前请单独保留该目录，`git clean -x` 会清除忽略的文件。

| 相对归档目录的路径 | 内容 |
|---|---|
| `StrategyPortraits/Q001-V.png` 至 `Q366-V.png` | 366 张今日手绘原始 PNG |
| `StrategyComics/<分镜 ID>.jpg` | 2,017 张转码前的漫画源 JPG，保留原有分辨率 |
| `index.tsv` | 按月日、Q 编号、漫画页 ID 或分镜 ID 查原始尺寸、原图路径、工程路径和两份哈希 |
| `SHA256SUMS` | 在归档目录运行 `shasum -a 256 --quiet -c SHA256SUMS` 检查原图完整性 |

手绘索引中的 `sha256` 对应原始 PNG，`avifSHA256` 对应随包 AVIF。需要从同级 `SunTzuDaily-Content` 更新索引时，在仓库根目录运行 `python3 ios-client/Scripts/import_strategy_portraits.py`。原图变更时，传入 `--avif-archive <已确认的转码输出目录>`，其中需包含 `manifest.json` 和 `DailyArtwork/StrategyPortraits/`。脚本核对原图及转码哈希，不向资源目录写入 PNG。

两种导入方式都需要现有的 `StrategyPortraits/index.json`。脚本按 `sourceID` 匹配金句，核对中文原文、出处和标题后，保留 `quoteEn`、`sourceEn` 和 `titleEn`。如果原文有变、译文缺失或英文金句重复，脚本会在写入前停止。请先核对并更新相应的双语条目。

归档校验只比对手绘和漫画。引导页海滩背景 `IntroBeach` 与 Widget 固定背景 `WidgetBeautyStratagem` 单独核对工程文件和编译后的资源大小。

## 日历数据与品牌素材

- 主 App、Widget 和引导示例直接读取同一份兵法索引。索引以 Q 编号为键，记录月日、金句、出处、插画信息和可选的漫画入口。插画文件按 Q 编号命名。
- 详情按金句的 `sourceID` 读取 `StrategyPortraits/readings.json` 中的双语古义、今读和案例。漫画关联不影响解读。
- `DailyArtwork/` 只包含两份索引与 366 张 AVIF。今日、年度册、收藏和壁纸直接使用兵法卡片。引导页使用兵法插画和金句，保留设备外框。主题字体及许可随包保留。旧占位图使用的纸张纹理归档在本机 `.asset-backups/retired-wallpaper/Decor.xcassets/`，不再打包。
- 「远望」图标使用 `AppIconChinese` 中的 1024 × 1024 不透明 PNG。红色日历页眉下是孙武线描，束发带与单侧衣领沿用日历红，右侧交襟留白。
- 中英文共用 `Native/Resources/LaunchScreen.storyboard`，底色为 sRGB `#FDF5EA`。系统按语言从 `zh-Hans.lproj`、`zh-Hant.lproj` 或 `en.lproj` 加载独立的 `OpeningVerse.png`（1200 × 1320）和 `OpeningSignature.png`（960 × 144）。中文竖排「兵者，诡道也。」，英文横排「Warfare rests on deception.」。开屏不读取 App 内的语言设置，显示时长由系统决定，SwiftUI 直接进入引导页或首页。
- 原版矢量稿本地归档于 `.asset-backups/launch-screen-vectors/`。更新时按原始画布的 3 倍分辨率导出透明 PNG，做无损压缩。保留独立文件以避免覆盖安装后系统启动快照出现空白。验收时在同一台模拟器上从旧版覆盖安装，检查冷启动录屏中的引文和署名，中英文分别验证。

## 发布前

1. 核对经典原文、篇章、双语解读、出处和授权。
2. 核对应用图标、开屏、App、Widget、壁纸和商店素材的图片使用许可。检查日期及不同尺寸下的图文对应关系。
3. 结合最终功能复核中英文协议草稿、隐私说明、正式生效日期、商店元数据及付费权益。
4. 完成真机签名、共享容器、Widget 和 Sandbox 验证后再评估发行条件。
