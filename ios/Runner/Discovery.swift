import Foundation
import Darwin

// Bonjour works without a multicast entitlement for the declared service type.
final class Discovery: NSObject, NetServiceDelegate, NetServiceBrowserDelegate {
  private let type = "_airconnect._tcp."
  private let browser = NetServiceBrowser()
  private var published: NetService?
  private var services = [String: NetService]()
  private var identity = ""

  func start(id: String, port: Int32) {
    guard published == nil else { return }
    identity = id
    let service = NetService(domain: "local.", type: type, name: "iPhone", port: port)
    service.setTXTRecord(NetService.data(fromTXTRecord: ["id": Data(id.utf8)]))
    published = service
    service.publish()
    browser.delegate = self
    browser.searchForServices(ofType: type, inDomain: "local.")
  }

  func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService,
                         moreComing: Bool) {
    services[service.name] = service
    service.delegate = self
    service.resolve(withTimeout: 8)
  }

  func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService,
                         moreComing: Bool) {
    services.removeValue(forKey: service.name)?.stop()
  }

  func peers() -> [[String: String]] {
    services.values.compactMap { service in
      guard let txt = service.txtRecordData(),
            let bytes = NetService.dictionary(fromTXTRecord: txt)["id"],
            let id = String(data: bytes, encoding: .utf8), id != identity else { return nil }
      for address in service.addresses ?? [] {
        guard address.count >= MemoryLayout<sockaddr_in>.size else { continue }
        var ipv4 = address.withUnsafeBytes { $0.loadUnaligned(as: sockaddr_in.self) }
        guard ipv4.sin_family == AF_INET else { continue }
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        if inet_ntop(AF_INET, &ipv4.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil {
          return ["id": id, "ip": String(cString: buffer), "name": service.name]
        }
      }
      return nil
    }
  }
}
