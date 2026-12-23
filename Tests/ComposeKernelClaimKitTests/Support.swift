import Testing
import Foundation
@testable import ComposeKernelClaimKit

let checker = KernelClaimChecker()

/// A question that puts a turn on a Compose service's `ulimits`, `sysctls` and `shm_size`.
let kernelQuestion = "How do I set ulimits, sysctls and shm_size for a Docker Compose service?"

func verdict(_ answer: String, context: String = kernelQuestion) -> KernelReport.Verdict {
    checker.check(answer, context: context).verdict
}

func kinds(_ answer: String, context: String = kernelQuestion) -> [KernelClaim.Kind] {
    checker.claims(in: answer, context: context).map(\.kind)
}

func problems(_ yaml: String) -> [KernelProblem] {
    KernelFileReader.problems(AnswerBlock(kind: .code(info: "yaml"), lines: yaml.components(separatedBy: "\n")))
}

/// Answer sets written by an agent that saw only the fact sheet (`Scripts/oracle/FACTS.md`), never the code.
enum Blind {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }

    static func load(_ name: String) throws -> [Item] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Blind") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    static func report(_ item: Item) -> KernelReport {
        checker.check(item.answer, context: item.question)
    }
}

/// The oracle's recorded cases (`Scripts/oracle/kernel.json`, run 3).
enum Oracle {
    struct File: Decodable {
        let compose: String
        let engine: String
        let cases: [String: Case]
    }

    struct Case: Decodable {
        let file: String
        let config: Step?
        let create: Step?
        let inspect: Inspect?
        let probe: [String: String]?
        let steps: [LifecycleStep]?
    }

    struct Step: Decodable {
        let exit: Int
        let error: String
    }

    struct Inspect: Decodable {
        let state: State
    }

    struct State: Decodable {
        // swiftlint:disable identifier_name
        let Status: String
        let ExitCode: Int
        let OOMKilled: Bool
        let Error: String
        // swiftlint:enable identifier_name
    }

    struct LifecycleStep: Decodable {
        let user: String?
        let step: String?
        let exit: Int
        let out: String?
    }

    static func load() throws -> [String: Case] {
        guard let url = Bundle.module.url(forResource: "kernel", withExtension: "json", subdirectory: "Oracle") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        #expect(file.compose == "2.32.4")
        #expect(file.engine == "27.4.0")
        return file.cases
    }
}
