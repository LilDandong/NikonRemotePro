import Foundation
import Combine
import Network

/// Bonjour 与 Wi-Fi Bridge 广播发现服务
@MainActor
public class BonjourDiscoveryService: ObservableObject {
    @Published public private(set) var discoveredDevices: [DiscoveredDevice] = []
    @Published public private(set) var isSearching: Bool = false
    
    private var browser: NWBrowser?
    private let serviceType = "_nikon-bridge._tcp"
    
    public init() {}
    
    /// 开始扫描局域网中的相机设备
    public func startDiscovery() {
        guard !isSearching else { return }
        isSearching = true
        discoveredDevices.removeAll()
        
        // 添加默认相机网关直连节点
        let defaultCamera = DiscoveredDevice(
            name: "Nikon 相机 (Wi-Fi 直连)",
            host: "192.168.1.1",
            port: 15740,
            serviceType: "_nikon-ptp._tcp",
            isMock: false
        )
        discoveredDevices.append(defaultCamera)
        
        // 启动 Bonjour 探查
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        
        let browser = NWBrowser(for: .bonjour(type: serviceType, domain: "local."), using: parameters)
        self.browser = browser
        
        browser.stateUpdateHandler = { [weak self] newState in
            DispatchQueue.main.async {
                switch newState {
                case .failed(let error):
                    print("[BonjourDiscovery] 搜寻失败: \(error)")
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
                        let device = DiscoveredDevice(
                            name: "\(name) (\(domain))",
                            host: "bonjour.local",
                            port: 5353,
                            serviceType: type,
                            isMock: false
                        )
                        if !self.discoveredDevices.contains(where: { $0.name == device.name }) {
                            self.discoveredDevices.append(device)
                        }
                    }
                }
            }
        }
        
        browser.start(queue: .main)
    }
    
    public func stopDiscovery() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }
}
