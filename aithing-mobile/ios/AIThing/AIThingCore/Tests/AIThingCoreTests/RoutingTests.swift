import Testing
@testable import AIThingCore

@Suite struct RoutingTests {
    private func model(
        _ id: String, _ environment: ExecutionEnvironment,
        _ capabilities: Set<ModelCapability> = [.textGeneration], available: Bool = true
    ) -> ModelDescriptor {
        ModelDescriptor(
            id: ModelID(rawValue: id), name: id, environment: environment,
            capabilities: capabilities, isAvailable: available)
    }

    private let chat = ModelRequest(
        role: .chat, capabilities: [.textGeneration], usesPersonalData: false)

    @Test func neverRoutesOffDeviceWithoutAssignment() {
        let router = ModelRouter(models: [model("cloud", .cloud), model("home", .selfHosted)])
        let policy = RoutingPolicy(allowedEnvironments: Set(ExecutionEnvironment.allCases))
        #expect(throws: RoutingFailure.noCompatibleModel(.chat)) {
            try router.route(chat, policy: policy)
        }
    }

    @Test func unavailableLocalModelDoesNotFallBackToCloud() {
        let router = ModelRouter(models: [
            model("local", .onDevice, available: false), model("cloud", .cloud),
        ])
        let policy = RoutingPolicy(
            assignments: [.chat: ModelID(rawValue: "local")],
            allowedEnvironments: Set(ExecutionEnvironment.allCases))
        #expect(throws: RoutingFailure.noCompatibleModel(.chat)) {
            try router.route(chat, policy: policy)
        }
    }

    @Test func assignedCloudModelNeedsItsEnvironmentAllowed() throws {
        let router = ModelRouter(models: [model("cloud", .cloud), model("local", .onDevice)])
        var policy = RoutingPolicy(assignments: [.chat: ModelID(rawValue: "cloud")])
        #expect(throws: RoutingFailure.environmentNotAllowed(.cloud)) {
            try router.route(chat, policy: policy)
        }
        policy.allowedEnvironments.insert(.cloud)
        #expect(try router.route(chat, policy: policy).model.environment == .cloud)
    }

    @Test func fallbackToLocalModelIsReported() throws {
        let router = ModelRouter(models: [
            model("home", .selfHosted, available: false), model("local", .onDevice),
        ])
        let home = ModelID(rawValue: "home")
        var policy = RoutingPolicy(
            assignments: [.chat: home], allowedEnvironments: [.onDevice, .selfHosted])
        let route = try router.route(chat, policy: policy)
        #expect(route.model.id.rawValue == "local")
        #expect(route.replaced == home)

        policy.allowsOnDeviceFallback = false
        #expect(throws: RoutingFailure.noCompatibleModel(.chat)) {
            try router.route(chat, policy: policy)
        }
    }

    @Test func requiresDeclaredCapabilities() {
        let router = ModelRouter(models: [model("local", .onDevice)])
        let request = ModelRequest(
            role: .workflow, capabilities: [.textGeneration, .toolCalling],
            usesPersonalData: true)
        #expect(throws: RoutingFailure.noCompatibleModel(.workflow)) {
            try router.route(request, policy: RoutingPolicy())
        }
    }

    @Test func personalEmbeddingsStayOnDevice() {
        let router = ModelRouter(models: [model("home", .selfHosted, [.embeddings])])
        let policy = RoutingPolicy(
            assignments: [.embedding: ModelID(rawValue: "home")],
            allowedEnvironments: [.onDevice, .selfHosted])
        let request = ModelRequest(
            role: .embedding, capabilities: [.embeddings], usesPersonalData: true)
        #expect(throws: RoutingFailure.embeddingsMustStayOnDevice) {
            try router.route(request, policy: policy)
        }
    }
}
