load("@rules_cc//cc:objc_library.bzl", "objc_library")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@build_bazel_rules_apple//apple:ios.bzl", "ios_unit_test")
load("@build_bazel_rules_apple//apple/testing/default_runner:ios_test_runner.bzl", "ios_test_runner")

objc_library(
    name = "BubblesAvatarKit",
    enable_modules = True,
    module_name = "BubblesAvatarKit",
    srcs = [
        "ObjC/BubblesAvatarKit/BubblesAvatarKit.m",
    ],
    hdrs = [
        "ObjC/BubblesAvatarKit/BubblesAvatarKit.h",
    ],
    copts = [
        "-Werror",
    ],
    includes = [
        "ObjC",
    ],
    sdk_frameworks = [
        "Foundation",
        "UIKit",
    ],
)

swift_library(
    name = "BubblesMemoji",
    module_name = "BubblesMemoji",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        ":BubblesAvatarKit",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
    ],
    visibility = [
        "//visibility:public",
    ],
)

swift_library(
    name = "BubblesMemojiTestsLib",
    testonly = True,
    srcs = glob([
        "Tests/**/*.swift",
    ]),
    deps = [
        ":BubblesMemoji",
    ],
)

# The runner MUST pin a real device/OS: the default runner picks an invalid
# device and the test process exits 15.
ios_test_runner(
    name = "BubblesMemojiTestRunner",
    device_type = "iPhone 17",
    os_version = "26.5",
)

ios_unit_test(
    name = "BubblesMemojiTests",
    minimum_os_version = "15.0",
    runner = ":BubblesMemojiTestRunner",
    deps = [
        ":BubblesMemojiTestsLib",
    ],
    visibility = [
        "//visibility:public",
    ],
)
