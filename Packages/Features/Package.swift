// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Features",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "ActivityApi", targets: ["ActivityApi"]),
    .library(name: "ActivityApiLive", targets: ["ActivityApiLive"]),
    .library(name: "ActivityDiscussionFeature", targets: ["ActivityDiscussionFeature"]),
    .library(name: "ActivityFeature", targets: ["ActivityFeature"]),
    .library(name: "ActivityService", targets: ["ActivityService"]),
    .library(name: "ActivityServiceLive", targets: ["ActivityServiceLive"]),
    .library(name: "AddFriendService", targets: ["AddFriendService"]),
    .library(name: "AuthApi", targets: ["AuthApi"]),
    .library(name: "AuthApiLive", targets: ["AuthApiLive"]),
    .library(name: "AccountSessionService", targets: ["AccountSessionService"]),
    .library(name: "AuthFeature", targets: ["AuthFeature"]),
    .library(name: "AudioPlayerFeature", targets: ["AudioPlayerFeature"]),
    .library(name: "MediaFileService", targets: ["MediaFileService"]),
    .library(name: "MediaFileServiceLive", targets: ["MediaFileServiceLive"]),
    .library(name: "SyntaxHighlightingService", targets: ["SyntaxHighlightingService"]),
    .library(name: "SyntaxHighlightingServiceLive", targets: ["SyntaxHighlightingServiceLive"]),
    .library(name: "CommunityMarkdownFeature", targets: ["CommunityMarkdownFeature"]),
    .library(name: "CommunityMarkdownService", targets: ["CommunityMarkdownService"]),
    .library(name: "CommunityEditorFeature", targets: ["CommunityEditorFeature"]),
    .library(name: "CommunityEditorFeatureLive", targets: ["CommunityEditorFeatureLive"]),
    .library(name: "CommunityService", targets: ["CommunityService"]),
    .library(name: "CommunityApi", targets: ["CommunityApi"]),
    .library(name: "CommunityApiLive", targets: ["CommunityApiLive"]),
    .library(name: "CommunityServiceLive", targets: ["CommunityServiceLive"]),
    .library(name: "CommunityDraftService", targets: ["CommunityDraftService"]),
    .library(name: "CommunityDraftServiceLive", targets: ["CommunityDraftServiceLive"]),
    .library(name: "CommunityProfileService", targets: ["CommunityProfileService"]),
    .library(name: "CommunityFeature", targets: ["CommunityFeature"]),
    .library(name: "CommunityRootFeature", targets: ["CommunityRootFeature"]),
    .library(name: "DiscoveryFeedService", targets: ["DiscoveryFeedService"]),
    .library(name: "EmailAuthService", targets: ["EmailAuthService"]),
    .library(name: "FriendAccessService", targets: ["FriendAccessService"]),
    .library(name: "FeedFeature", targets: ["FeedFeature"]),
    .library(name: "FeedApi", targets: ["FeedApi"]),
    .library(name: "FeedApiLive", targets: ["FeedApiLive"]),
    .library(name: "FilesApi", targets: ["FilesApi"]),
    .library(name: "FilesApiLive", targets: ["FilesApiLive"]),
    .library(name: "FriendsApi", targets: ["FriendsApi"]),
    .library(name: "FriendsApiLive", targets: ["FriendsApiLive"]),
    .library(name: "FriendlyUIKit", targets: ["FriendlyUIKit"]),
    .library(name: "LinkEditorFeature", targets: ["LinkEditorFeature"]),
    .library(name: "LiveDependencies", targets: ["LiveDependencies"]),
    .library(name: "NotificationDetailsApi", targets: ["NotificationDetailsApi"]),
    .library(name: "NotificationDetailsApiLive", targets: ["NotificationDetailsApiLive"]),
    .library(name: "NotificationEnrichmentService", targets: ["NotificationEnrichmentService"]),
    .library(name: "NotificationEnrichmentServiceLive", targets: ["NotificationEnrichmentServiceLive"]),
    .library(name: "NotificationExtensionDependencies", targets: ["NotificationExtensionDependencies"]),
    .library(name: "NotificationOpeningService", targets: ["NotificationOpeningService"]),
    .library(name: "NotificationOpeningServiceLive", targets: ["NotificationOpeningServiceLive"]),
    .library(name: "PhotoViewerFeature", targets: ["PhotoViewerFeature"]),
    .library(name: "PostTranslationService", targets: ["PostTranslationService"]),
    .library(name: "PostTranslationServiceLive", targets: ["PostTranslationServiceLive"]),
    .library(name: "ProfileFormFeature", targets: ["ProfileFormFeature"]),
    .library(name: "ProfileFormService", targets: ["ProfileFormService"]),
    .library(name: "ProfileApi", targets: ["ProfileApi"]),
    .library(name: "ProfileApiLive", targets: ["ProfileApiLive"]),
    .library(name: "ProfileEditFeature", targets: ["ProfileEditFeature"]),
    .library(name: "ProfileFeature", targets: ["ProfileFeature"]),
    .library(name: "ProfileService", targets: ["ProfileService"]),
    .library(name: "ProfileServiceLive", targets: ["ProfileServiceLive"]),
    .library(name: "PushRegistrationService", targets: ["PushRegistrationService"]),
    .library(name: "PushRegistrationServiceLive", targets: ["PushRegistrationServiceLive"]),
    .library(name: "PushTokenRegistrationService", targets: ["PushTokenRegistrationService"]),
    .library(name: "PushTokenRegistrationServiceLive", targets: ["PushTokenRegistrationServiceLive"]),
    .library(name: "ScannerFeature", targets: ["ScannerFeature"]),
    .library(name: "CameraPermissionService", targets: ["CameraPermissionService"]),
    .library(name: "QRPhotoImportService", targets: ["QRPhotoImportService"]),
    .library(name: "QRSessionService", targets: ["QRSessionService"]),
    .library(name: "SignUpFeature", targets: ["SignUpFeature"]),
    .library(name: "VideoPlayerFeature", targets: ["VideoPlayerFeature"]),
  ],
  dependencies: [
    .package(path: "../Domain"),
    .package(path: "../Infrastructure"),
    .package(url: "https://github.com/CreatureSurvive/SwiftHighlight.git", exact: "1.0.0"),
    .package(url: "https://github.com/dagronf/QRCode", exact: "27.12.0"),
    .package(
      url: "https://github.com/firebase/firebase-ios-sdk.git",
      exact: "13.1.1",
      traits: []
    ),
    .package(url: "https://github.com/kean/Nuke", exact: "13.2.0"),
    .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.12.0"),
    .package(url: "https://github.com/pointfreeco/swift-custom-dump", exact: "1.7.3"),
    .package(url: "https://github.com/pointfreeco/swift-navigation", exact: "2.11.2", traits: []),
    .package(url: "https://github.com/pointfreeco/swift-sharing", exact: "2.10.1"),
    .package(url: "https://github.com/swiftlang/swift-markdown.git", exact: "0.9.0"),
    .package(url: "https://github.com/tevelee/SwiftUI-Flow", exact: "3.1.0"),
  ],
  targets: [
    .target(
      name: "LinkEditorFeature",
      dependencies: ["CommunityMarkdownService"],
      resources: [.process("Resources")]
    ),
    .target(
      name: "ProfileEditFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AuthFeature",
        "ProfileFormFeature",
        "ProfileFormService",
      ],
      resources: [.process("Resources")]
    ),
    .target(
      name: "ProfileFormFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Flow", package: "SwiftUI-Flow"),
        .product(name: "Models", package: "Domain"),
        "CommunityEditorFeature",
        "CommunityMarkdownService",
        "FriendlyUIKit",
        "LinkEditorFeature",
        "ProfileFormService",
      ],
      resources: [.process("Resources")]
    ),
    .target(
      name: "ProfileRegistrationFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "ProfileFormFeature",
        "ProfileFormService",
      ],
      resources: [.process("Resources")]
    ),
    .testTarget(
      name: "ProfileFormFeatureTests",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "CommunityEditorFeature",
        "CommunityMarkdownService",
        "LinkEditorFeature",
        "ProfileEditFeature",
        "ProfileFormFeature",
        "ProfileFormService",
      ]
    ),
    .target(
      name: "ActivityApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        "ActivityService",
      ]
    ),
    .target(
      name: "ActivityApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Networking", package: "Infrastructure"),
        "ActivityApi",
        "ActivityService",
        "CommunityRichTextCoding",
        "CommunityService",
      ]
    ),
    .target(
      name: "ActivityService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        "CommunityProfileService",
        "CommunityService",
      ]
    ),
    .target(
      name: "ActivityServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "ActivityApi",
        "ActivityService",
        "CommunityApi",
        "CommunityMarkdownService",
        "CommunityProfileService",
        "CommunityService",
      ]
    ),
    .target(
      name: "ActivityFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "ActivityService",
        "CommunityProfileService",
        "CommunityService",
        "FriendlyUIKit",
        "PushRegistrationService",
      ],
      resources: [.process("Resources")]
    ),
    .target(
      name: "ActivityDiscussionFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "ActivityService",
        "CommunityFeature",
        "CommunityProfileService",
        "CommunityService",
        "ProfileFeature",
      ],
      resources: [.process("Resources")]
    ),
    .target(
      name: "ActivityRootFeature",
      dependencies: [
        .product(name: "Models", package: "Domain"),
        "ActivityDiscussionFeature",
        "ActivityFeature",
        "ActivityService",
        "CommunityProfileService",
        "FriendlyUIKit",
        "ProfileFeature",
      ]
    ),
    .target(
      name: "AddFriendService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "AddFriendServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AddFriendService",
        "FriendsApi",
      ]
    ),
    .target(
      name: "AuthApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "AuthApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "AuthApi",
      ]
    ),
    .target(
      name: "ProfileApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "UserDetailsCoding",
      dependencies: [.product(name: "Models", package: "Domain")]
    ),
    .target(
      name: "ProfileApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "ProfileApi",
        "UserDetailsCoding",
      ]
    ),
    .target(
      name: "FriendsApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "FriendsApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "FriendsApi",
        "UserDetailsCoding",
      ]
    ),
    .target(
      name: "FeedApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "FeedApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "FeedApi",
        "UserDetailsCoding",
      ]
    ),
    .target(
      name: "FilesApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "FilesApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "FilesApi",
      ]
    ),
    .target(
      name: "AccountSessionService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "FriendlyUIKit",
      dependencies: [
        .product(name: "Models", package: "Domain"),
        .product(name: "NukeUI", package: "Nuke"),
      ]
    ),
    .target(
      name: "AuthFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "EmailAuthService",
        "FriendlyUIKit",
      ],
      resources: [
        .process("Resources"),
      ],
      swiftSettings: [
        .swiftLanguageMode(.v5),
      ]
    ),
    .target(
      name: "NetworkQRCodeFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "InvitationService",
        "ScannerFeature",
      ],
      resources: [
        .process("Resources"),
      ]
    ),
    .target(
      name: "CommunityMarkdownService",
      dependencies: [
        .product(name: "Markdown", package: "swift-markdown"),
      ]
    ),
    .target(
      name: "ProfileFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Flow", package: "SwiftUI-Flow"),
        .product(name: "Models", package: "Domain"),
        "AuthFeature",
        "CommunityFeature",
        "CommunityMarkdownFeature",
        "CommunityMarkdownService",
        "FriendlyUIKit",
        "NetworkQRCodeFeature",
        "PhotoViewerFeature",
        "ProfileEditFeature",
        "ProfileService",
      ],
      resources: [
        .process("Resources"),
      ],
      swiftSettings: [
        .swiftLanguageMode(.v5),
      ]
    ),
    .target(
      name: "FeedFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "NukeUI", package: "Nuke"),
        "DiscoveryFeedService",
        "FriendlyUIKit",
        "ProfileFeature",
        "ProfileService",
      ],
      resources: [
        .process("Resources"),
      ],
      swiftSettings: [
        .swiftLanguageMode(.v5),
      ]
    ),
    .target(
      name: "SignUpFeature",
      dependencies: [
        "AuthFeature",
        "ProfileRegistrationFeature",
      ],
      resources: [
        .process("Resources"),
      ],
      swiftSettings: [
        .swiftLanguageMode(.v5),
      ]
    ),
    .target(
      name: "ScannerFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AuthFeature",
        "CameraPermissionService",
        "FriendAccessService",
        "QRPhotoImportService",
        "QRSessionService",
      ],
      resources: [
        .process("Resources"),
      ],
      swiftSettings: [
        .swiftLanguageMode(.v5),
      ]
    ),
    .target(
      name: "CameraPermissionService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "CameraPermissionServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "CameraPermissionService",
      ]
    ),
    .target(
      name: "QRPhotoImportService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "QRPhotoImportServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "QRCode", package: "QRCode"),
        "QRPhotoImportService",
      ]
    ),
    .target(
      name: "QRSessionService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "QRSessionServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "CameraPermissionService",
        "QRSessionService",
      ],
      swiftSettings: [
        .swiftLanguageMode(.v5),
      ]
    ),
    .target(
      name: "PhotoViewerFeature",
      resources: [.process("Resources")]
    ),
    .target(
      name: "MediaFileService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "MediaFileServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "MediaFileService",
      ]
    ),
    .target(
      name: "MediaSessionService",
      dependencies: [.product(name: "Dependencies", package: "swift-dependencies")]
    ),
    .target(
      name: "MediaSessionServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "MediaSessionService",
      ]
    ),
    .target(
      name: "VideoPlaybackService",
      dependencies: [.product(name: "Dependencies", package: "swift-dependencies")]
    ),
    .target(
      name: "VideoPlaybackServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "MediaSessionService",
        "VideoPlaybackService",
      ]
    ),
    .target(
      name: "VideoPlayerFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "AudioPlayerFeature",
        "CommunityMarkdownService",
        "MediaFileService",
        "VideoPlaybackService",
        "VideoThumbnailService",
      ],
      resources: [.process("Resources")]
    ),
    .target(
      name: "VideoThumbnailService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "VideoThumbnailServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Nuke", package: "Nuke"),
        "MediaFileService",
        "VideoThumbnailService",
      ]
    ),
    .target(
      name: "AudioPlaybackService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "AudioPlaybackServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "AudioPlaybackService",
        "MediaFileService",
        "MediaSessionService",
      ]
    ),
    .target(
      name: "AudioPlayerFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "AudioPlaybackService",
        "CommunityMarkdownService",
      ],
      resources: [.process("Resources")]
    ),
    .target(
      name: "SyntaxHighlightingService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "SyntaxHighlightingServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "SwiftHighlight", package: "SwiftHighlight"),
        "SyntaxHighlightingService",
      ]
    ),
    .target(
      name: "CommunityMarkdownFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "ImageService", package: "Infrastructure"),
        .product(name: "NukeUI", package: "Nuke"),
        "AudioPlayerFeature",
        "CommunityMarkdownService",
        "FriendlyUIKit",
        "PhotoViewerFeature",
        "SyntaxHighlightingService",
        "VideoPlayerFeature",
      ],
      resources: [
        .process("Resources"),
      ]
    ),
    .target(
      name: "CommunityEditorFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Markdown", package: "swift-markdown"),
        .product(name: "Sharing", package: "swift-sharing"),
        .product(name: "SwiftNavigation", package: "swift-navigation"),
        "AudioPlayerFeature",
        "CommunityMarkdownFeature",
        "CommunityMarkdownService",
        "CommunityProfileService",
        "CommunityService",
        "FriendlyUIKit",
        "LinkEditorFeature",
      ],
      resources: [
        .process("Resources"),
      ]
    ),
    .target(
      name: "CommunityEditorFeatureLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "ImageService", package: "Infrastructure"),
        "CommunityEditorFeature",
        "CommunityProfileService",
        "FilesApi",
        "MediaFileService",
      ]
    ),
    .target(
      name: "CommunityService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "CommunityApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        "CommunityService",
      ]
    ),
    .target(name: "CommunityRichTextCoding", dependencies: ["CommunityService"]),
    .target(
      name: "CommunityApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Networking", package: "Infrastructure"),
        "CommunityApi",
        "CommunityRichTextCoding",
        "CommunityService",
      ]
    ),
    .target(
      name: "CommunityServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Models", package: "Domain"),
        "CommunityApi",
        "CommunityService",
      ]
    ),
    .target(
      name: "CommunityDraftService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        "CommunityService",
      ]
    ),
    .target(
      name: "CommunityDraftServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "CommunityDraftService",
        "CommunityMarkdownService",
        "CommunityService",
      ]
    ),
    .target(
      name: "CommunityProfileService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        "CommunityService",
      ]
    ),
    .target(
      name: "CommunityProfileServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "AccountStorageService", package: "Infrastructure"),
        "AccountSessionService",
        "CommunityProfileService",
        "CommunityService",
        "FilesApi",
        "FriendsApi",
        "ProfileApi",
      ]
    ),
    .target(
      name: "CommunityPostListFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Sharing", package: "swift-sharing"),
        .product(name: "Models", package: "Domain"),
        "CommunityService",
      ]
    ),
    .target(
      name: "CommunityFeature",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "ImageService", package: "Infrastructure"),
        .product(name: "Models", package: "Domain"),
        .product(name: "NukeUI", package: "Nuke"),
        .product(name: "SwiftNavigation", package: "swift-navigation"),
        "ActivityService",
        "CommunityDraftService",
        "CommunityEditorFeature",
        "CommunityMarkdownFeature",
        "CommunityMarkdownService",
        "CommunityPostListFeature",
        "CommunityProfileService",
        "CommunityService",
        "FriendlyUIKit",
        "PostTranslationService",
        "VideoPlayerFeature",
      ],
      resources: [
        .process("Resources"),
      ]
    ),
    .target(
      name: "CommunityFeatureLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "CommunityFeature",
        "CommunityMarkdownService",
      ]
    ),
    .target(
      name: "CommunityRootFeature",
      dependencies: [
        "ActivityRootFeature",
        "CommunityFeature",
        "ProfileFeature",
      ],
      resources: [
        .process("Resources"),
      ]
    ),
    .target(
      name: "DiscoveryFeedService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "EmailAuthService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "FriendAccessService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "PostTranslationService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "PostTranslationServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        "PostTranslationService",
      ]
    ),
    .target(
      name: "ProfileFormService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "ProfileService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "CommunityMarkdownService",
      ]
    ),
    .target(
      name: "AccountSessionServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AccountSessionService",
        "CommunityDraftService",
        "PushRegistrationService",
      ]
    ),
    .target(
      name: "DiscoveryFeedServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "DiscoveryFeedService",
        "FeedApi",
        "FilesApi",
        "FriendsApi",
      ]
    ),
    .target(
      name: "EmailAuthServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AccountSessionService",
        "AuthApi",
        "EmailAuthService",
        "ProfileApi",
        "PushRegistrationService",
      ]
    ),
    .target(
      name: "FriendAccessServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        "AccountSessionService",
        "AddFriendService",
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "FriendAccessService",
      ]
    ),
    .target(
      name: "InvitationService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "InvitationServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "QRCode", package: "QRCode"),
        "FriendsApi",
        "InvitationService",
      ],
      resources: [.copy("Resources/InvitationIcon.png")]
    ),
    .target(
      name: "ProfileFormServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AuthApi",
        "FilesApi",
        "ProfileApi",
        "ProfileFormService",
        "PushRegistrationService",
      ]
    ),
    .target(
      name: "ProfileServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AccountSessionService",
        "CommunityMarkdownService",
        "FilesApi",
        "FriendsApi",
        "ProfileApi",
        "ProfileService",
      ]
    ),
    .target(
      name: "PushPlatformApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "PushPlatformApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "FirebaseCore", package: "firebase-ios-sdk"),
        .product(name: "FirebaseMessaging", package: "firebase-ios-sdk"),
        "PushPlatformApi",
      ]
    ),
    .target(
      name: "PushRegistrationService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "PushRegistrationServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "StorageService", package: "Infrastructure"),
        "PushPlatformApi",
        "PushRegistrationService",
        "PushTokenRegistrationService",
      ]
    ),
    .target(
      name: "PushTokenRegistrationService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "PushTokenRegistrationServiceLive",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AuthApi",
        "PushTokenRegistrationService",
      ]
    ),
    .target(
      name: "NotificationDetailsApi",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
      ]
    ),
    .target(
      name: "NotificationDetailsApiLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "CommunityMarkdownService",
        "FilesApi",
        "NotificationDetailsApi",
      ]
    ),
    .target(
      name: "NotificationOpeningService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "ActivityService",
        "CommunityProfileService",
        "NotificationDetailsApi",
      ]
    ),
    .target(
      name: "NotificationOpeningServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "ActivityService",
        "CommunityProfileService",
        "CommunityService",
        "NotificationDetailsApi",
        "NotificationOpeningService",
      ]
    ),
    .target(
      name: "NotificationEnrichmentService",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "NotificationEnrichmentServiceLive",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "NotificationAvatarService", package: "Infrastructure"),
        .product(name: "NotificationSessionStorage", package: "Infrastructure"),
        "NotificationDetailsApi",
        "NotificationEnrichmentService",
      ],
      resources: [.process("Resources")]
    ),
    .target(
      name: "NotificationExtensionDependencies",
      dependencies: [
        .product(name: "NetworkingLive", package: "Infrastructure"),
        .product(name: "NotificationAvatarServiceLive", package: "Infrastructure"),
        .product(name: "NotificationSessionStorageLive", package: "Infrastructure"),
        "FilesApiLive",
        "NotificationDetailsApiLive",
        "NotificationEnrichmentServiceLive",
      ]
    ),
    .target(
      name: "LiveDependencies",
      dependencies: [
        .product(name: "AccountStorageServiceLive", package: "Infrastructure"),
        .product(name: "ImageServiceLive", package: "Infrastructure"),
        .product(name: "NetworkingLive", package: "Infrastructure"),
        .product(name: "NotificationSessionStorageLive", package: "Infrastructure"),
        .product(name: "StorageServiceLive", package: "Infrastructure"),
        "AccountSessionServiceLive",
        "ActivityApiLive",
        "ActivityServiceLive",
        "AddFriendServiceLive",
        "AudioPlaybackServiceLive",
        "AuthApiLive",
        "CameraPermissionServiceLive",
        "CommunityApiLive",
        "CommunityDraftServiceLive",
        "CommunityEditorFeatureLive",
        "CommunityFeatureLive",
        "CommunityProfileServiceLive",
        "CommunityServiceLive",
        "DiscoveryFeedServiceLive",
        "EmailAuthServiceLive",
        "FeedApiLive",
        "FilesApiLive",
        "FriendAccessServiceLive",
        "FriendsApiLive",
        "InvitationServiceLive",
        "MediaFileServiceLive",
        "MediaSessionServiceLive",
        "NotificationDetailsApiLive",
        "NotificationOpeningServiceLive",
        "PostTranslationServiceLive",
        "ProfileApiLive",
        "ProfileFormServiceLive",
        "ProfileServiceLive",
        "PushPlatformApiLive",
        "PushRegistrationServiceLive",
        "PushTokenRegistrationServiceLive",
        "QRPhotoImportServiceLive",
        "QRSessionServiceLive",
        "SyntaxHighlightingServiceLive",
        "VideoPlaybackServiceLive",
        "VideoThumbnailServiceLive",
      ]
    ),
    .testTarget(
      name: "AuthFeatureTests",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "AuthApi",
        "AuthApiLive",
        "AuthFeature",
        "EmailAuthService",
      ]
    ),
    .testTarget(
      name: "NotificationDetailsApiTests",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "FilesApi",
        "NotificationDetailsApi",
        "NotificationDetailsApiLive",
      ]
    ),
    .testTarget(
      name: "NotificationOpeningServiceTests",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "ActivityService",
        "CommunityProfileService",
        "CommunityService",
        "NotificationDetailsApi",
        "NotificationOpeningService",
        "NotificationOpeningServiceLive",
      ]
    ),
    .testTarget(
      name: "NotificationEnrichmentServiceTests",
      dependencies: [
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "NotificationSessionStorage", package: "Infrastructure"),
        "NotificationDetailsApi",
        "NotificationEnrichmentService",
        "NotificationEnrichmentServiceLive",
      ]
    ),
    .testTarget(
      name: "ProfileFeatureTests",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "CustomDump", package: "swift-custom-dump"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "CommunityMarkdownService",
        "DiscoveryFeedService",
        "FeedFeature",
        "FilesApi",
        "FriendsApi",
        "FriendlyUIKit",
        "ProfileApi",
        "ProfileApiLive",
        "ProfileFeature",
        "ProfileService",
        "ProfileServiceLive",
      ]
    ),
    .testTarget(
      name: "PushTokenRegistrationServiceTests",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        "AuthApi",
        "PushTokenRegistrationService",
        "PushTokenRegistrationServiceLive",
      ]
    ),
    .testTarget(
      name: "ActivityFeatureTests",
      dependencies: [
        .product(name: "CustomDump", package: "swift-custom-dump"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Networking", package: "Infrastructure"),
        "ActivityApi",
        "ActivityApiLive",
        "ActivityDiscussionFeature",
        "ActivityFeature",
        "ActivityService",
        "ActivityServiceLive",
        "CommunityApi",
        "CommunityProfileService",
        "CommunityService",
        "PushRegistrationService",
      ]
    ),
    .testTarget(
      name: "CommunityDraftServiceLiveTests",
      dependencies: [
        .product(name: "CustomDump", package: "swift-custom-dump"),
        "CommunityDraftService",
        "CommunityDraftServiceLive",
        "CommunityService",
      ]
    ),
    .testTarget(
      name: "CommunityFeatureTests",
      dependencies: [
        .product(name: "AccountStorageService", package: "Infrastructure"),
        .product(name: "CustomDump", package: "swift-custom-dump"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        "ActivityService",
        "CommunityApi",
        "CommunityApiLive",
        "CommunityDraftService",
        "CommunityDraftServiceLive",
        "CommunityEditorFeature",
        "CommunityFeature",
        "CommunityMarkdownService",
        "CommunityProfileService",
        "CommunityService",
        "CommunityServiceLive",
        "PostTranslationService",
      ]
    ),
    .testTarget(
      name: "PostTranslationServiceTests",
      dependencies: [
        .product(name: "CustomDump", package: "swift-custom-dump"),
        "CommunityMarkdownService",
        "PostTranslationService",
        "PostTranslationServiceLive",
      ]
    ),
    .testTarget(
      name: "CommunityMarkdownServiceTests",
      dependencies: [
        .product(name: "CustomDump", package: "swift-custom-dump"),
        "CommunityMarkdownService",
      ]
    ),
    .testTarget(
      name: "CommunityEditorFeatureTests",
      dependencies: [
        .product(name: "CustomDump", package: "swift-custom-dump"),
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesTestSupport", package: "swift-dependencies"),
        .product(name: "ImageService", package: "Infrastructure"),
        .product(name: "ImageServiceLive", package: "Infrastructure"),
        .product(name: "Models", package: "Domain"),
        .product(name: "Networking", package: "Infrastructure"),
        .product(name: "Nuke", package: "Nuke"),
        "CommunityEditorFeature",
        "CommunityEditorFeatureLive",
        "CommunityMarkdownFeature",
        "CommunityMarkdownService",
        "CommunityProfileService",
        "CommunityService",
        "FilesApi",
        "FilesApiLive",
        "LinkEditorFeature",
        "MediaFileService",
      ]
    ),
    .testTarget(
      name: "CommunityMarkdownFeatureTests",
      dependencies: [
        "AudioPlayerFeature",
        "CommunityMarkdownFeature",
        "CommunityMarkdownService",
        "FriendlyUIKit",
        "MediaFileService",
        "MediaFileServiceLive",
        "PhotoViewerFeature",
        "SyntaxHighlightingService",
        "SyntaxHighlightingServiceLive",
        "VideoPlayerFeature",
      ]
    ),
  ]
)
