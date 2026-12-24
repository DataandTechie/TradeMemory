import Foundation
import Testing
@testable import TradeMemoryCore

@Suite struct FeedTests {
    private func feed(_ filter: FeedFilter, follows: FollowList = FollowList(), interests: [String] = []) -> [FeedItem] {
        FeedBuilder.build(
            cards: SearchTests.publicDocuments.map { ($0.card, $0.evidence) },
            viewer: UserProfile(displayName: "V", interests: interests, joinedAt: testNow), follows: follows, filter: filter, now: testNow)
    }

    @Test func safetyConcernsAreNeverRecommended() {
        #expect(!feed(.recommended).contains { $0.evidence.standing == .safetyConcern })
        #expect(!feed(.mostConfirmed).contains { $0.evidence.standing == .safetyConcern })
        #expect(feed(.unresolved).contains { $0.evidence.standing == .safetyConcern })
    }

    @Test func followedBrandsComeFirstAndSayWhy() {
        let items = feed(.recommended, follows: FollowList(brands: ["Testora"]))
        #expect(items.prefix(2).allSatisfy { $0.reason == .followedBrand("Testora") })
        #expect(items[2].reason != .followedBrand("Testora"))
    }

    @Test func mostConfirmedCountsPeople() {
        #expect(feed(.mostConfirmed).first?.evidence.successfulTechnicians == 3)
    }

    @Test func otherFilters() {
        #expect(feed(.expertReviewed).count == 4)
        #expect(feed(.regional).count == 1)
        #expect(feed(.newest).first?.card.content.title.hasPrefix("Dishwasher keypad") == true)
    }
}
