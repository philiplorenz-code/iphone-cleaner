import MultipeerConnectivity
import SwiftUI

struct Record: Codable, Identifiable, Hashable {
  let id: String
  var title: String
  var body: String
  var date: Date
  var links: [String] = []
  var count = 1
  var flags: [String] = []
}

struct Packet: Codable {
  var command: String
  var rows: [Record] = []
  var message = ""
}

final class Bridge: NSObject, ObservableObject, MCSessionDelegate,
  MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate
{
  @Published var connected = false
  @Published var status = "Nicht verbunden"
  @Published var code = ""
  @Published var invitation = false
  @Published var notes = [Record]()
  @Published var mail = [Record]()
  @Published var working = false
  var receive: ((Packet) -> Void)?
  var generation = UUID()
  private var accept: ((Bool, MCSession?) -> Void)?
  private let service = "swipe-clean"
  #if os(macOS)
    private let peer = MCPeerID(displayName: "SwipeClean Mac")
  #else
    private let peer = MCPeerID(displayName: "SwipeClean iPhone")
  #endif
  private lazy var session: MCSession = {
    let s = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
    s.delegate = self
    return s
  }()
  private var host: MCNearbyServiceAdvertiser?
  private var browser: MCNearbyServiceBrowser?
  private var invited: MCPeerID?
  func start() {
    stop()
    #if os(macOS)
      host = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: nil, serviceType: service)
      host?.delegate = self
      host?.startAdvertisingPeer()
      status = "Bereit für dein iPhone"
    #else
      code = String(Int.random(in: 100000...999999))
      browser = MCNearbyServiceBrowser(peer: peer, serviceType: service)
      browser?.delegate = self
      browser?.startBrowsingForPeers()
      status = "Suche SwipeCleanMac …"
    #endif
  }
  func stop() {
    generation = UUID()
    approve(false)
    host?.stopAdvertisingPeer()
    host = nil
    browser?.stopBrowsingForPeers()
    browser = nil
    session.disconnect()
    invited = nil
    connected = false
    working = false
    code = ""
    status = "Nicht verbunden"
    notes = []
    mail = []
  }
  func approve(_ allow: Bool) {
    let handler = accept
    accept = nil
    invitation = false
    if allow { host?.stopAdvertisingPeer() }
    handler?(allow, allow ? session : nil)
  }
  func send(_ packet: Packet) {
    guard session.connectedPeers.count == 1 else {
      status = "Bitte neu verbinden."
      working = false
      return
    }
    do {
      try session.send(
        JSONEncoder().encode(packet), toPeers: session.connectedPeers, with: .reliable)
    } catch {
      status = error.localizedDescription
      working = false
    }
  }
  func browser(
    _ browser: MCNearbyServiceBrowser, foundPeer p: MCPeerID,
    withDiscoveryInfo info: [String: String]?
  ) {
    DispatchQueue.main.async {
      guard self.browser === browser, self.invited == nil, !self.connected else { return }
      self.invited = p
      browser.invitePeer(p, to: self.session, withContext: Data(self.code.utf8), timeout: 60)
      self.status = "Code am Mac vergleichen und bestätigen"
    }
  }
  func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
  func advertiser(
    _ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer p: MCPeerID,
    withContext data: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void
  ) {
    DispatchQueue.main.async {
      guard self.host === advertiser, self.invited == nil, self.accept == nil, !self.connected,
        let data, let code = String(data: data, encoding: .utf8), code.count == 6,
        code.allSatisfy({ $0.isNumber })
      else {
        invitationHandler(false, nil)
        return
      }
      self.code = code
      self.accept = invitationHandler
      self.invitation = true
    }
  }
  func session(_ s: MCSession, peer p: MCPeerID, didChange state: MCSessionState) {
    DispatchQueue.main.async {
      if state == .connected {
        self.host?.stopAdvertisingPeer()
        self.browser?.stopBrowsingForPeers()
        self.connected = true
        self.status = "Verbunden"
        self.code = ""
      } else if state == .notConnected && s.connectedPeers.isEmpty {
        self.generation = UUID()
        self.connected = false
        self.working = false
        self.invited = nil
        self.status = "Verbindung beendet · erneut verbinden"
        self.notes = []
        self.mail = []
      }
    }
  }
  func session(_ s: MCSession, didReceive data: Data, fromPeer p: MCPeerID) {
    guard let packet = try? JSONDecoder().decode(Packet.self, from: data) else { return }
    DispatchQueue.main.async {
      guard s.connectedPeers == [p] else { return }
      #if os(macOS)
        self.receive?(packet)
      #else
        self.working = false
        if packet.command == "notes" { self.notes = packet.rows }
        if packet.command == "mail" { self.mail = packet.rows }
        if packet.command == "deleted" { self.notes.removeAll { $0.id == packet.message } }
        self.status = packet.command == "deleted" ? "Notiz gelöscht" : packet.message
      #endif
    }
  }
  func session(
    _ session: MCSession, didReceive stream: InputStream, withName: String, fromPeer: MCPeerID
  ) {}
  func session(
    _ session: MCSession, didStartReceivingResourceWithName: String, fromPeer: MCPeerID,
    with: Progress
  ) {}
  func session(
    _ session: MCSession, didFinishReceivingResourceWithName: String, fromPeer: MCPeerID, at: URL?,
    withError: Error?
  ) {}
}
