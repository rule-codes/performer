// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "performer",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    products: [
        .library(name: "Performer", targets: ["Performer"]),
        .library(name: "Performer Stage", targets: ["Performer Stage"]),
        .library(name: "Performer Test Support", targets: ["Performer Test Support"]),
    ],
    traits: [
        .trait(name: "Stage", description: "Performer Stage: a whole program of parts and effects heard on a Signal bus")
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/acoustics-room", branch: "main"),
        .package(url: "https://github.com/rule-codes/instrument", branch: "main"),
        .package(url: "https://github.com/rule-codes/acoustics", branch: "main", traits: ["String"]),
        .package(url: "https://github.com/rule-codes/signal", branch: "main"),
        .package(url: "https://github.com/rule-codes/easing", branch: "main"),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-cache", branch: "main"),
        .package(url: "https://github.com/rule-codes/fingerprint", branch: "main"),
        .package(url: "https://github.com/rule-codes/ieee-754", branch: "main"),
        .package(url: "https://github.com/rule-codes/nist-fips-180", branch: "main"),
        .package(url: "https://github.com/rule-codes/numeric", branch: "main"),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
        .package(url: "https://github.com/rule-codes/random", branch: "main"),
        .package(url: "https://github.com/rule-codes/rate", branch: "main"),
        .package(url: "https://github.com/rule-codes/threefry", branch: "main"),
        .package(url: "https://github.com/rule-codes/pair", branch: "main"),
        .package(url: "https://github.com/rule-codes/rational", branch: "main"),
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
    ],
    targets: [
        .target(
            name: "Performer",
            dependencies: [
                .product(name: "Pair", package: "pair"),
                .product(name: "Instrument", package: "instrument"),
                .product(name: "Instrument Kettledrum", package: "instrument"),
                .product(name: "Instrument Trumpet", package: "instrument"),
                .product(name: "Acoustics String", package: "acoustics"),
                .product(name: "Easing", package: "easing"),
                .product(name: "Random", package: "random"),
                .product(name: "Numeric", package: "numeric"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions"),
                .product(name: "Product Macro", package: "product"),
            ]
        ),
        .target(
            name: "Performer Stage",
            dependencies: [
                .target(name: "Performer"),
                .product(name: "Acoustics Room", package: "acoustics-room", condition: .when(traits: ["Stage"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Stage"])),
                .product(name: "File Cache", package: "file-cache", condition: .when(traits: ["Stage"])),
                .product(name: "Fingerprint", package: "fingerprint", condition: .when(traits: ["Stage"])),
                .product(name: "IEEE 754", package: "ieee-754", condition: .when(traits: ["Stage"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Stage"])),
                .product(name: "Rate", package: "rate", condition: .when(traits: ["Stage"])),
                .product(name: "Signal", package: "signal", condition: .when(traits: ["Stage"])),
                .product(name: "Threefry", package: "threefry", condition: .when(traits: ["Stage"])),
            ],
            plugins: [.plugin(name: "File Cache Edition", package: "file-cache")]
        ),
        .target(
            name: "Performer Test Support",
            dependencies: [
                .target(name: "Performer"),
                .product(name: "Acoustics String", package: "acoustics"),
            ]
        ),
        .testTarget(
            name: "Performer Stage Tests",
            dependencies: [
                .target(name: "Performer Stage"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Stage"])),
                .product(name: "File Cache", package: "file-cache", condition: .when(traits: ["Stage"])),
                .product(name: "Rate", package: "rate", condition: .when(traits: ["Stage"])),
                .product(name: "Signal", package: "signal"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .testTarget(
            name: "Performer Tests",
            dependencies: [
                .target(name: "Performer"),
                .target(name: "Performer Test Support"),
                .product(name: "Pair", package: "pair"),
                .product(name: "Rational", package: "rational"),
                .product(name: "Signal", package: "signal"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions"),
                .product(name: "Random", package: "random"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
