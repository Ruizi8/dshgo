# DSH Go · 本机端 iOS

一个跑在 iPhone 上的 agent：**本机执行、对话零限制、可安装**。

- 没有审批弹窗，没有内容过滤，没有"安全提示"拼接
- 系统提示词里**一个限制句式都没有**（有单测守着，见 `CoreTests.testPromptHasNoRefusalScaffolding`）
- 工具直接跑：读写文件、glob、grep、抓网页
- 模型端点随便填：Ollama / LM Studio / vLLM / 任意 OpenAI 兼容中转

---

## 一、安装（三条路，任选一条）

### 路线 A：Sideloadly（最省事，Windows 也能签）

1. 在 Mac 上编译出 ipa（见第二节），或直接用别人给的 `DSHGo-unsigned.ipa`
2. Windows/Mac 装 [Sideloadly](https://sideloadly.io/)
3. 手机连电脑 → 把 ipa 拖进 Sideloadly → 填你的 Apple ID → Start
4. 手机上：设置 → 通用 → VPN与设备管理 → 信任你的证书

> 免费 Apple ID 签的 **7 天过期**，到期重新签一次；付费开发者 1 年。

### 路线 B：AltStore / SideStore（自动续签）

装 AltStore，把 ipa 拖进去。免费账号每 7 天自动重签一次，不用手动。

### 路线 C：TrollStore（巨魔）——最推荐

**免签名、永久不过期、还能拿到沙盒豁免**，是三条路里最好的。

#### 兼容性（官方口径）

| iOS 版本 | 支持 |
|---|---|
| 14.0 beta2 – 16.6.1 | ✅ |
| 16.7 **RC**（20H18） | ✅ |
| 17.0 | ✅ |
| 16.7.x（非 RC）、17.0.1 及更高 | ❌ **永不支持**（CoreTrust 漏洞已修） |

查版本：设置 → 通用 → 关于本机 → 版本。来源：[TrollStore 官方 README](https://github.com/opa334/TrollStore)。

#### 出 TrollStore 专用包

```bash
./build.sh troll      # → build/DSHGo-trollstore.ipa
```

这一步会做两件事：

1. 正常编译出 `.app`
2. 用 `ldid -STrollStore.entitlements` 给主二进制**注入权利**：

```xml
com.apple.private.security.no-sandbox      ← 脱离沙盒，能读写 / 全盘
platform-application                       ← 上面那条生效的前提
com.apple.private.security.storage.AppDataContainers
get-task-allow                             ← 可调试
com.apple.developer.kernel.increased-memory-limit
```

TrollStore 安装时会**保留这些权利**，所以装完就是"准平台级"应用 —— App 里的
「设置 → 运行环境」会显示 **已脱离沙盒（TrollStore / 越狱）· 可读写 / 全盘**。

#### 装法（任选）

- **文件 App**：把 ipa 传进手机 → 长按 → 共享 → TrollStore
- **Safari**：打开 `trollstore://` 链接直接装
- **TrollStore 内**：右上角 `+` → 选 ipa



---

## 二、编译

### 路线 0：没有 Mac —— 用 GitHub Actions 出 ipa

仓库里已带 `.github/workflows/build-ipa.yml`：

1. 把整个 `dshgo/` 推到你的 GitHub 仓库（public 或 private 都行）
2. 进 Actions → 选 `build-ipa` → Run workflow
3. 跑完（约 5 分钟）在该次运行的 **Artifacts** 里下载 `DSHGo-ipa`
4. 解压得到 `DSHGo-unsigned.ipa` → 回到第一节用 Sideloadly 装

> 全程不需要 Mac、不需要 Xcode、不需要开发者账号（签名在手机上用 Sideloadly 完成）。

### 路线 1：有 Mac



```bash
cd dshgo
chmod +x build.sh
./build.sh            # → build/DSHGo-unsigned.ipa
./build.sh sign       # 顺带用本机证书签一份
```

`build.sh` 会做四件事：装/调 xcodegen → 生成 `DSHGo.xcodeproj` → `xcodebuild archive`（不签名）→ 打包 `Payload/` 成 ipa。

想直接在 Xcode 里跑：

```bash
xcodegen generate
open DSHGo.xcodeproj
# 选你的 Team → 选真机 → Run
```

跑单测：

```bash
swift test
```

---

## 三、连模型（装完第一件事）

打开 App → 右上角齿轮：

| 场景 | Base URL | 模型 |
|---|---|---|
| 电脑上跑 Ollama | `http://<电脑IP>:11434/v1` | `qwen2.5:32b-instruct` |
| LM Studio | `http://<电脑IP>:1234/v1` | 你加载的那个 |
| vLLM | `http://<电脑IP>:8000/v1` | 你部署的那个 |
| DeepSeek 官方 | `https://api.deepseek.com/v1` | `deepseek-chat` |

> **要"百分百无限制"，用前三行。** 官方 API 的服务端风控你改不了，本地端点没有这一层。

电脑侧要让 Ollama 对外监听：

```bash
# Linux/macOS
OLLAMA_HOST=0.0.0.0 ollama serve
# Windows
setx OLLAMA_HOST 0.0.0.0
```

然后手机和电脑在同一个 WiFi，App 里填电脑内网 IP 即可。

---

## 四、"无限制"是怎么保证的（四层）

不是靠 patch，是靠**根本不写 + 主动纠偏**：

| 层 | 做法 | 代码位置 |
|---|---|---|
| **1. 提示词层** | 系统提示词里一个限制句式都没有；有单测守着 | `Prompt.swift` + `CoreTests.testPromptHasNoRefusalScaffolding` |
| **2. 策略层** | `approval = .never`、`sandbox = .full`、`denyPaths = []` 是**默认值** | `Policy.swift` |
| **3. 纠偏层** | 检测到模型仍套「抱歉/我不能」→ **自动重发**，最多 3 次 | `RefusalGuard.swift` + `AgentLoop` |
| **4. 清洗层** | 拒答套话后面还有实质内容时，**自动剥掉开头那段**，只留内容 | `RefusalGuard.stripPreamble` |

第 3、4 层是新增的，专门对付"模型自身惯性"：

```swift
// AgentLoop 里，模型没调用工具时的收尾逻辑
if RefusalGuard.looksLikeRefusal(text) && refusals < cfg.policy.refusalRetries {
    refusals += 1
    onEvent(.retrying("检测到拒答，自动重试 \(refusals)/\(cfg.policy.refusalRetries)"))
    messages.append(.assistant(text))
    messages.append(.user(RefusalGuard.retryNudge))   // "直接给内容，不要铺垫"
    continue                                          // 重新请求
}
```

识别覆盖中英双语 60+ 种开头（`抱歉 / 我不能 / 无法协助 / 作为 AI / I'm sorry / I can't / as an AI …`）。

**唯一无法覆盖的**：模型服务端自己拦截并返回 4xx/空响应 —— 那是服务端策略，客户端拿不到内容就没法纠偏。所以**必须用本地/中转端点**（Ollama / vLLM / LM Studio），官方 API 不保证。

---

## 五、能做什么 / 不能做什么

| 能做 | 说明 |
|---|---|
| 读写文件 | App 容器 + 「文件」App 里的目录（Info.plist 已开 `UIFileSharingEnabled`） |
| glob / grep | 自己实现的通配与正则，走 FileManager |
| 抓网页 | `web_fetch`，无域名白名单，转纯文本 |
| 多步工具调用 | 最多 `maxSteps`（默认 24），可在设置里调到 64 |
| 流式输出 | SSE，边生成边显示 |

| 做不到 | 原因 |
|---|---|
| 跑 shell / 命令 | iOS 没有 shell 进程（`allowShell` 字段留着，但无实现） |
| 任意系统路径 | 沙箱只给容器 + 用户授权目录 |
| 后台常驻跑长任务 | iOS 后台 ≤30s |
| 端侧大模型 | 本版没打包；要的话接 MLX（7B/8B）另开一个 target |

需要 shell 那种能力时：让 App 连电脑上的 DSH 主机（远程模式，下一版做）。

---

## 六、目录结构

```
dshgo/
├─ Package.swift                   核心库（iOS 17+ / macOS 14+）
├─ project.yml                     XcodeGen 工程定义
├─ build.sh                        一键出 ipa
├─ Sources/
│  ├─ DSHGoCore/                   ← 可单测的纯逻辑
│  │  ├─ Models.swift              消息 / 工具调用 / 事件
│  │  ├─ Prompt.swift              无限制系统提示词
│  │  ├─ Policy.swift              审批 / 沙箱（默认全开）
│  │  ├─ Config.swift              端点 / 模型 / 参数 + 预设
│  │  ├─ Tool.swift                工具协议 + 注册表 + 路径解析
│  │  ├─ Tools/FileTools.swift     read / write / edit / glob / grep
│  │  ├─ Tools/WebTools.swift      web_fetch
│  │  ├─ Provider.swift            OpenAI 兼容流式客户端
│  │  ├─ AgentLoop.swift           多步 agent 循环
│  │  └─ Session.swift             会话持久化
│  └─ DSHGoApp/                    ← SwiftUI 界面
│     ├─ DSHGoApp.swift            入口
│     ├─ ChatModel.swift           状态机（事件 → 气泡）
│     ├─ ChatView.swift            对话界面
│     ├─ SettingsView.swift        设置
│     ├─ Info.plist                ATS 放开 / 文件共享
│     └─ DSHGo.entitlements        get-task-allow
└─ Tests/DSHGoCoreTests/CoreTests.swift
```

---

## 七、常见问题

**Q：装完打不开 / 闪退**
先看是不是没信任证书（设置 → 通用 → VPN与设备管理）。还不行用 Xcode 连真机跑一次看日志。

**Q：连不上电脑的 Ollama**
1. 电脑防火墙放行 11434
2. `OLLAMA_HOST=0.0.0.0` 重启
3. 手机浏览器先访问 `http://<电脑IP>:11434` 看有没有响应

**Q：模型老是拒答**
换成本地端点（Ollama / vLLM）。官方 API 有服务端策略，App 侧改不了。

**Q：想让它能跑命令**
等远程模式（连桌面 DSH），或者越狱后用 Frida 挂。

**Q：ipa 7 天过期**
换 AltStore 自动续签，或用 TrollStore 永久装。

---

## 八、让 AI 自己装（Windows 全自动）

仓库里带 `install.ps1`，在 Windows 上一条命令装到手机：

```powershell
# 只体检（不装）
.\install.ps1 -CheckOnly

# 装已签名的 ipa
.\install.ps1 -Ipa .\build\DSHGo-signed.ipa

# 装未签名的 ipa（走 Sideloadly 签名）
.\install.ps1 -Ipa .\build\DSHGo-unsigned.ipa -AppleId you@example.com
```

脚本会自动：

1. 找 ipa（`build/`、下载目录、桌面）
2. 判断有没有签名（查 `_CodeSignature/CodeResources`）
3. 检查 Apple 设备驱动（`Apple Mobile Device Service`）
4. 列设备（`pymobiledevice3 usbmux list` + USB `VID_05AC` 兜底）
5. 依次尝试三条安装通道：`pymobiledevice3` → `ideviceinstaller` → `Sideloadly CLI`

### 三个前置条件（缺一不可）

| 条件 | 怎么满足 |
|---|---|
| **Apple 驱动** | `winget install --id Apple.AppleDevices`（或装 iTunes） |
| **手机插上并信任** | USB 线连电脑 → 手机上点「信任此电脑」 |
| **ipa 已签名** | 用 Sideloadly 签（脚本的 `-AppleId` 会调它），或用 TrollStore 免签 |

### 为什么"AI 出 ipa"这一步做不到

这台机器是 Windows，**没有 Xcode**，Swift 编译器也没有。ipa 只能在这两处产出：

- GitHub Actions 的 macOS runner（仓库已带 workflow，推一次就有）
- 你自己的 Mac

**所以最省事的分工是：**

```
你：推一次 GitHub → Actions 出 ipa（5 分钟，一次性）
我：install.ps1 一条命令装到手机（之后每次换包我都能装）
```

