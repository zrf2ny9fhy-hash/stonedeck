import Foundation
@testable import StoneDeckCore

extension CoreChecks {
    static func rankCoordinator() throws {
        let d8 = RankPosition(league: .diamond, tier: 8)
        let d7 = RankPosition(league: .diamond, tier: 7)
        let time = Date(timeIntervalSince1970: 500)
        var state = RankCoordinator()
        var book = RankBook()
        @discardableResult
        func send(_ source: RankInput, _ position: RankPosition, _ stars: Int?,
                  _ token: String? = nil, _ mode: RankedLadder = .standard) -> Bool {
            guard let reading = state.submit(source, ladder: mode, position: position,
                                             stars: stars, token: token, now: time) else { return false }
            book.apply(reading)
            return true
        }
        expect(!send(.lobby, d8, 2))
        expect(!send(.lobby, d7, 1, nil, .wild))
        expect(send(.lobby, d8, 2))
        _ = state.sync(token: "a", ladder: nil, ended: false, now: time)
        expect(state.sync(token: "a", ladder: .standard, ended: false, now: time))
        expect(state.game?.stars == 2 && state.lobby == nil)
        expect(!send(.inGame, d8, nil, "a"))
        expect(!send(.lobby, d7, 1))
        expect(send(.inGame, d8, nil, "a"))
        expect(state.game?.stars == 2)
        expect(send(.manual, d8, 0, nil, .wild))
        expect(!state.locked)
        expect(!send(.inGame, d7, nil, "a"))
        expect(send(.inGame, d7, nil, "a"))
        expect(state.game?.stars == nil && book.stars["standard"] == nil)
        expect(send(.manual, d7, 2))
        expect(state.locked)
        for _ in 0..<2 {
            expect(!send(.inGame, d8, nil, "a"))
            expect(!send(.postGame, d7, 1, "a"))
        }
        expect(!state.sync(token: "a", ladder: .standard, ended: false))
        expect(state.game?.stars == 2)
        expect(state.sync(token: "a", ladder: .standard, ended: true))
        expect(!send(.postGame, d7, 1, "a"))
        expect(send(.postGame, d7, 1, "a"))
        expect(book.stars["standard"] == 1 && state.game?.stars == 2)
        expect(book.stars["wild"] == 0)
        let restored = try JSONDecoder().decode(RankBook.self, from: JSONEncoder().encode(book))
        expect(restored == book)
        expect(state.sync(token: "b", ladder: .wild, ended: false))
        expect(state.locked && state.game?.stars == 0)
        state.rescan(.wild)
        expect(!state.locked)
        expect(state.sync(token: "b", ladder: .wild, ended: true))
        expect(!send(.postGame, d8, 1, "b", .wild))
        expect(!send(.lobby, d7, 0, nil, .wild))
        expect(send(.lobby, d7, 0, nil, .wild))
        expect(!send(.postGame, d8, 1, "b", .wild))
        expect(state.sync(token: "c", ladder: .wild, ended: false, now: time.addingTimeInterval(60)))
        expect(state.game == nil)
        for _ in 0..<2 {
            expect(!send(.inGame, d7, nil, "b", .wild))
            expect(!send(.inGame, d8, nil, "c"))
            expect(!send(.inGame, d8, 1, "c", .wild))
        }
        expect(!send(.manual, d7, 4))
        expect(!send(.manual, RankPosition(legendRank: 100), 1))
    }
}
