import Foundation
import Observation

public struct DiscoveredServer: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let url: String
    public let isLikelyTesserae: Bool
}

@Observable
@MainActor
public final class BonjourScanner {
    public private(set) var isScanning = false
    public private(set) var discovered: [DiscoveredServer] = []
    public private(set) var errorMessage: String?

    @ObservationIgnored private let proxy = NetServiceProxy()
    @ObservationIgnored private var stopTask: Task<Void, Never>?

    public init() {
        proxy.onResolved = { [weak self] server in
            Task { @MainActor [weak self] in
                self?.recordResolved(server)
            }
        }
        proxy.onError = { [weak self] message in
            Task { @MainActor [weak self] in
                self?.isScanning = false
                self?.errorMessage = message
            }
        }
    }

    public func startScanning(timeoutSeconds: Double = 8) {
        stopScanning()
        discovered = []
        errorMessage = nil
        isScanning = true
        proxy.start()

        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeoutSeconds))
            guard !Task.isCancelled else { return }
            self?.stopScanning()
        }
    }

    public func stopScanning() {
        stopTask?.cancel()
        stopTask = nil
        proxy.stop()
        isScanning = false
    }

    private func recordResolved(_ entry: DiscoveredServer) {
        if let idx = discovered.firstIndex(where: { $0.id == entry.id }) {
            discovered[idx] = entry
        } else {
            discovered.append(entry)
        }
        discovered.sort { lhs, rhs in
            if lhs.isLikelyTesserae != rhs.isLikelyTesserae { return lhs.isLikelyTesserae }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

/// Keeps non-Sendable NetService objects confined to the main runloop and forwards only Sendable values.
private final class NetServiceProxy: NSObject, NetServiceBrowserDelegate, NetServiceDelegate, @unchecked Sendable {
    var onResolved: (@Sendable (DiscoveredServer) -> Void)?
    var onError: (@Sendable (String) -> Void)?

    private var browser: NetServiceBrowser?
    private var resolvingServices: [NetService] = []

    func start() {
        stop()
        let b = NetServiceBrowser()
        b.delegate = self
        b.schedule(in: .main, forMode: .common)
        b.searchForServices(ofType: "_http._tcp.", inDomain: "local.")
        self.browser = b
    }

    func stop() {
        browser?.stop()
        browser = nil
        for s in resolvingServices { s.stop() }
        resolvingServices.removeAll()
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        service.delegate = self
        service.schedule(in: .main, forMode: .common)
        resolvingServices.append(service)
        service.resolve(withTimeout: 4.0)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        let code = errorDict[NetService.errorCode]?.intValue ?? 0
        onError?("LAN scan unavailable (code \(code)). Check Local Network access in System Settings.")
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        var cleanHost = sender.hostName ?? ""
        while cleanHost.hasSuffix(".") { cleanHost.removeLast() }
        let port = sender.port
        if !cleanHost.isEmpty, port > 0 {
            let url = "http://\(cleanHost):\(port)"
            let name = sender.name
            let likely = name.localizedCaseInsensitiveContains("tesserae") || cleanHost.localizedCaseInsensitiveContains("tesserae")
            onResolved?(DiscoveredServer(id: url, name: name, url: url, isLikelyTesserae: likely))
        }
        resolvingServices.removeAll { $0 === sender }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        resolvingServices.removeAll { $0 === sender }
    }
}
