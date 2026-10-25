# 九键滑行输入法

一款 iOS 拼音九键输入法，支持**手指连续划过多个键**的滑行输入，也支持普通点击输入，两者可以混用。

- **完全离线**：不申请「完全访问」，iOS 因此禁止键盘联网，输入内容不会离开手机
- **无任何联网、统计、广告代码**
- 词库：Google 拼音输入法开源词库，6.5 万词条（Apache-2.0，见 [NOTICE](NOTICE)）

## 用法

| 操作 | 说明 |
|---|---|
| 点击 | 和普通九键一样，逐个点拼音所在的键，比如 你好 = 6 4 4 2 6 |
| 滑行 | 按住第一个字母所在的键，依次划过后面字母所在的键，在最后一个键上松手。同一个键上的连续字母不用重复：shi 只要 7→4，nihao 是 6→4→2→6 |
| 一笔一个字或一笔一个词 | 都行。逐字滑更准，整词滑更快 |
| 左侧栏 | 输入时会显示可能的首字拼音，点一下就只看这个拼音的候选 |
| 候选栏右侧箭头 | 展开全部候选 |
| 分词 | 点击输入时用来分隔音节，比如 xi'an |
| 空格 / 确定 | 空格上屏首选词，「确定」上屏拼音字母 |

选过的词会记在本机，用得越多排得越靠前。

## 目录结构

```
Packages/T9Core/     核心引擎（纯 Swift，不依赖 UIKit，带单元测试）
  Keypad.swift         按键与坐标
  Lexicon.swift        词库加载与索引
  GlideDecoder.swift   滑行轨迹 → 按键序列（模板匹配）
  Composer.swift       点击/滑行混合输入 → 候选词
  UserHistory.swift    常用词学习
Keyboard/            键盘扩展（UIKit 界面、触摸与滑行识别）
App/                 主应用（开启说明、试用输入框）
tools/               词库转换脚本、滑行算法的 Python 模拟与调参
project.yml          XcodeGen 工程描述（CI 中生成 .xcodeproj）
.github/workflows/   GitHub Actions：跑测试、编译出未签名的 IPA
```

## 在没有 Mac 的情况下装到自己的 iPhone

### 第 1 步：用 GitHub 云端编译

1. 在 GitHub 新建一个**私有**仓库（例如 `jiujian-ime`）
2. 把本目录推上去：
   ```bash
   git init && git add . && git commit -m "init" && git branch -M main
   git remote add origin https://github.com/<你的用户名>/jiujian-ime.git
   git push -u origin main
   ```
3. 打开仓库的 **Actions** 页，等 `Build` 跑完（约 5–10 分钟），在页面底部的 Artifacts 里下载 `JiuJian-unsigned-ipa`，解压得到 `JiuJian-unsigned.ipa`

私有仓库每月有免费的 Actions 额度；macOS 机器按 10 倍计时，正常使用够用。

### 第 2 步：在 Windows 上签名并安装

用 [Sideloadly](https://sideloadly.io)（第三方工具）：

1. 安装 iTunes（**官网版**，不是微软商店版）和 Sideloadly
2. iPhone 用数据线连电脑，点「信任此电脑」
3. 打开 Sideloadly，把 IPA 拖进去，填写 Apple ID，点 Start
4. iPhone 上：**设置 → 通用 → VPN 与设备管理** 里信任你的 Apple ID；iOS 16 以上还要在 **设置 → 隐私与安全性** 打开**开发者模式**
5. **设置 → 通用 → 键盘 → 键盘 → 添加新键盘 → 九键滑行**（不用开完全访问）

> 注意
> - Sideloadly 需要登录 Apple ID，建议**专门注册一个小号**来签名，不要用主账号
> - 免费 Apple ID 签的应用 **7 天后失效**，需要重新用 Sideloadly 签一次（数据不会丢）
> - 如果开通了 Apple 开发者账号（99 美元/年），签名有效期为 1 年，也可以用 TestFlight 安装

## 以后上架 App Store 还需要

1. Apple 开发者账号（个人 99 美元/年）
2. 把 `project.yml` 里的 `com.jiujian.glide` 换成你自己的 Bundle ID
3. 补上 App 图标（1024×1024）和截图
4. 隐私标签选「不收集任何数据」
5. 在中国大陆区上架需要先完成 **APP 备案**（工信部要求，通过云服务商或接入商办理）
6. 在 GitHub Actions 里配置签名证书，实现自动上传 TestFlight / App Store

## 开发

```bash
# 重新生成词库（原始文件来自 AOSP PinyinIME 的 jni/data/）
python tools/build_dict.py rawdict_utf16_65105_freq.txt Packages/T9Core/Sources/T9Core/Resources/dict.txt

# 滑行算法准确率模拟（不需要 Mac）
python tools/glide_sim.py Packages/T9Core/Sources/T9Core/Resources/dict.txt

# 核心引擎单元测试（需要 Swift 工具链）
swift test --package-path Packages/T9Core
```

## 当前版本还没有的功能

- 英文输入模式（暂时用地球键切到系统英文键盘）
- 上滑输入数字
- 自造词、整句联想
- 设置页（键盘高度、按键音等）
