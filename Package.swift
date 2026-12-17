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
                .copy("Resources/class_warrior.png"),
                .copy("Resources/class_shaman.png"),
                .copy("Resources/class_rogue.png"),
                .copy("Resources/class_paladin.png"),
                .copy("Resources/class_hunter.png"),
                .copy("Resources/class_druid.png"),
                .copy("Resources/class_warlock.png"),
                .copy("Resources/class_mage.png"),
                .copy("Resources/class_priest.png"),
                .copy("Resources/class_demonhunter.png"),
                .copy("Resources/class_deathknight.png"),
                .copy("Resources/class_neutral.png"),
                .copy("Resources/rank_emblems"),
                .copy("Resources/rank_emblems_starless"),
                .copy("Resources/arena_wins_wings.png"),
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
