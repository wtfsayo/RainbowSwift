import Foundation

/// Routes selected HTTP APIs through the local e2e emulator without changing production endpoints.
final class EmuProxyURLProtocol: URLProtocol, URLSessionDataDelegate, URLSessionTaskDelegate {
  private static let handledKey = "EmuProxyURLProtocol.handled"
  private static let prefixes = [
    "api.hyperliquid.xyz": "hlapi",
    "platform.p.rainbow.me": "platfrm",
    "addys.p.rainbow.me": "addy",
    "metadata.p.rainbow.me": "metadat",
    "swap.p.rainbow.me": "swa",
    "token-search.rainbow.me": "toksearch",
    "gamma-api.polymarket.com": "gammapolym",
    "clob.polymarket.com": "clobp",
    "data-api.polymarket.com": "datapolym",
  ]

  private var session: URLSession?
  private var forwardTask: URLSessionDataTask?
  private let lock = NSLock()
  private var stopped = false


  private var isStopped: Bool {
    lock.lock()
    defer { lock.unlock() }
    return stopped
  }
  static func registerIfEnabled() {
    if AppEnvironment.emuProxy != nil { URLProtocol.registerClass(Self.self) }
  }

  static func configure(_ configuration: URLSessionConfiguration) {
    guard AppEnvironment.emuProxy != nil else { return }
    configuration.protocolClasses = [Self.self] + (configuration.protocolClasses ?? [])
  }

  override class func canInit(with request: URLRequest) -> Bool {
    guard AppEnvironment.emuProxy != nil,
          URLProtocol.property(forKey: handledKey, in: request) == nil,
          let url = request.url, url.scheme?.lowercased() == "https",
          url.port == nil || url.port == 443,
          let host = url.host?.lowercased() else { return false }
    return prefixes[host] != nil
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let original = request.url, let host = original.host?.lowercased(),
          let prefix = Self.prefixes[host], let base = AppEnvironment.emuProxy,
          var target = URLComponents(string: base),
          let source = URLComponents(url: original, resolvingAgainstBaseURL: false) else {
      client?.urlProtocol(self, didFailWithError: URLError(.badURL))
      return
    }
    target.percentEncodedPath = target.percentEncodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    target.percentEncodedPath = "/" + (target.percentEncodedPath.isEmpty ? "" : target.percentEncodedPath + "/") + prefix + source.percentEncodedPath
    target.percentEncodedQuery = source.percentEncodedQuery
    guard let url = target.url, let forwarded = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
      client?.urlProtocol(self, didFailWithError: URLError(.badURL))
      return
    }
    forwarded.url = url
    if let stream = request.httpBodyStream {
      stream.open()
      defer { stream.close() }
      var data = Data()
      var buffer = [UInt8](repeating: 0, count: 16_384)
      while true {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count < 0 {
          client?.urlProtocol(self, didFailWithError: stream.streamError ?? URLError(.cannotDecodeContentData))
          return
        }
        if count == 0 { break }
        data.append(contentsOf: buffer[..<count])
      }
      forwarded.httpBodyStream = nil
      forwarded.httpBody = data
    }
    URLProtocol.setProperty(true, forKey: Self.handledKey, in: forwarded)
    let configuration = URLSessionConfiguration.default
    configuration.protocolClasses = []
    let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    let task = session.dataTask(with: forwarded as URLRequest)
    lock.lock()
    if stopped {
      lock.unlock()
      session.invalidateAndCancel()
      return
    }
    self.session = session
    self.forwardTask = task
    task.resume()
    lock.unlock()
  }

  override func stopLoading() {
    lock.lock()
    stopped = true
    let session = self.session
    let task = self.forwardTask
    self.session = nil
    self.forwardTask = nil
    lock.unlock()
    task?.cancel()
    session?.invalidateAndCancel()
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                  completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
    guard !isStopped else { completionHandler(.cancel); return }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    completionHandler(.allow)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    if !isStopped { client?.urlProtocol(self, didLoad: data) }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    lock.lock()
    let stopped = self.stopped
    self.session = nil
    self.forwardTask = nil
    // URLSession retains its delegate until invalidated.
    session.finishTasksAndInvalidate()
    lock.unlock()
    if !stopped {
      if let error { client?.urlProtocol(self, didFailWithError: error) }
      else { client?.urlProtocolDidFinishLoading(self) }
    }
    session.finishTasksAndInvalidate()
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
    guard let redirected = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
      completionHandler(nil)
      return
    }
    URLProtocol.setProperty(true, forKey: Self.handledKey, in: redirected)
    completionHandler(redirected as URLRequest)
  }
}
