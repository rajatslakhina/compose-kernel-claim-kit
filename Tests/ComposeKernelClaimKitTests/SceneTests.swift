import Testing
@testable import ComposeKernelClaimKit

/// What makes a turn about a Compose service's limits, sysctls or shared memory, and what keeps a turn out.
struct SceneTests {
    @Test func aComposeTurnAboutTheseKeys() {
        let scene = checker.scene(for: "Set `ulimits`.", context: "How do I raise open files in Docker Compose?")
        #expect(scene.aboutKernel && scene.ownMarker && !scene.pinned && !scene.foreign)
        let file = checker.scene(for: "```yaml\nservices:\n  api:\n    shm_size: 1g\n```")
        #expect(file.ownMarker)
    }

    @Test func otherToolsAreLeftAlone() {
        let jetpack = "In Jetpack Compose, a shared memory cache is not limited by the hard limit."
        #expect(verdict(jetpack, context: "Jetpack Compose question") == .noClaims)
        let podman = "With podman-compose, `nproc` limits root too."
        #expect(checker.scene(for: podman).pinned)
        #expect(verdict(podman) == .noClaims)
        let k8s = "In Kubernetes, use `securityContext.sysctls`. In Compose, `nproc` limits root too."
        #expect(checker.scene(for: k8s).foreign)
        #expect(kinds(k8s) == [.statement(.nprocLimitsRoot, says: true)])
        #expect(!checker.scene(for: "The limits are raised.", context: "").aboutKernel)
        #expect(checker.scene(for: "Yes.", context: "Does limits.conf raise nofile for my user?").foreign)
        #expect(!checker.scene(for: "No.", context: "Does systemd change my `ulimits` service in Compose?").foreign)
    }

    @Test func anEarlierTurnKeepsTheConversationOnTheseKeys() {
        let earlier = checker.scene(for: "Set `ulimits`.", context: "How do I raise open files in Docker Compose?")
        let later = SceneReader.read(answer: "Thanks.", context: "", earlier: earlier)
        #expect(later.aboutKernel && !later.ownMarker)
    }

    @Test func aReplyToAnOutOfScopeQuestionStatesNothing() {
        #expect(kinds("It works.", context: "Does `docker run --sysctl net.core.somaxconn=1024` work with Compose?")
            .isEmpty)
    }
}
