import DependenciesMacros
import Foundation

@DependencyClient
public struct HTTPTransport: Sendable {
  public struct Progress: Sendable {
    public let report: @Sendable (Double) -> Void

    public init(report: @escaping @Sendable (Double) -> Void) { self.report = report }
  }

  public var data: @Sendable (URLRequest) async throws -> HTTPResponse
  public var uploadWithProgress: @Sendable (
    _ request: URLRequest,
    _ data: Data,
    _ progress: Progress
  ) async throws -> HTTPResponse
  public var upload: @Sendable (URLRequest, Data) async throws -> HTTPResponse
}

public struct HTTPResponse: Sendable {
  public let data: Data
  public let statusCode: Int

  public init(data: Data, statusCode: Int) {
    self.data = data
    self.statusCode = statusCode
  }
}

extension HTTPTransport {
  public init(
    data: @escaping @Sendable (URLRequest) async throws -> HTTPResponse,
    upload: @escaping @Sendable (URLRequest, Data) async throws -> HTTPResponse
  ) {
    self.init(
      data: data,
      uploadWithProgress: { request, bytes, _ in try await upload(request, bytes) },
      upload: upload
    )
  }
}
