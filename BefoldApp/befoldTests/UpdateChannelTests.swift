@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

@Suite
struct UpdateChannelTests {
    @Test
    func defaultChannelIsStable() {
        let storage = InMemoryKeyValueStorage()
        #expect(UpdateChannel.read(from: storage) == .stable)
    }

    @Test
    func developChannelIsReadFromDefaults() {
        let storage = InMemoryKeyValueStorage()
        storage.set("develop", forKey: "UpdateChannel")
        #expect(UpdateChannel.read(from: storage) == .develop)
    }

    @Test
    func unknownValueFallsBackToStable() {
        let storage = InMemoryKeyValueStorage()
        storage.set("unknown", forKey: "UpdateChannel")
        #expect(UpdateChannel.read(from: storage) == .stable)
    }

    @Test("stable チャネルの feedURLString は配布サイトの appcast.xml を指す")
    func stableFeedURLString() {
        #expect(UpdateChannel.stable.feedURLString ==
            "https://befold.degino.com/appcast.xml")
    }

    @Test("develop チャネルの feedURLString は配布サイトの appcast-develop.xml を指す")
    func developFeedURLString() {
        #expect(UpdateChannel.develop.feedURLString ==
            "https://befold.degino.com/appcast-develop.xml")
    }
}
