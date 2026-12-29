import CommunityMarkdownService
import FilesApi
import Models
import NotificationDetailsApi

struct NotificationDetailsResponse: Decodable {
  private let event: Event

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let kind = try container.decode(Kind.self, forKey: .type)
    switch kind {
    case .newRequest:
      event = try .request(
        container.decode(User.self, forKey: .from),
        isMutual: container.decode(Bool.self, forKey: .isMutual)
      )
    case .newReply, .mention:
      let post = try container.decode(Post.self, forKey: .post)
      guard post.type != .deleted else { throw NotificationDetailsError.invalidResponse }
      event = kind == .mention ? .mention(post) : .reply(post)
    }
  }

  func content(using files: FilesApi) -> NotificationContent {
    switch event {
    case let .request(sender, isMutual):
      return .init(
        details: .friendRequest(
          nickname: sender.nickname,
          isMutual: isMutual,
          senderImage: sender.image(using: files)
        ),
        target: sender.profileTarget
      )
    case let .reply(post):
      return post.content(
        using: files,
        details: NotificationDetails.reply,
        target: NotificationTarget.reply
      )
    case let .mention(post):
      return post.content(
        using: files,
        details: NotificationDetails.mention,
        target: NotificationTarget.mention
      )
    }
  }
}

private extension NotificationDetailsResponse {
  private enum Event {
    case request(User, isMutual: Bool)
    case reply(Post)
    case mention(Post)
  }

  private enum CodingKeys: String, CodingKey {
    case type, from, isMutual, post
  }

  private enum Kind: String, Decodable {
    case newRequest = "new_request"
    case newReply = "new_reply"
    case mention
  }

  private struct User: Decodable {
    let id: Int64?
    let accessHash: String?
    let nickname: String
    let avatar: Avatar?

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      id = try? container.decode(Int64.self, forKey: .id)
      accessHash = try? container.decode(String.self, forKey: .accessHash)
      nickname = try container.decode(String.self, forKey: .nickname)
      avatar = try? container.decode(Avatar.self, forKey: .avatar)
    }

    var profileTarget: NotificationTarget? {
      guard let id, id > 0, let accessHash, let hash = try? UserAccessHash(accessHash) else {
        return nil
      }
      return .profile(id: UserId(id), accessHash: hash)
    }

    func image(using files: FilesApi) -> NotificationSenderImage? {
      guard let id, id > 0, let avatar, avatar.id > 0,
            let hash = try? FileAccessHash(avatar.accessHash) else { return nil }
      let file = FileDescriptor(id: FileId(avatar.id), accessHash: hash)
      return .init(senderID: id, url: files.downloadURL(for: file))
    }

    private enum CodingKeys: String, CodingKey { case id, accessHash, nickname, avatar }
  }

  private struct Avatar: Decodable {
    let id: Int64
    let accessHash: String
  }

  private struct Post: Decodable {
    enum Kind: String, Decodable { case plain, deleted }
    let id: Int64?
    let accessHash: String?
    let type: Kind?
    let owner: User
    let rich: Rich

    func content(
      using files: FilesApi,
      details: (String, String, NotificationSenderImage?) -> NotificationDetails,
      target: (Int64, String) -> NotificationTarget
    ) -> NotificationContent {
      let destination: NotificationTarget?
      if let id, id > 0, let accessHash, !accessHash.isEmpty {
        destination = target(id, accessHash)
      } else {
        destination = nil
      }
      return .init(
        details: details(owner.nickname, rich.preview, owner.image(using: files)),
        target: destination
      )
    }
  }

  private struct Rich: Decodable {
    let markdown: String
    let entities: [String: Entity]

    var preview: String {
      let mentions = entities.compactMapValues { $0.type == "mention" ? $0.user?.nickname : nil }
      guard !mentions.isEmpty else { return markdown }
      return (try? MarkdownDocument(source: markdown, mentions: mentions).plainText) ?? markdown
    }
  }

  private struct Entity: Decodable {
    let type: String?
    let user: User?
  }
}
