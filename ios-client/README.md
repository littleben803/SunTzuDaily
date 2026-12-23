# Sun Tzu Daily 客户端

使用 Xcode 打开 `SunTzuDaily.xcodeproj`，运行 `SunTzuDaily-iOS`。该方案内嵌 `SunTzuDailyWidget-iOS`，两个目标均使用本地 `Packages/SunTzuDailyCore`。部署目标为 iOS/iPadOS 17。

Debug 不需要 Firebase 配置，也不初始化 SDK。Release 需要将本应用的配置放到 `Native/Configuration/GoogleService-Info.plist`，该文件由 Git 忽略。Release 启动时自动开启统计，包含 TestFlight 和本地运行的 Release。参见[埋点说明](../docs/analytics.md)。

在仓库根目录执行单元测试、无签名模拟器构建和包校验。

```sh
set -e
swift test --package-path ios-client/Packages/SunTzuDailyCore
derived="$(mktemp -d)"
for config in Debug Release; do
  xcodebuild -project ios-client/SunTzuDaily.xcodeproj \
    -scheme SunTzuDaily-iOS -configuration "$config" \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO build
  python3 ios-client/Scripts/verify_migration_bundle.py \
    "$derived/Build/Products/$config-iphonesimulator/SunTzuDaily.app"
done
```

校验脚本检查手绘 AVIF、漫画数据集与打包结果。本机可额外传入 `--reference .asset-backups/hd-originals`，核对 2,383 对高清原图和工程 AVIF 的哈希。日常构建不依赖备份或其他仓库，图片规格和导入流程见[资源说明](../docs/temporary-assets.md)。

调试时可从设置测试引导、语言及解锁后的界面。调试解锁只用于预览，正式交易另行通过 Sandbox 验证。真机运行需要两个 App ID 均关联项目专用 App Group，并具备有效签名。
