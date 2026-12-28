import XCTest
@testable import BrewBar

final class BrewBarTests: XCTestCase {
    func testDecodesBrewServicesJSON() throws {
        let json = """
        [
          {"name":"redis","status":"started","user":"muke","file":"/opt/homebrew/opt/redis.plist","exit_code":null},
          {"name":"mysql@8.4","status":"error","user":null,"file":"/opt/homebrew/opt/mysql.plist","exit_code":1}
        ]
        """
        let services = try JSONDecoder().decode([BrewService].self, from: Data(json.utf8))
        XCTAssertEqual(services.count, 2)
        XCTAssertTrue(services[0].isRunning)
        XCTAssertFalse(services[0].requiresRoot)
        XCTAssertTrue(services[1].isError)
        XCTAssertEqual(services[1].exitCode, 1)
        XCTAssertEqual(services[1].detailLabel, "错误 · 退出码 1")
    }

    func testSortsRunningFirst() {
        let items = [
            BrewService(name: "alpha", status: "none", user: nil, file: nil, exitCode: nil),
            BrewService(name: "zeta", status: "started", user: nil, file: nil, exitCode: nil),
            BrewService(name: "beta", status: "stopped", user: nil, file: nil, exitCode: nil),
        ]
        let sorted = ServicesModel.sorted(items.map(ManagedItem.init(brew:)))
        XCTAssertEqual(sorted.map(\.name), ["zeta", "alpha", "beta"])
    }

    func testTokenizerHandlesQuotes() {
        let argv = ShellTokenizer.split("redis-server '/opt/homebrew/etc/my redis.conf' --port 6379")
        XCTAssertEqual(argv, ["redis-server", "/opt/homebrew/etc/my redis.conf", "--port", "6379"])
        XCTAssertEqual(ShellTokenizer.split("  "), [])
    }

    func testDetectsRootServices() {
        let daemon = BrewService(name: "x", status: "started", user: "root", file: "/Library/LaunchDaemons/x.plist", exitCode: nil)
        XCTAssertTrue(daemon.requiresRoot)
        let user = BrewService(name: "y", status: "started", user: "muke", file: "/opt/homebrew/opt/y.plist", exitCode: nil)
        XCTAssertFalse(user.requiresRoot)
    }
}
