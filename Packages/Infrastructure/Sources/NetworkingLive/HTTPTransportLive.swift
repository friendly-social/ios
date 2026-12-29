import Foundation
import Networking

struct HTTPTransportLive: Sendable {
  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  func data(_ request: URLRequest) async throws -> HTTPResponse {
    let (data, response) = try await session.data(for: request)
    return HTTPResponse(data: data, statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
  }

  func upload(
    _ request: URLRequest, from data: Data, progress: HTTPTransport.Progress? = nil
  ) async throws -> HTTPResponse {
    let delegate = progress.map(UploadObserver.init)
    let (data, response) = try await session.upload(for: request, from: data, delegate: delegate)
    return HTTPResponse(data: data, statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
  }
}

private final class UploadObserver: NSObject, URLSessionTaskDelegate {
  private let progress: HTTPTransport.Progress

  init(progress: HTTPTransport.Progress) { self.progress = progress }

  func urlSession(
    _ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
    totalBytesSent: Int64, totalBytesExpectedToSend total: Int64
  ) {
    guard total > 0 else { return }
    progress.report(min(1, Double(totalBytesSent) / Double(total)))
  }
}
