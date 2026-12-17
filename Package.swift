// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "stonedeck",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "StoneDeckCore", targets: ["EmberstoneCore"]),
        .executable(name: "stonedeck", targets: ["Emberstone"]),
    ],
    targets: [
        .target(
            name: "EmberstoneCore",
            resources: [
                .copy("Resources/cards_zhCN.json"),
                .copy("Resources/archetypes_zhCN.json"),
                .copy("Resources/card_relations.json"),
                .copy("Resources/format_standard.json"),
                .copy("Resources/format_wild.json"),
                .copy("Resources/format_arena.json"),
                .copy("Resources/key_cards_zhCN.json"),
                .copy("Resources/rune_blood.png"),
                .copy("Resources/rune_frost.png"),
                .copy("Resources/rune_unholy.png"),
            ]
        ),
        .executableTarget(
            name: "Emberstone",
            dependencies: ["EmberstoneCore"]
        ),
        .executableTarget(
            name: "EmberstoneSelfTest",
            dependencies: ["EmberstoneCore"],
            path: "Tests/EmberstoneSelfTest"
        ),
    ],
    swiftLanguageModes: [.v5]
)
