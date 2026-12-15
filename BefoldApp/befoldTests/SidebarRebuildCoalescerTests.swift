@testable import befold
import Testing

/// 組み直しの予約が、同じ時期の依頼を 1 回へまとめ、取り消しで走らなくなることを測る。
@Suite
@MainActor
struct SidebarRebuildCoalescerTests {
    @Test("予約中に重ねた依頼は 1 回の組み直しにまとまり、走り始めで予約が外れる")
    func coalescesRequestsWhilePending() async {
        let coalescer = SidebarRebuildCoalescer()
        var runs = 0
        coalescer.schedule { runs += 1 }
        coalescer.schedule { runs += 1 }
        let pending = coalescer.pending
        await pending?.value
        #expect(runs == 1)
        #expect(!coalescer.isPending)
    }

    @Test("取り消した予約は組み直しを走らせない")
    func cancelledRequestDoesNotRun() async {
        let coalescer = SidebarRebuildCoalescer()
        var runs = 0
        coalescer.schedule { runs += 1 }
        let pending = coalescer.pending
        coalescer.cancel()
        await pending?.value
        #expect(runs == 0)
        #expect(!coalescer.isPending)
    }
}
