import Foundation
import Combine
import Network

/// Bonjour 与 Wi-Fi Bridge 广播发现服务
@MainActor
public class BonjourDiscoveryService: ObservableObject {
    @Published public private(set) var discoveredDevices: [DiscoveredDevice] = []
    @Published public private(set) var isSearching: Bool = false
    
    private var browser: NWBrowser?
    private var cancellables = Set<AnyCancellable>()
    private let serviceType = "_nikon-bridge._tcp"
    
    public init() {}
    
    /// 开始扫描局域网中的 Bonjour 和 Wi-Fi Bridge 设备
    public func startDiscovery(includeMock: Bool = true) {
        guard !isSearching else { return }
        isSearching = true
        discoveredDevices.removeAll()
        
        // 1. 自动添加基于相网关默认 IP (192.168.1.1) 的物理 Z6 II 直连节点
        let realCameraDevice = DiscoveredDevice(
            name: "Nikon Z6 II 相机 (Wi-Fi 直连)",
            host: "192.168.1.1",
            port: 15740,
            serviceType: "_nikon-ptp._tcp",
            isMock: false
        )
        discoveredDevices.append(realCameraDevice)
        
        if includeMock {
            // 明确的 Mock 虚构节点，清晰标记为 [Mock 设备]
            let mockDevice = DiscoveredDevice(
                name: "Nikon Z6 II (Mock Simulator)",
                host: "192.168.1.100",
                port: 5353,
                serviceType: serviceType,
                isMock: true
            )
            let mockBridgeDevice = DiscoveredDevice(
                name: "Z6II Wi-Fi Bridge (Mock Node)",
                host: "192.168.1.101",
                port: 8080,
                serviceType: "_http._tcp",
                isMock: true
            )
            discoveredDevices.append(contentsOf: [mockDevice, mockBridgeDevice])
        }
        
        // 启动基于 Network.framework 的实际 NWBrowser Bonjour 探查
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        
        let browser = NWBrowser(for: .bonjour(type: serviceType, domain: "local."), using: parameters)
        self.browser = browser
        
        browser.stateUpdateHandler = { [weak self] newState in
            DispatchQueue.main.async {
                switch newState {
                case .failed(let error):
                    print("Bonjour 搜寻失败: \(error)")
                    self?.isSearching = false
                case .cancelled:
                    self?.isSearching = false
                default:
                    break
                }
            }
        }
        
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                for result in results {
                    if case let .service(name, type, domain, _) = result.endpoint {
                        let realDevice = DiscoveredDevice(
                            name: "\(name) (\(domain))",
                            host: "bonjour.local",
                            port: 5353,
                            serviceType: type,
                            isMock: false
                        )
                        if !self.discoveredDevices.contains(where: { $0.name == realDevice.name }) {
                            self.discoveredDevices.append(realDevice)
                        }
                    }
                }
            }
        }
        
        browser.start(queue: .main)
    }
    
    /// 停止 Bonjour 搜寻
    public func stopDiscovery() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }
    
    /// 手动添加指定 IP/端口的网桥节点
    public func addManualDevice(host: String, port: Int, name: String = "自定义 Wi-Fi Bridge") {
        let manualDevice = DiscoveredDevice(
            name: name,
            host: host,
            port: port,
            serviceType: "_manual._tcp",
            isMock: false
        )
        if !discoveredDevices.contains(where: { $0.host == host && $0.port == port }) {
            discoveredDevices.append(manualDevice)
        }
    }
}
