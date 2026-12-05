// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "StudyPlan",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "StudyPlanCore", targets: ["StudyPlanCore"])],
    targets: [
        .target(name: "StudyPlanCore", path: "Sources/StudyPlanCore"),
        .testTarget(
            name: "StudyPlanCoreTests",
            dependencies: ["StudyPlanCore"],
            path: "Tests/StudyPlanCoreTests"
        )
    ]
)
