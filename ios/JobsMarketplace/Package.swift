// swift-tools-version: 5.10
// SPM manifest purely so the folder opens cleanly in Xcode as a workspace.
// Run the app by opening the generated Xcode project (see README) or by
// creating a new iOS App target and adding the sources in JobsMarketplace/.
import PackageDescription

let package = Package(
    name: "JobsMarketplace",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "JobsMarketplace", targets: ["JobsMarketplace"]),
    ],
    targets: [
        .target(name: "JobsMarketplace", path: "JobsMarketplace"),
    ]
)
