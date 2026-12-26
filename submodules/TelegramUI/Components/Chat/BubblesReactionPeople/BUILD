load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "BubblesReactionPeople",
    module_name = "BubblesReactionPeople",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/AccountContext",
        "//submodules/AsyncDisplayKit",
        "//submodules/AvatarNode",
        "//submodules/ComponentFlow",
        "//submodules/ContextUI",
        "//submodules/Display",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/TelegramCore",
        "//submodules/TelegramPresentationData",
        "//submodules/TelegramUI/Components/EmojiTextAttachmentView",
        "//submodules/TelegramUI/Components/GlassBackgroundComponent",
        "//submodules/TextFormat",
    ],
    visibility = [
        "//visibility:public",
    ],
)
