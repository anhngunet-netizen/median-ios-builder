import Foundation
import ProjectDescription

let env = ProcessInfo.processInfo.environment
let projectName = env["TUIST_PROJECT_NAME"] ?? "MedianIOS"
let targetName = env["TUIST_TARGET_NAME"] ?? "Median"
let bundleId = env["TUIST_BUNDLE_ID"] ?? "vn.edukit.ios"
let appName = env["TUIST_APP_NAME"] ?? "EduKit App"
let marketingVersion = env["TUIST_MARKETING_VERSION"] ?? "1.0.0"
let projectVersion = env["TUIST_PROJECT_VERSION"] ?? "1"

var resourceList: [ResourceFileElement] = [
    "LeanIOS/appConfig.json",
    "LeanIOS/customCSS.css",
    "LeanIOS/customJS.js",
    "LeanIOS/Images.xcassets"
]

if FileManager.default.fileExists(atPath: "LeanIOS/local_site") {
    resourceList.append(.folderReference(path: "LeanIOS/local_site"))
}

let project = Project(
    name: projectName,
    targets: [
        .target(
            name: targetName,
            destinations: .iOS,
            product: .app,
            bundleId: bundleId,
            deploymentTargets: .iOS("14.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": .string(appName),
                "CFBundleShortVersionString": .string(marketingVersion),
                "CFBundleVersion": .string(projectVersion),
                "UILaunchScreen": .dictionary([:]),
                "NSAppTransportSecurity": .dictionary([
                    "NSAllowsArbitraryLoads": .boolean(true)
                ]),
                "NSCameraUsageDescription": .string("Cho phép ứng dụng truy cập Camera khi trang web yêu cầu."),
                "NSPhotoLibraryUsageDescription": .string("Cho phép ứng dụng truy cập Thư viện ảnh để tải tệp lên."),
                "NSLocationWhenInUseUsageDescription": .string("Cho phép ứng dụng truy cập Vị trí khi trang web yêu cầu.")
            ]),
            sources: ["LeanIOS/Sources/**"],
            resources: ResourceFileElements(resources: resourceList)
        )
    ]
)
