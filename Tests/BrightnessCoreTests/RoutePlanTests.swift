import Testing
import BrightnessCore

@Suite struct RoutePlanTests {
    @Test func triesDirectFirstThenEachHubPortInOrder() {
        #expect(RoutePlan.candidates(hasDirect: true, hubPorts: [HubPort(2), HubPort(1)])
            == [.direct, .hub(HubPort(1)), .hub(HubPort(2))])
    }

    @Test func triesOnlyTheHubWhenThereIsNoDirectChannel() {
        #expect(RoutePlan.candidates(hasDirect: false, hubPorts: [HubPort(1)]) == [.hub(HubPort(1))])
    }

    @Test(arguments: [
        (true, false, false, Unreachable.builtIn),
        (false, false, false, .noChannel),
        (false, true, false, .noAnswer),
        (false, false, true, .noAnswer),
    ])
    func explainsWhyADisplayCannotBeControlled(isBuiltIn: Bool, hasDirect: Bool, hasHub: Bool, reason: Unreachable) {
        #expect(RoutePlan.unreachable(isBuiltIn: isBuiltIn, hasDirect: hasDirect, hasHub: hasHub) == reason)
    }
}
