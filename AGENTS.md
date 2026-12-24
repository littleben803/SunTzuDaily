# SunTzuDaily 协作约定

- 默认中文沟通，按明确范围分阶段实施，说明变更、验证结果和剩余风险。
- 只维护孙子兵法日历的 iOS/iPadOS App、iOS Widget 和本地 Swift Package，不添加 macOS target。
- 主 App、Widget、App Group、日期链接及内购标识见 docs/product-and-engineering.md。不得读取其他项目的用户数据、购买权益或服务配置。
- docs/temporary-assets.md 列出的素材及数据库是迁移占位。正式内容替换与数据模型调整单独规划，保留原始资料和许可。构建通过不能代替内容、授权或发行验收。
- 未经确认不接入统计、账号、远程服务或新依赖，不改变付费边界，不迁入其他应用的设计归档、商店导出和实验。
- 不提交签名资产、密钥、证书、模型、构建产物或本地缓存。结束前检查 git status。
- **字体子集化维护规则**：随包字体 `ios-client/Native/Resources/Theme/fonts/SourceHanSerifSC-Bold.otf` 与 `SourceSerif4.ttf` 为子集化产物，完整母版保留在 `docs/fonts/masters/`（禁止删除或原地覆盖母版）。后续每次新增或修改语录、解读、漫画文案或 UI 字符串后，必须运行 `python3 scripts/rebuild_font_subsets.py --check`，如有缺字需立即运行 `python3 scripts/rebuild_font_subsets.py` 重建。
- **评分引导规范**：应用内评分仅调用原生 `@Environment(\.requestReview)`（14 天冷却、单版最多 2 次、首日深读 ≥ 2 篇或 24h 回访，设置页信息区首位保留 `id6847990068` 手动入口），严格遵守 App Store 审核指南 5.6.1。
