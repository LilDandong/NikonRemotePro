# Z6II Remote iOS 应用构建与 IPA 导出指南

本指南详细说明了如何配置 Bundle ID、开发者签名、编译 Archive 以及导出最终可安装的 iOS `.ipa` 包。

---

## 1. 当前环境无法直接生成签名 IPA 包的原因

在当前的沙盒/命令行环境中，**无法直接打包并签名出可安装到真实 iOS 设备上的 `.ipa` 文件**，原因如下：

1. **环境缺失完整 Xcode.app 构建链**：
   当前系统的激活路径为 `/Library/Developer/CommandLineTools`（Command Line Tools），缺少完整 iOS SDK 的编译器框架、签名元数据和 `xcodebuild -exportArchive` 导出插件。
2. **缺失 Apple 开发者私钥与证书 (Developer Certificate)**：
   iOS 应用的包签名（`codesign`）需要匹配在 Apple Developer 平台注册的**私钥证书 (.p12)** 和**Provisioning Profile 描述文件**。
3. **安全与设备注册限制**：
   即便不使用收费的 Apple Developer 账号，免费账号的个人签名也需要将设备的 UDID 写入描述文件，并与当前 Mac 本地 Keychain 中的私钥绑定。

---

## 2. 在个人 Mac 上使用 Xcode 导出 IPA 的完整步骤

请按照以下步骤，使用您自己的 Apple Developer 账号（免费或付费均可）在 Xcode 中编译并导出 IPA。

### 第一步：用 Xcode 打开项目
在 Finder 中找到工程目录并双击打开：
```bash
open Z6IIRemote.xcodeproj
```

### 第二步：配置 Bundle ID 与签名证书 (Signing & Capabilities)
1. 在 Xcode 左侧导航栏点击最顶部的 **Z6IIRemote** 工程节点。
2. 在主窗口选中 **Z6IIRemote** Target，切换到 **Signing & Capabilities** 标签页。
3. 勾选 **Automatically manage signing**（自动管理签名）。
4. 在 **Team** 下拉菜单中选择您的 **Apple Developer Team**（或个人 Apple ID 账号）。
5. 在 **Bundle Identifier** 中确认或修改为您的专属标识（例如：`com.yaobig.dayao.z6iiremote`）。

> [!NOTE]
> 如果您使用的是免费 Apple ID，确保连接了手机并信任了开发者证书。

---

### 第三步：编译打包 (Archive)
1. 在 Xcode 顶部设备选择菜单中，将目标设备从“iOS 模拟器”切换为 **Any iOS Device (arm64)** 或您已连接的真实 iPhone 设备。
2. 点击菜单栏 **Product** -> **Archive**。
3. Xcode 将自动进行 Release 模式下的全局代码编译、资产打包及代码签名。
4. 编译完成后，Xcode 会自动弹出 **Organizer** 窗口。

---

### 第四步：导出 IPA (Export App)
1. 在 Organizer 窗口中，选中刚刚生成的 Archive 纪录，点击右侧的 **Distribute App** 按钮。
2. 选择分发方式：
   - **Development**：用于已在开发者账号注册 UDID 的设备调试安装。
   - **Ad-Hoc**：用于内部测试。
   - **App Store Connect**：提交至 TestFlight 或 App Store 发布。
3. 点击 **Next**，保持默认的“Re-sign with automatic signing”配置。
4. 导出完成后，选择本地文件夹保存，您将获得包含 `Z6IIRemote.ipa` 的最终文件夹。

---

## 3. 本地构建与代码格式校验

如需在命令行验证 Swift 代码及结构，可使用：
```bash
# 验证 Swift 源文件语法
swiftc -parse Z6IIRemote/App/*.swift Z6IIRemote/Core/*.swift Z6IIRemote/Models/*.swift Z6IIRemote/ViewModels/*.swift Z6IIRemote/Views/*.swift
```
