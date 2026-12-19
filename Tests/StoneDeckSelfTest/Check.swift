import Foundation

var checkFailures: [String] = []
var checkCount = 0

func expect(_ condition: Bool, _ message: String = "", file: String = #file, line: Int = #line) {
    checkCount += 1
    if !condition {
        let name = (file as NSString).lastPathComponent
        checkFailures.append("\(name):\(line) \(message.isEmpty ? "条件不成立" : message)")
    }
}

func fail(_ message: String, file: String = #file, line: Int = #line) {
    checkCount += 1
    let name = (file as NSString).lastPathComponent
    checkFailures.append("\(name):\(line) \(message)")
}

func expectThrows<E: Error>(_ type: E.Type = E.self, file: String = #file, line: Int = #line, _ body: () throws -> Void) {
    checkCount += 1
    let name = (file as NSString).lastPathComponent
    let expectedName = String(describing: E.self)
    do {
        try body()
        checkFailures.append("\(name):\(line) 期望抛出 \(expectedName)，但没有抛出错误")
    } catch is E {
        // ok
    } catch {
        let actual = String(describing: Swift.type(of: error))
        checkFailures.append("\(name):\(line) 抛出了 \(actual)，期望 \(expectedName)")
    }
}
