import Testing

struct ProblemStateTests {
    @Test func a_read_does_not_clear_a_failed_change() {
        var problem = ProblemState()
        problem.failed("x", isWrite: true)
        problem.succeeded(isWrite: false)
        #expect(problem.message == "x")
    }

    @Test func a_change_clears_it() {
        var problem = ProblemState()
        problem.failed("x", isWrite: true)
        problem.succeeded(isWrite: true)
        #expect(problem.message == nil)
    }

    @Test func a_read_clears_a_failed_read() {
        var problem = ProblemState()
        problem.failed("x", isWrite: false)
        problem.succeeded(isWrite: false)
        #expect(problem.message == nil)
    }

    @Test func dismiss_clears_it() {
        var problem = ProblemState()
        problem.failed("x", isWrite: true)
        problem.dismiss()
        #expect(problem.message == nil)
        // Nothing of the dismissed change is left to hide a later failure.
        problem.failed("y", isWrite: false)
        #expect(problem.message == "y")
    }

    @Test func a_failed_read_replaces_nothing_newer() {
        var problem = ProblemState()
        problem.failed("write", isWrite: true)
        problem.failed("read", isWrite: false)
        #expect(problem.message == "write")
        problem.succeeded(isWrite: false)
        #expect(problem.message == "write")
    }
}
