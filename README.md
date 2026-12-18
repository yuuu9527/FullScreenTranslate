# 全屏翻译 5.4.11

全屏 OCR 翻译：**Apple Vision 在设备本地识字**，再把每段 OCR 文字按原始屏幕位置覆盖显示成译文。不会上传屏幕截图或图片。

## 5.4.11 视觉精简

- 删除“分屏翻译”设置和左右分栏实现，只保留全屏原位译文。
- 译文块改为贴近原文字框的半透明黑色背景、白色字体，缩小边距和最小高度，避免块之间挤成一片。
- 设置里的图标改成小尺寸的全屏翻译图标（29pt），不再使用鱼形占位图。

## 5.4.10 直接展开

- OneStepX 默认仍使用 `yufullscreentranslate://translate`；翻译完成后自动展开原屏幕译文层，不再停在需要手动点击“展开”的紧凑结果卡片。
- 只有显式使用 `yufullscreentranslate://translate?mode=float` 才显示紧凑浮窗。
- URL scheme 注册/诊断程序继续保留作后台备用，但已添加隐藏标签，不显示在桌面；用户不需要打开它。

## 5.4.9 签名兼容修复

- 百度请求先按用户提供且已验证可工作的 TrollTranslate 参考实现，对完整 OCR 文本（多行以换行连接）计算 `MD5(AppID + q + salt + SecretKey)`。
- 若长文本收到 `54001`，仅重试一次百度文档中的长文本签名形式（前 10 字符 + 长度 + 后 10 字符）；短文本不会重复请求。
- 重试仍失败时会返回错误；这项源码/CI修复不等于真机端到端已验收。

## 隐私与联网

- 屏幕截图只在 SpringBoard 进程内存中短暂处理，用于本机 Vision OCR；不会保存进照片或写入文件。
- 设置里的“允许发送OCR文字到百度翻译”默认关闭。只有用户主动开启后，屏幕内容中的 OCR 文字（连同 API 请求所需参数）才会通过 HTTPS 发给百度通用文本翻译 API；关闭时阻止网络翻译请求，不发送截图或图片。
- 译文由百度云端生成，因此启用后 OCR 文本会离开设备。请勿在敏感画面使用，除非你接受该文字发送到百度。
- 需要自行配置百度翻译 App ID 与 Secret Key，并在百度控制台开通“通用文本翻译 API（标准文本翻译）”产品权限。旧的图片翻译权限不能替代。凭证由现有 Preferences 配置机制保存在设备偏好文件；本仓库不含任何凭证。

## 使用

1. 安装 Roothide 版本并注销/重启 SpringBoard。
2. 打开“设置 → 全屏翻译”，启用插件，填写百度文本翻译凭证；确认隐私说明后，手动开启“允许发送OCR文字到百度翻译”。默认目标为中文。
3. 在 OneStepX 新建“打开 URL”动作，填 `yufullscreentranslate://translate`；翻译完成后会直接自动展开，在原文字位置显示译文，不用再点击“展开”。仅想要紧凑浮窗时才使用 `yufullscreentranslate://translate?mode=float`。
4. 全屏结果页可切换原文/译文、复制文字或点“完成”关闭；紧凑浮窗模式仍可手动点“展开”。URL 注册备用程序已隐藏图标，不需要手动启动。

## 限制

- 本插件只在屏幕截图里可被 Vision 识别的文字区域中放置覆盖框。排版很密或原文/译文长度差异很大时，可能缩小字体、截断或框位有偏差；它不会对底图进行内容修复或智能重绘。
- 原文字会由实色底遮挡，不会做背景修补；复杂纹理背景下会看到浅色矩形。
- 系统/应用可能把密码、安全内容、DRM 画面或部分系统 UI 排除在截图之外；识别不到就无法翻译。
- 截图依赖 SpringBoard 中的私有显示截图符号 `_UICreateScreenUIImage`；若系统中不可用、调用异常或图像比例不匹配，插件会停止并提示，不创建覆盖层。系统升级后仍需真机验证，且安全画面可能被系统排除。
- OneStepX URL 默认使用 `yufullscreentranslate://translate`，翻译完成即自动展开全屏原位译文；只有 `?mode=float` 会停在紧凑浮窗。URL 注册程序保留以确保系统能解析 scheme 和提供故障诊断，但桌面图标隐藏，正常不需要打开。

## 开发与构建

- 包 ID：`com.yu.fullscreentranslate`（保持旧包身份以便升级）。
- 最低部署：iOS 15.0；编译 SDK：iPhoneOS 16.5；构建方案：仅 Roothide。
- 默认可用 `sh build.sh`，等价于 Roothide 构建；其他构建方案会明确拒绝。
- GitHub Actions 从 `control` 读取基础版本 `5.4.11`，再附加 run number；修复分支手动触发只构建并上传 artifact，不创建 Release。
- 构建在 macOS/Xcode 环境中使用 Homebrew `ldid`，签名后必须包含 iOS 可加载的扩展 CodeDirectory（v0x20400 或更高）和 SHA-256 页哈希；CI 对主插件、设置面板与 URL 注册入口逐架构检查。
- URL 入口覆盖 OneStepX 的 SpringBoard 转发和 UIApplication/LaunchServices/快捷指令调用；若未被 Hook 拦截，系统会启动可见的 URL 诊断 App，显示“请求到达但未消费”，而不是静默退出。`yufullscreentranslate://diagnose` 可单测 scheme 注册。诊断 App 不截屏、不识别、不联网。真实宿主注入仍需设备验证。
- 本机静态检查不代表 Theos CI 编译通过，也不代表真机截图/注入/百度凭证已验收。
- 2026-12-17：用户反馈旧 5.3.0-4 的设置面板 arm64e 可执行文件被 iOS dyld 报 `code signature invalid`。新构建调整签名工具链并加强 CodeDirectory 验收；在新 CI 包和真机复测前，不把旧包视为已修复。

百度接口参考：
- [通用文本翻译 API 接入文档](https://api.fanyi.baidu.com/product/113)
- [官方常见问题](https://api.fanyi.baidu.com/product/114)（多段文本以换行分隔）
