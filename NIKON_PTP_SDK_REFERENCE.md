# 尼康 Z 系列相机 PTP/IP 与 Remote SDK 官方技术开发参考指南

> 本文档由开发者与 AI 模型基于尼康官方原厂 SDK（`S-SDKZ-200BF-ALLIN.zip`、`Z 6_2UsbMtpE_02.pdf` 官方协议全书、`Maid3.h`、`Maid3d1.h`、`libgphoto2`）系统研读、实践抓包与真机验证后整理，旨在为后续维护、跨模型接力与二次开发提供权威的技术基准。

---

## 目录
1. [系统通信架构与 PTP/IP 网络规范](#1-系统通信架构与-ptpip-网络规范)
2. [PTP/IP 双通道握手与数据阶段状态机](#2-ptpip-双通道握手与数据阶段状态机)
3. [尼康 Z 系列原厂核心 OpCodes 指令全集](#3-尼康-z-系列原厂核心-opcodes-指令全集)
4. [LiveView 实时取景流官方规范与解码](#4-liveview-实时取景流官方规范与解码)
5. [机身属性代码与参数转换对照表 (DeviceProperties)](#5-机身属性代码与参数转换对照表-deviceproperties)
6. [SD 卡媒体库扫描与缩略图拉取规范](#6-sd-卡媒体库扫描与缩略图拉取规范)
7. [核心避坑指南与架构原则 (Crucial Pitfalls & Best Practices)](#7-核心避坑指南与架构原则-crucial-pitfalls--best-practices)

---

## 1. 系统通信架构与 PTP/IP 网络规范

尼康微单（Z6II、Z7II、Z8、Z9、Z5、Z30、Z50、Zfc 等）在通过 Wi-Fi 热点连接手机时，采用基于 **ISO 15740 (PTP/IP)** 的网络通信协议。

- **默认网络地址**：相机热点 IP 为 `192.168.1.1`，端口为 `15740`；
- **网络框架推荐**：iOS 必须使用 `Network.framework` 的 `NWConnection`，并做如下底层 TCP 调优：
  ```swift
  let tcpOptions = NWProtocolTCP.Options()
  tcpOptions.enableKeepalive = true
  tcpOptions.keepaliveIdle = 10
  tcpOptions.noDelay = true // 禁用 Nagle 算法，消除网络封包等待
  
  let params = NWParameters(tls: nil, tcp: tcpOptions)
  params.prohibitExpensivePaths = false
  params.prohibitedInterfaceTypes = [.cellular] // 禁用蜂窝降级，防止 iOS 路由冲突
  params.serviceClass = .interactiveVideo // 提升流媒体数据优先级
  ```

---

## 2. PTP/IP 双通道握手与数据阶段状态机

### 2.1 双通道握手流程 (严格按序)
1. **Command 通道建立**：
   - 客户端连接 `192.168.1.1:15740`；
   - 客户端发送 `InitCommandRequest (Type 1)`，携带 GUID 和客户端名称；
   - 相机响应 `InitCommandAck (Type 2)`，返回 `ConnectionNumber`。
2. **Event 通道建立**：
   - 客户端新建 TCP 连接到 `192.168.1.1:15740`；
   - 客户端发送 `InitEventRequest (Type 3)`，携带刚刚获得的 `ConnectionNumber`；
   - 相机响应 `InitEventAck (Type 4)`；
   - **核心要点**：必须在 Event 通道持续调用 `receive` 监听相机的异步通知，否则相机固件会在 5~10 秒后发送 TCP RST 断开整个连接。

### 2.2 PTP/IP 报文类型代码 (PTPIPType)
| Type 值 | 报文名称 | 作用说明 |
|---|---|---|
| `1` | `InitCommandRequest` | 发起 Command 通道握手 |
| `2` | `InitCommandAck` | 相机返回 ConnectionNumber |
| `3` | `InitEventRequest` | 发起 Event 通道握手 |
| `4` | `InitEventAck` | Event 通道握手就绪 |
| `6` | `OperationRequest` | 客户端发送指令 (OpCode + Params) |
| `7` | `OperationResponse` | 相机返回指令响应 (ResponseCode: 0x2001 OK 等) |
| `8` | `Event` | 相机在 Event/Command 通道异步推送事件 |
| `9` | `StartDataPacket` | 数据阶段开始包 (告知后续总长度) |
| `10` | `DataPacket` | 数据阶段中间分片 |
| `12` | `EndDataPacket` | 数据阶段最后一个分片 (数据接收结束) |

### 2.3 Data Phase 边界与流对齐铁律
- 收到 `EndDataPacket (Type 12)` 后，**数据传输即告彻底结束，切勿在底层盲读 8 字节！**
- 盲读会导致后续下一个请求将相机返回的报文头误读，造成严重的 TCP 字节流错位（Stream Misalignment）。

---

## 3. 尼康 Z 系列原厂核心 OpCodes 指令全集

依据《Z 6_2UsbMtpE_02.pdf》第 6.2 节官方规范：

| 操作码 (OpCode) | 英文名称 | 官方节次 | 作用与参数说明 |
|---|---|---|---|
| **`0x1001`** | `GetDeviceInfo` | 6.2.1.1 | **核心能力协商**：获取相机设备信息 (DeviceInfo)，**解锁相机全功能 Vendor 指令的前提**。 |
| **`0x1002`** | `OpenSession` | 6.2.1.2 | 打开 PTP 逻辑会话 (参数: `[SessionID = 1]`)。 |
| **`0x1003`** | `CloseSession` | 6.2.1.3 | 关闭 PTP 逻辑会话。 |
| **`0x1004`** | `GetStorageIDs` | 6.2.1.4 | 获取有效存储卡槽列表 (Slot1: `0x00010001`, Slot2: `0x00020001`)。 |
| **`0x1007`** | `GetObjectHandles` | 6.2.1.7 | 获取照片句柄 (全卡递归参数: `[StorageID, 0x00000000, 0xFFFFFFFF]`)。 |
| **`0x100A`** | `GetThumb` | 6.2.1.10 | 获取单张照片内嵌缩略图 (参数: `[ObjectHandle]`)。 |
| **`0x100E`** | `InitiateCapture` | 6.2.1.14 | 触发拍摄。 |
| **`0x1014`** | `GetDevicePropDesc` | 6.2.1.15 | 获取属性描述 (光圈档位列表、ISO 范围等)。 |
| **`0x1015`** | `GetDevicePropValue` | 6.2.1.16 | 获取当前属性值。 |
| **`0x1016`** | `SetDevicePropValue` | 6.2.1.17 | 修改属性值。 |
| **`0x9435`** | `ChangeApplicationMode` | 6.2.2.6 | **应用模式授权**：切换为 PC/App 控制模式 (参数: `[1]`)。 |
| **`0x90C8`** | `CheckEvent` | 6.2.2.3 | 检查激活命令状态 (DeviceReady 确认)。 |
| **`0x9201`** | `StartLiveView` | 6.2.2.26 | **开启实时取景** (无参)。 |
| **`0x9202`** | `EndLiveView` | 6.2.2.27 | **关闭实时取景** (无参)。 |
| **`0x9203`** | `GetLiveViewImage` | 6.2.2.28 | **全系尼康 LiveView 图像拉取指令** (对齐 libgphoto2 工业标准 `PTP_OC_NIKON_GetLiveViewImg`)。 |
| **`0x9428`** | `GetLiveViewImageEx` | 6.2.2.29 | Z 系列微单扩展取景流指令 (带版本号/水平仪/人脸框)。 |
| **`0x9205`** | `ChangeAfArea` | 6.2.2.31 | 变更对焦区域中心 (参数: `[XValue, YValue]`)。 |
| **`0x9207`** | `InitiateCaptureRecInMedia` | 6.2.2.18 | 触发拍照并存入卡槽。 |

---

## 4. LiveView 实时取景流官方规范与解码 (对齐 libgphoto2 工业标准)

### 4.1 取景启动与拉取流水线
```mermaid
sequenceDiagram
    autonumber
    participant App as iOS App (PTPIPSession)
    participant Cam as Nikon Z Camera
    
    App->>Cam: OpenSession (0x1002, params: [1])
    Cam-->>App: OK (0x2001)
    App->>Cam: GetDeviceInfo (0x1001)
    Cam-->>App: DeviceInfo Dataset (535B+)
    App->>Cam: ChangeApplicationMode (0x9435, params: [1])
    Cam-->>App: OK (0x2001)
    App->>Cam: StartLiveView (0x9201)
    Cam-->>App: OK (0x2001)
    App->>Cam: DeviceReady (0x90C8) [nikon_wait_busy 轮询]
    Cam-->>App: OK (0x2001)
    
    loop 30fps Polling Loop (PTPTransactionActor 串行)
        App->>Cam: GetLiveViewImage (0x9203)
        Cam-->>App: LiveViewObject (376B Header + 0xFFD8...0xFFD9 JPEG)
        App->>App: LiveViewStreamDecoder 提取 0xFFD8...0xFFD9 硬件解码渲染
    end
```

### 4.2 LiveViewObject 数据包结构 (规范第 9.7 节)
- **头部元数据区 (Display Information Area)**：
  - `With Version (0x9428)`：前导长度固定为 **5121 字节**；
  - `Without Version (0x9203)`：前导长度固定为 **376 字节**；
  - 元数据包含：对焦合焦状态 (`m_cFocused`)、人脸识别框坐标 (最多 35 人)、实时水平仪俯仰/翻滚角 (`Rolling`, `Pitching`, `Yawing`)。
- **图像数据区 (JPEG Stream)**：
  - 位于元数据区之后，以 **`0xFF 0xD8 (SOI)`** 开始，以 **`0xFF 0xD9 (EOI)`** 结束；
  - iOS 端通过截取 `0xFFD8` 至 `0xFFD9` 二进制段直接送入 `UIImage(data:)` 或 `VTDecompressionSession` 硬件解码。

---

## 5. 机身属性代码与参数转换对照表 (DeviceProperties)

| 属性名称 | 标准 PTP 代码 | 尼康私有代码 | 说明与解析规则 |
|---|---|---|---|
| **电池电量** | `0x5001` (`BatteryLevel`) | `0xD1A0` / `0xD1A2` | 优先读取 `0x5001`，过滤 6 字节的 `0x2006` 错误响应。 |
| **曝光模式** | `0x500E` (`ExposureProgramMode`) | - | 1: M, 2: P, 3: A, 4: S |
| **感光度 (ISO)** | `0x500F` (`ExposureIndex`) | `0xD002` | `0` 为 Auto ISO，具体数值直接为整数 (如 100, 200, 6400)。 |
| **光圈值** | `0x5007` (`FNumber`) | `0xD003` | PTP 数值为 `F值 * 100` (例如 f/4.0 传输 `400`，f/2.8 传输 `280`)。 |
| **快门速度** | `0x500D` (`ShutterSpeed`) | `0xD004` | 高 16 位为分子，低 16 位为分母 (例如 `1/250s` 传输 `0x000100FA`)。 |
| **曝光补偿** | `0x5010` (`ExposureBiasCompensation`) | `0xD005` | 补码有符号整数，单位为 `1/1000 EV` (例如 `+0.3EV` 传输 `333`)。 |
| **对焦模式** | `0x500A` (`FocusMode`) | `0xD006` | 1: MF, 2: AF-S, 3: AF-C, 4: AF-A, 5: AF-F |
| **镜头焦距** | `0x5008` (`FocalLength`) | `0xD020` | 单位为 `0.1mm` (例如 `24.0mm` 传输 `240`)。 |

---

## 6. SD 卡媒体库扫描与缩略图拉取规范

1. **卡槽探测**：
   - 先发送 `GetStorageIDs (0x1004)` 获取已插入的物理卡槽列表 (`0x00010001` Slot 1, `0x00020001` Slot 2)。
2. **递归检索照片 Handles**：
   - 发送 `GetObjectHandles (0x1007)`，参数设置为 `[StorageID, 0x00000000, 0xFFFFFFFF]`；
   - 第 3 个参数必须传 **`0xFFFFFFFF`**，才能穿透根目录递归检索 `DCIM/100NCZ_6` 下的所有照片 Handles。
3. **缩略图获取**：
   - 发送 `GetThumb (0x100A, params: [Handle])`；
   - 相机返回内嵌的超清缩略图 JPEG (160x120 或 640x480)。

---

## 7. 核心避坑指南与架构原则 (Crucial Pitfalls & Best Practices)

### 🚨 铁律 1（最致命）：EndDataPacket 之后必须继续读取 OperationResponse
- **PTP/IP 完整事务链路**：`OperationRequest → [StartData → DataPacket* → EndData] → OperationResponse`
- 收到 `EndDataPacket (Type 12)` 后，TCP 流中**紧接着还有一个 `OperationResponse (Type 7)`**；
- 若在 EndData 处就 `completion(data, nil)` 返回，OperationResponse 将残留在 TCP 缓冲区；
- **后果**：下一个请求读到的第一个包是上一个事务的残留 Response → **TCP 字节流永久错位**，全部后续请求（LiveView / 电量 / SD 卡）永远返回垃圾数据或 nil。

### ⚠️ 铁律 2：sendOperation 必须用 receiveFullDataTransaction 而非 receiveSinglePacket
- 尼康「激活型命令」（`0x9435 ChangeApplicationMode`、`0x9201 StartLiveView`）的响应可能包含完整 Data Phase 流（StartData→EndData→OperationResponse），不是简单的单包 OperationResponse；
- 若用 `receiveSinglePacket` 只读了 StartData 就返回，后续包全部残留 → 流错位。

### ⚠️ 铁律 3：必须通过 Swift Actor 实现命令串行互斥 (PTPTransactionActor)
- **现象**：并发发送 `GetObjectHandles` 和 `LiveView 0x9428` 会在同一瞬间报错 `POSIXErrorCode(rawValue: 60): Operation timed out`；
- **原因**：PTP Command 通道是严格的半双工单事务模型，禁止在当前 Transaction 未完成时发送下一个命令；
- **解法**：在 `PTPIPSession` 中所有请求必须包裹在 `commandActor.execute { ... }` 中严格排队。

### ⚠️ 铁律 4：切勿在单个 Actor 执行块内连续发送两个 PTP 命令
- 错误做法：先发 `0x9428` 等超时 → 再发 `0x9203`，在同一个 `commandActor.execute` 块内；
- 如果 `0x9428` 超时但相机实际延迟返回了数据，第二个 `0x9203` 的请求会读到上一个 `0x9428` 的残留响应 → 流错位；
- **正确做法**：一次 Actor 执行块只发一个命令，通过实例变量 `useLegacyLiveView` 记忆降级策略。

### ⚠️ 铁律 5：切勿将 `0x9202 EndLiveView` 与 `0x9205 ChangeAfArea` 混淆
- `0x9202` = **`EndLiveView` (关闭取景流)**
- `0x9205` = **`ChangeAfArea` (变更对焦区域中心, params: [X, Y])**
- 曾出现 `sendAFPosition` 误用 `0x9202` 作为对焦指令的 BUG，导致每次触摸对焦都会关闭取景流。

### ⚠️ 铁律 6：StartLiveView 后必须轮询 DeviceReady 确认就绪
- `0x9201 StartLiveView` 是激活型命令，OK 响应只表示「相机已开始启动取景」，不代表已就绪；
- 必须循环发送 `DeviceReady (0x90C7)` 轮询：
  - 返回 `OK (0x2001)` = 取景传感器已就绪，可以开始拉取图像；
  - 返回 `Device_Busy (0x2019)` = 仍在启动中，需要继续等待；
- 建议间隔 300ms，最多轮询 8 次。

### ⚠️ 铁律 7：必须在连接后发送 `GetDeviceInfo (0x1001)` 和 `ChangeApplicationMode (0x9435)`
- 若跳过 `GetDeviceInfo`，相机固件处于受限保护状态（Restricted Mode），拒绝响应任何 `0x9xxx` Vendor 私有指令；
- 若跳过 `0x9435 ApplicationMode`，相机不开放宿主取景控制。

### ⚠️ 铁律 8：所有异步网络请求必须带有超时保护 (Timeout Race)
- 尼康部分指令在下发后可能不返回标准 OperationResponse（极端情况下的固件异常）；
- 必须使用 `sessionQueue.asyncAfter` 设置 1200ms~2000ms 超时自愈，防止协程永久挂起死锁。

### ⚠️ 铁律 9：LiveView 取景期间触发拍照必须先安全挂起取景流
- **现象**：取景画面正常，但点击拍照瞬间报错 `connectionFailed("未知报文类型 ...")` 且取景卡死；
- **原因**：拍照时机身进行传感器曝光、写卡和机械动作，期间暂停生成取景图像；若后台 30fps LiveView 轮询持续向相机 Socket 发送 `0x9203`，将与机身的拍摄响应发生碰撞，导致 TCP 字节流严重错位；
- **正确做法**：
  1. `isFetchingLiveView = false` 挂起 LiveView 轮询并等待 100ms；
  2. 发送 `0x9207 InitiateCaptureRecInMedia` (参数: `[0xFFFFFFFE, 0x00000000]`)；
  3. 轮询 `0x90C8 DeviceReady` 等待机身写卡完成；
  4. 恢复 `isFetchingLiveView = true` 并重启取景流轮询。

