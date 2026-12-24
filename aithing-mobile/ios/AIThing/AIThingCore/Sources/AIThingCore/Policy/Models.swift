public enum ExecutionEnvironment: String, CaseIterable, Codable, Sendable {
    case onDevice
    /// The user's own server. Data still leaves the iPhone (PS-03).
    case selfHosted
    case cloud
}

public enum ModelRole: String, CaseIterable, Codable, Sendable {
    case embedding, chat, reasoning, workflow, vision
}

public enum ModelCapability: String, CaseIterable, Codable, Sendable {
    case textGeneration, embeddings, multimodalRetrieval, vision, ocr
    case structuredOutput, toolCalling, reasoning, classification, ranking, webSearch
}

public struct ModelID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct ModelDescriptor: Identifiable, Equatable, Sendable {
    public let id: ModelID
    public let name: String
    public let environment: ExecutionEnvironment
    /// Declared per model. A compatible endpoint is not assumed to support
    /// tools, JSON, vision, embeddings or search (MP-06).
    public let capabilities: Set<ModelCapability>
    /// Downloaded and loadable, or reachable for a remote model.
    public let isAvailable: Bool

    public init(
        id: ModelID, name: String, environment: ExecutionEnvironment,
        capabilities: Set<ModelCapability>, isAvailable: Bool
    ) {
        self.id = id
        self.name = name
        self.environment = environment
        self.capabilities = capabilities
        self.isAvailable = isAvailable
    }
}

public struct ModelRequest: Sendable {
    public let role: ModelRole
    public let capabilities: Set<ModelCapability>
    /// True when the input includes anything from the user's sources or memory.
    public let usesPersonalData: Bool

    public init(role: ModelRole, capabilities: Set<ModelCapability>, usesPersonalData: Bool) {
        self.role = role
        self.capabilities = capabilities
        self.usesPersonalData = usesPersonalData
    }
}

public struct RoutingPolicy: Sendable {
    /// Models the user picked for a role. The only way an off-device model is used.
    public var assignments: [ModelRole: ModelID]
    public var allowedEnvironments: Set<ExecutionEnvironment>
    /// Whether another on-device model may stand in for an assigned one.
    public var allowsOnDeviceFallback: Bool

    public init(
        assignments: [ModelRole: ModelID] = [:],
        allowedEnvironments: Set<ExecutionEnvironment> = [.onDevice],
        allowsOnDeviceFallback: Bool = true
    ) {
        self.assignments = assignments
        self.allowedEnvironments = allowedEnvironments
        self.allowsOnDeviceFallback = allowsOnDeviceFallback
    }
}

public struct ModelRoute: Equatable, Sendable {
    public let model: ModelDescriptor
    /// Set when this is not the model the user assigned, so the UI can say so.
    public let replaced: ModelID?
}

public enum RoutingFailure: Error, Equatable {
    case noCompatibleModel(ModelRole)
    case environmentNotAllowed(ExecutionEnvironment)
    /// Personal-data embeddings stay on the device (MP-08).
    case embeddingsMustStayOnDevice
}

public struct ModelRouter: Sendable {
    private let models: [ModelDescriptor]

    public init(models: [ModelDescriptor]) {
        self.models = models
    }

    /// Picks a model, or fails. It never moves a request off the device to make it
    /// succeed: an off-device model is used only when the user assigned it and
    /// allowed its environment (MP-07). Whether personal content may be sent there
    /// is a separate decision, made by DisclosurePolicy.
    public func route(
        _ request: ModelRequest, policy: RoutingPolicy
    ) throws(RoutingFailure) -> ModelRoute {
        let assignedID = policy.assignments[request.role]
        if let assigned = models.first(where: { $0.id == assignedID }) {
            // A disallowed assignment is an error to show, not to work around.
            guard policy.allowedEnvironments.contains(assigned.environment) else {
                throw .environmentNotAllowed(assigned.environment)
            }
            if request.role == .embedding, request.usesPersonalData,
               assigned.environment != .onDevice {
                throw .embeddingsMustStayOnDevice
            }
            if canServe(assigned, request) {
                return ModelRoute(model: assigned, replaced: nil)
            }
        }
        guard assignedID == nil || policy.allowsOnDeviceFallback,
              policy.allowedEnvironments.contains(.onDevice),
              let local = models.first(where: {
                  $0.environment == .onDevice && canServe($0, request)
              })
        else { throw .noCompatibleModel(request.role) }
        return ModelRoute(model: local, replaced: assignedID)
    }

    private func canServe(_ model: ModelDescriptor, _ request: ModelRequest) -> Bool {
        model.isAvailable && model.capabilities.isSuperset(of: request.capabilities)
    }
}
