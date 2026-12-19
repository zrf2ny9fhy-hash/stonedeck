import Foundation

let checks: [(String, () throws -> Void)] = [
    ("cardDatabaseLoads", CoreChecks.cardDatabaseLoads),
    ("deckstringImportRealDeck", CoreChecks.deckstringImportRealDeck),
    ("deckstringUnderlyingStructure", CoreChecks.deckstringUnderlyingStructure),
    ("deckExportRoundTrip", CoreChecks.deckExportRoundTrip),
    ("textDeckImportWithHearthstoneExportFormat", CoreChecks.textDeckImportWithHearthstoneExportFormat),
    ("textDeckImportSimpleLines", CoreChecks.textDeckImportSimpleLines),
    ("textDeckImportReportsUnknownCards", CoreChecks.textDeckImportReportsUnknownCards),
    ("deckImportErrors", CoreChecks.deckImportErrors),
    ("logLocatorUsesNewestSession", CoreChecks.logLocatorUsesNewestSession),
    ("logLocatorFindsDecksLog", CoreChecks.logLocatorFindsDecksLog),
    ("logConfigMergePreservesOtherSections", CoreChecks.logConfigMergePreservesOtherSections),
    ("decksLogParserReadsCollectionAndStartedDeck", CoreChecks.decksLogParserReadsCollectionAndStartedDeck),
    ("localIdentityPrefersMetaBattleTagAndAccount", CoreChecks.localIdentityPrefersMetaBattleTagAndAccount),
    ("localIdentityIgnoresUnknownMetaPlayerName", CoreChecks.localIdentityIgnoresUnknownMetaPlayerName),
    ("startOfGameTriggerTracksHiddenDeckCard", CoreChecks.startOfGameTriggerTracksHiddenDeckCard),
    ("copiedCardRevealsSource", CoreChecks.copiedCardRevealsSource),
    ("snapshotTracksEffectsAndKnownDeck", CoreChecks.snapshotTracksEffectsAndKnownDeck),
    ("snapshotTracksTornAndBurnedCards", CoreChecks.snapshotTracksTornAndBurnedCards),
    ("snapshotTracksTurnStartTime", CoreChecks.snapshotTracksTurnStartTime),
    ("absoluteLogTimesAndMidnight", CoreChecks.absoluteLogTimesAndMidnight),
    ("historyEnvelopeMigration", CoreChecks.historyEnvelopeMigration),
    ("choiceRecordsAndDiscoverClassification", CoreChecks.choiceRecordsAndDiscoverClassification),
    ("arenaRunAggregation", CoreChecks.arenaRunAggregation),
    ("dynamicCardLinksForPreviousCards", CoreChecks.dynamicCardLinksForPreviousCards),
    ("keyCardRecapFromDemoAndMerge", CoreChecks.keyCardRecapFromDemoAndMerge),
    ("keyCardCatalogOnlineUpdate", CoreChecks.keyCardCatalogOnlineUpdate),
    ("eventTimestampsAreRecorded", CoreChecks.eventTimestampsAreRecorded),
    ("replayRecordingRoundTrip", CoreChecks.replayRecordingRoundTrip),
    ("playstyleProfileLearnsHistoryAndMulligan", CoreChecks.playstyleProfileLearnsHistoryAndMulligan),
    ("deathKnightRuneRequirements", CoreChecks.deathKnightRuneRequirements),
    ("arenaOpeningBundle", CoreChecks.arenaOpeningBundle),
    ("arenaLogDraftTracking", CoreChecks.arenaLogDraftTracking),
    ("arenaLogChoosingHeroNotCounted", CoreChecks.arenaLogChoosingHeroNotCounted),
    ("questDiscrimination", CoreChecks.questDiscrimination),
    ("arenaCollectionRouting", CoreChecks.arenaCollectionRouting),
    ("arenaRedraftReplay", CoreChecks.arenaRedraftReplay),
    ("reconnectAndRewards", CoreChecks.reconnectAndRewards),
    ("rankCoordinator", CoreChecks.rankCoordinator),
    ("lobbyPagesAndDuration", CoreChecks.lobbyPagesAndDuration),
    ("combatFocus", CoreChecks.combatFocus),
    ("diagnosticReplay", CoreChecks.diagnosticReplay),
    ("arenaMatchIdentity", CoreChecks.arenaMatchIdentity),
    ("lobbyRatingIsolation", CoreChecks.lobbyRatingIsolation),
    ("changeEntityIdentitySurvivesStaleBracket", CoreChecks.changeEntityIdentitySurvivesStaleBracket),
    ("arenaRatingAndRankStarsOCR", CoreChecks.arenaRatingAndRankStarsOCR),
    ("deckEditorOCRFollowsCardsAndRunes", CoreChecks.deckEditorOCRFollowsCardsAndRunes),
    ("runeSlotDetectorReadsOfficialIcons", CoreChecks.runeSlotDetectorReadsOfficialIcons),
    ("classIconArtworkIsBundled", CoreChecks.classIconArtworkIsBundled),
    ("rankEmblemArtworkIsBundled", CoreChecks.rankEmblemArtworkIsBundled),
    ("deckInsertionTracksUnknownShuffleForBothSides", CoreChecks.deckInsertionTracksUnknownShuffleForBothSides),
    ("deckSelectionScreenNameMatching", CoreChecks.deckSelectionScreenNameMatching),
    ("discoveryPoolsAndDeckBottomText", CoreChecks.discoveryPoolsAndDeckBottomText),
    ("deckBottomTracking", CoreChecks.deckBottomTracking),
    ("semanticHoverRelations", CoreChecks.semanticHoverRelations),
    ("postMulliganChoiceDoesNotFlipLocal", CoreChecks.postMulliganChoiceDoesNotFlipLocal),
    ("demoScriptHasNoBuilderWarnings", CoreChecks.demoScriptHasNoBuilderWarnings),
    ("demoGameFullParse", CoreChecks.demoGameFullParse),
    ("demoMidGameStates", CoreChecks.demoMidGameStates),
    ("pendingPlayerNameTagsBeforeResolution", CoreChecks.pendingPlayerNameTagsBeforeResolution),
    ("mulliganReturnClearsDrawnMark", CoreChecks.mulliganReturnClearsDrawnMark),
    ("gameEndByConcede", CoreChecks.gameEndByConcede),
    ("deckDetectorProgressiveOnDemoGame", CoreChecks.deckDetectorProgressiveOnDemoGame),
    ("deckDetectorBlindModernLog", CoreChecks.deckDetectorBlindModernLog),
    ("snapshotMidSetupDoesNotLockDeckSlots", CoreChecks.snapshotMidSetupDoesNotLockDeckSlots),
    ("deckCompletionFillsHiddenDeckCards", CoreChecks.deckCompletionFillsHiddenDeckCards),
    ("deckWinStatsSummarize", CoreChecks.deckWinStatsSummarize),
    ("deckWinStatsFocusOnCurrentOpponent", CoreChecks.deckWinStatsFocusOnCurrentOpponent),
    ("deckWinStatsFiltersByDeckKey", CoreChecks.deckWinStatsFiltersByDeckKey),
    ("cardRelationsRules", CoreChecks.cardRelationsRules),
    ("realCardDBRelationsSanity", CoreChecks.realCardDBRelationsSanity),
    ("playModeAndStandardFilter", CoreChecks.playModeAndStandardFilter),
    ("learnedDeckAndPartialCompletion", CoreChecks.learnedDeckAndPartialCompletion),
    ("externalCardsDecode", CoreChecks.externalCardsDecode),
    ("opponentArchetypeGuess", CoreChecks.opponentArchetypeGuess),
    ("opponentDeckPlanImport", CoreChecks.opponentDeckPlanImport),
    ("deckVariantGroups", CoreChecks.deckVariantGroups),
    ("rankBracketStats", CoreChecks.rankBracketStats),
    ("rankClassBreakdown", CoreChecks.rankClassBreakdown),
    ("opponentNameBindingFromTagLines", CoreChecks.opponentNameBindingFromTagLines),
    ("p0LocalTrackingDetails", CoreChecks.p0LocalTrackingDetails),
    ("randomCastGlobalEffect", CoreChecks.randomCastGlobalEffect),
    ("arenaRotationCardPool", CoreChecks.arenaRotationCardPool),
    ("formatPoolsAreIndependent", CoreChecks.formatPoolsAreIndependent),
    ("rankPositionModel", CoreChecks.rankPositionModel),
    ("realLogSmoke", CoreChecks.realLogSmoke),
    ("battlegroundsSessionTracker", BattlegroundsChecks.sessionTracker),
    ("battlegroundsLeaderboardHoverGeometry", BattlegroundsChecks.hoverGeometry),
    ("battlegroundsRealLog", BattlegroundsChecks.realLogCheck),
    ("rankStarEmptySlotRegression", CoreChecks.rankStarEmptySlotRegression),
    ("battlegroundsBattleSimulator", BattlegroundsChecks.battleSimulator),
]
var failedChecks: [String] = []
for (name, body) in checks {
    let before = checkFailures.count
    do {
        try body()
    } catch {
        checkFailures.append("\(name): 未捕获错误 \(error)")
    }
    if checkFailures.count > before {
        failedChecks.append(name)
        print("✘ \(name)")
        for f in checkFailures[before...] { print("    - \(f)") }
    } else {
        print("✔ \(name)")
    }
}
print("\n\(checks.count - failedChecks.count)/\(checks.count) 组检查通过，共 \(checkCount) 条断言，失败 \(checkFailures.count) 条")
if !checkFailures.isEmpty { exit(1) }
