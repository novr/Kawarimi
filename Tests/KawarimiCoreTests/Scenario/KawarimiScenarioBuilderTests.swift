import Foundation
import HTTPTypes
import Testing

@testable import KawarimiCore

@Suite("KawarimiScenarioBuilder")
struct KawarimiScenarioBuilderTests {
    @Test func sequenceWiresInitialAndNext() throws {
        let bundle = try KawarimiScenarioBundle.sequence(
            scenarioId: "greet",
            steps: [
                .init(kawarimiId: "success", override: override(path: "/greet", body: "casual"), next: "ignored"),
                .init(kawarimiId: "formal", override: override(path: "/greet", body: "formal")),
                .init(kawarimiId: "done", override: override(path: "/greet", body: "done")),
            ]
        )

        let scenario = try #require(bundle.scenarios.first)
        #expect(scenario.initial == "success")
        #expect(scenario.cases.map(\.kawarimiId) == ["success", "formal", "done"])
        #expect(scenario.cases.map(\.next) == ["formal", "done", nil])
        #expect(bundle.overrides.map(\.body) == ["casual", "formal", "done"])
        #expect(
            KawarimiScenarioValidation.warnings(scenarios: bundle.scenarios, overrides: bundle.overrides).isEmpty
        )
    }

    @Test func rowIdIsDeterministicUnlessExplicit() throws {
        let first = try KawarimiScenarioBundle.sequence(
            scenarioId: "greet",
            steps: [.init(kawarimiId: "success", override: override(path: "/greet?x=1"))],
            pathPrefix: "/api"
        )
        let second = try KawarimiScenarioBundle.sequence(
            scenarioId: "greet",
            steps: [.init(kawarimiId: "success", override: override(path: "greet"))],
            pathPrefix: "api"
        )
        let explicit = MockOverrideRowID(rawValue: "11111111-1111-1111-1111-111111111111")!
        let pinned = try KawarimiScenarioBundle.sequence(
            scenarioId: "greet",
            steps: [.init(kawarimiId: "success", override: override(path: "/greet", rowId: explicit))],
            pathPrefix: "/api"
        )

        #expect(first.overrides[0].rowId?.rawValue == "85377d71-041b-576e-b72d-c051a006a6a5")
        #expect(first == second)
        #expect(first.overrides[0].path == "/api/greet")
        #expect(first.scenarios[0].cases[0].endpoint.path == "/api/greet")
        #expect(first.scenarios[0].cases[0].endpoint.method == "GET")
        #expect(pinned.overrides[0].rowId == explicit)
        #expect(pinned.scenarios[0].cases[0].rowId == explicit)
    }

    @Test func buildAllowsSameKawarimiIdOnDifferentEndpoints() throws {
        let bundle = try KawarimiScenarioBundle.build(
            scenarioId: "auth",
            initial: "start",
            steps: [
                .init(kawarimiId: "start", override: override(path: "/login", method: .post), next: "done"),
                .init(kawarimiId: "start", override: override(path: "/me", method: .get), next: "done"),
                .init(kawarimiId: "done", override: override(path: "/done", method: .get, statusCode: 204)),
            ]
        )

        #expect(bundle.scenarios[0].cases.count == 3)
        #expect(bundle.overrides.count == 3)
        #expect(bundle.scenarios[0].cases[0].next == "done")
        #expect(bundle.scenarios[0].cases[2].next == nil)
        #expect(
            KawarimiScenarioValidation.warnings(scenarios: bundle.scenarios, overrides: bundle.overrides).isEmpty
        )
    }

    @Test func combineMergesAndDetectsConflicts() throws {
        let shared = MockOverrideRowID(rawValue: "00000000-0000-0000-0000-00000000000a")!
        let step = KawarimiScenarioStep(kawarimiId: "a", override: override(path: "/a", rowId: shared, body: "x"))
        let first = try KawarimiScenarioBundle.sequence(scenarioId: "one", steps: [step])
        let second = try KawarimiScenarioBundle.sequence(scenarioId: "two", steps: [step])
        let extra = override(path: "/extra", body: "extra")
        let combined = try KawarimiScenarioBundle.combine([first, second], additionalOverrides: [extra])

        #expect(combined.scenarios.map(\.scenarioId) == ["one", "two"])
        #expect(combined.overrides.count == 2)
        #expect(combined.overrides.contains(where: { $0.rowId == nil && $0.path == "/extra" }))

        let conflict = try KawarimiScenarioBundle.sequence(
            scenarioId: "three",
            steps: [.init(kawarimiId: "a", override: override(path: "/a", rowId: shared, body: "y"))]
        )
        #expect(throws: KawarimiScenarioBuilderError.conflictingRowId(shared)) {
            try KawarimiScenarioBundle.combine([first, conflict])
        }
        #expect(throws: KawarimiScenarioBuilderError.duplicateScenarioId("one")) {
            try KawarimiScenarioBundle.combine([first, first])
        }
    }

    @Test func rejectsInvalidSequencesAndBranches() {
        #expect(throws: KawarimiScenarioBuilderError.emptySteps(scenarioId: "greet")) {
            try KawarimiScenarioBundle.sequence(scenarioId: "greet", steps: [])
        }
        #expect(throws: KawarimiScenarioBuilderError.invalidScenarioId("bad id")) {
            try KawarimiScenarioBundle.sequence(
                scenarioId: "bad id",
                steps: [.init(kawarimiId: "a", override: override(path: "/a"))]
            )
        }
        #expect(throws: KawarimiScenarioBuilderError.invalidKawarimiId(scenarioId: "greet", kawarimiId: "bad id")) {
            try KawarimiScenarioBundle.sequence(
                scenarioId: "greet",
                steps: [.init(kawarimiId: "bad id", override: override(path: "/a"))]
            )
        }
        #expect(throws: KawarimiScenarioBuilderError.duplicateKawarimiId(scenarioId: "greet", kawarimiId: "a")) {
            try KawarimiScenarioBundle.sequence(
                scenarioId: "greet",
                steps: [
                    .init(kawarimiId: "a", override: override(path: "/a")),
                    .init(kawarimiId: "a", override: override(path: "/b")),
                ]
            )
        }
        #expect(throws: KawarimiScenarioBuilderError.invalidInitial(scenarioId: "auth", initial: "bad id")) {
            try KawarimiScenarioBundle.build(
                scenarioId: "auth",
                initial: "bad id",
                steps: [.init(kawarimiId: "a", override: override(path: "/a"))]
            )
        }
        #expect(throws: KawarimiScenarioBuilderError.missingInitial(scenarioId: "auth", initial: "missing")) {
            try KawarimiScenarioBundle.build(
                scenarioId: "auth",
                initial: "missing",
                steps: [.init(kawarimiId: "a", override: override(path: "/a"))]
            )
        }
        #expect(throws: KawarimiScenarioBuilderError.invalidNext(scenarioId: "auth", kawarimiId: "a", next: "bad next")) {
            try KawarimiScenarioBundle.build(
                scenarioId: "auth",
                initial: "a",
                steps: [.init(kawarimiId: "a", override: override(path: "/a"), next: "bad next")]
            )
        }
        #expect(throws: KawarimiScenarioBuilderError.missingNext(scenarioId: "auth", kawarimiId: "a", next: "gone")) {
            try KawarimiScenarioBundle.build(
                scenarioId: "auth",
                initial: "a",
                steps: [.init(kawarimiId: "a", override: override(path: "/a"), next: "gone")]
            )
        }
        #expect(
            throws: KawarimiScenarioBuilderError.duplicateCase(
                scenarioId: "auth",
                kawarimiId: "a",
                method: "GET",
                path: "/a"
            )
        ) {
            try KawarimiScenarioBundle.build(
                scenarioId: "auth",
                initial: "a",
                steps: [
                    .init(kawarimiId: "a", override: override(path: "/a?x=1")),
                    .init(kawarimiId: "a", override: override(path: "/a")),
                ]
            )
        }
    }

    @Test func sameExplicitRowIdWithDifferentBodiesFailsInsideOneScenario() {
        let shared = MockOverrideRowID(rawValue: "00000000-0000-0000-0000-00000000000b")!
        #expect(throws: KawarimiScenarioBuilderError.conflictingRowId(shared)) {
            try KawarimiScenarioBundle.build(
                scenarioId: "auth",
                initial: "a",
                steps: [
                    .init(kawarimiId: "a", override: override(path: "/a", rowId: shared, body: "x")),
                    .init(kawarimiId: "b", override: override(path: "/b", rowId: shared, body: "y")),
                ]
            )
        }
    }

    @Test func writeIsIdempotent() throws {
        let bundle = try KawarimiScenarioBundle.sequence(
            scenarioId: "greet",
            steps: [
                .init(kawarimiId: "success", override: override(path: "/greet", body: "casual")),
                .init(kawarimiId: "formal", override: override(path: "/greet", body: "formal")),
            ],
            pathPrefix: "/api"
        )
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kawarimi-scenario-builder-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let configURL = dir.appendingPathComponent("kawarimi.json")
        let scenariosURL = dir.appendingPathComponent("kawarimi-scenarios.json")

        let first = try bundle.write(configURL: configURL, scenariosURL: scenariosURL)
        let second = try bundle.write(configURL: configURL, scenariosURL: scenariosURL)
        #expect(first.configWritten)
        #expect(first.scenariosWritten)
        #expect(!second.configWritten)
        #expect(!second.scenariosWritten)

        let scenarios = try JSONDecoder().decode(KawarimiScenariosFile.self, from: Data(contentsOf: scenariosURL))
        #expect(scenarios.scenarios[0].initial == "success")
        #expect(scenarios.scenarios[0].cases[0].endpoint.path == "/api/greet")
        #expect(
            KawarimiScenarioFileValidation.validate(
                configPath: configURL.path,
                scenariosPath: scenariosURL.path,
                requireScenariosFile: true
            ) == .success
        )

        let updatedScenarios = KawarimiScenariosFile(scenarios: [])
        #expect(try updatedScenarios.write(to: scenariosURL) == true)
        #expect(try updatedScenarios.write(to: scenariosURL) == false)
    }

    @Test func trimsWhitespaceAndMatchesMultiBlockSHA256Vector() throws {
        let trimmed = try KawarimiScenarioBundle.build(
            scenarioId: " greet ",
            initial: " success ",
            steps: [
                .init(kawarimiId: " success ", override: override(path: " /greet?x=1 "), next: " formal "),
                .init(kawarimiId: " formal ", override: override(path: "/api/greet")),
            ],
            pathPrefix: " /api "
        )
        #expect(trimmed.scenarios[0].scenarioId == "greet")
        #expect(trimmed.scenarios[0].initial == "success")
        #expect(trimmed.scenarios[0].cases[0].next == "formal")
        #expect(trimmed.overrides[0].path == "/api/greet")
        #expect(trimmed.scenarios[0].cases[0].endpoint == KawarimiScenarioEndpoint(method: .get, path: "/api/greet"))

        let multiBlock = try KawarimiScenarioBundle.sequence(
            scenarioId: "very_long_scenario_identifier_for_multiblock_sha256_check",
            steps: [
                .init(
                    kawarimiId: "step_one_with_long_name",
                    override: override(path: "/v1/organizations/acme/projects/kawarimi/items", method: .post)
                ),
            ],
            pathPrefix: "/api"
        )
        #expect(multiBlock.overrides[0].rowId?.rawValue == "7998804c-1747-5fe3-81e2-3df0bf110db7")
    }

    @Test func carriesOptionalDescriptionAndDecodesLegacyJSONWithoutIt() throws {
        let step = KawarimiScenarioStep(kawarimiId: "success", override: override(path: "/greet"))
        let sequenced = try KawarimiScenarioBundle.sequence(
            scenarioId: "greet",
            steps: [step],
            description: "  Greeting flow \n"
        )
        #expect(sequenced.scenarios[0].description == "Greeting flow")

        let built = try KawarimiScenarioBundle.build(
            scenarioId: "greet",
            initial: "success",
            steps: [step],
            description: "Custom graph"
        )
        #expect(built.scenarios[0].description == "Custom graph")

        let blankDescription = try KawarimiScenarioBundle.sequence(
            scenarioId: "greet",
            steps: [step],
            description: "   \n\t "
        )
        #expect(blankDescription.scenarios[0].description == nil)

        let encodedWithoutDescription = try KawarimiScenariosFile(scenarios: blankDescription.scenarios).encodedJSONData()
        let encodedObject = try #require(
            JSONSerialization.jsonObject(with: encodedWithoutDescription) as? [String: Any]
        )
        let encodedScenarios = try #require(encodedObject["scenarios"] as? [[String: Any]])
        #expect(encodedScenarios[0]["description"] == nil)

        let encoded = try KawarimiScenariosFile(scenarios: sequenced.scenarios).encodedJSONData()
        let decoded = try JSONDecoder().decode(KawarimiScenariosFile.self, from: encoded)
        #expect(decoded.scenarios[0].description == "Greeting flow")

        let legacyJSON = """
        {
          "scenarios": [
            {
              "scenarioId": "legacy",
              "initial": "s1",
              "cases": []
            }
          ]
        }
        """
        let legacy = try JSONDecoder().decode(KawarimiScenariosFile.self, from: Data(legacyJSON.utf8))
        #expect(legacy.scenarios[0].description == nil)
    }

    private func override(
        path: String,
        method: HTTPRequest.Method = .get,
        statusCode: Int = 200,
        rowId: MockOverrideRowID? = nil,
        body: String = "{}"
    ) -> MockOverride {
        MockOverride(rowId: rowId, path: path, method: method, statusCode: statusCode, body: body)
    }
}
