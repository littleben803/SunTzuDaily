# SunTzuDaily 协作约定

- 默认中文沟通，按明确范围分阶段实施，说明变更、验证结果和剩余风险。
- 只维护孙子兵法日历的 iOS/iPadOS App、iOS Widget 和本地 Swift Package，不添加 macOS target。
- 主 App、Widget、App Group、日期链接及内购标识见 docs/product-and-engineering.md。不得读取其他项目的用户数据、购买权益或服务配置。
- docs/temporary-assets.md 列出的素材及数据库是迁移占位。正式内容替换与数据模型调整单独规划，保留原始资料和许可。构建通过不能代替内容、授权或发行验收。
- 未经确认不接入统计、账号、远程服务或新依赖，不改变付费边界，不迁入其他应用的设计归档、商店导出和实验。
- 不提交签名资产、密钥、证书、模型、构建产物或本地缓存。结束前检查 git status。
- **字体子集化维护规则**：随包字体 `ios-client/Native/Resources/Theme/fonts/SourceHanSerifSC-Bold.otf` 与 `SourceSerif4.ttf` 为子集化产物，完整母版保留在 `docs/fonts/masters/`（禁止删除或原地覆盖母版）。后续每次新增或修改语录、解读、漫画文案或 UI 字符串后，必须运行 `python3 scripts/rebuild_font_subsets.py --check`，如有缺字需立即运行 `python3 scripts/rebuild_font_subsets.py` 重建。
- **锦囊静态索引维护规则**：每次发现或实施内容新增、删除、修改或排序调整，以及变更专题分类、试读顺序、简繁转换或搜索归一化规则时，必须执行 `python3 scripts/rebuild_playbook_indexes.py` 重新生成专题索引及简中、繁中、英文全文搜索索引，再执行 `python3 scripts/rebuild_playbook_indexes.py --check`。构建交付前检查必须通过，索引与对应内容一并维护。禁止手改 `ios-client/Native/Resources/DailyArtwork/Playbook/` 下的生成文件。生成失败时先修复源数据或脚本，不得沿用过期索引交付。
- **评分引导规范**：应用内评分仅调用原生 `@Environment(\.requestReview)`（14 天冷却、单版最多 2 次；常规轨为首日深读 ≥ 2 篇或 24h 回访，愉悦轨覆盖付费后首次深体验、日签分享、壁纸存相册、完读漫画、深读后收藏 ≥ 3 策；iPhone 与 iPad 均生效；设置页信息区首位保留 `id6847990068` 手动入口），严格遵守 App Store 审核指南 5.6.1。
