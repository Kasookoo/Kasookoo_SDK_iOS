//
//  UsersService.swift
//  KasookooSDK
//
//  User directory (`sdk.users`). Registered by `UsersModule`.
//

import Foundation

internal enum UsersRequests {

    /// `GET /api/v1/users/filter?role=&search=&skip=&limit=`
    static func filter(_ query: UserListQuery) -> APIRequest {
        var items: [(name: String, value: String)] = [(name: "role", value: query.role)]
        if let search = query.search?.trimmingCharacters(in: .whitespacesAndNewlines), !search.isEmpty {
            items.append((name: "search", value: search))
        }
        items.append((name: "skip", value: "\(query.skip)"))
        items.append((name: "limit", value: "\(query.limit)"))
        return APIRequest(path: "/api/v1/users/filter", method: .get, queryItems: items)
    }
}

internal final class UsersService: UsersServicing, @unchecked Sendable {

    private let apiClient: ApiClient
    private let logger: Logger

    init(apiClient: ApiClient, logger: Logger) {
        self.apiClient = apiClient
        self.logger = logger
    }

    func list(_ query: UserListQuery) async throws -> PaginatedResult<DirectoryUser> {
        guard !query.role.isEmpty else {
            throw KasookooError.configInvalid("UserListQuery.role must not be empty.")
        }
        guard query.skip >= 0, query.limit > 0 else {
            throw KasookooError.configInvalid("UserListQuery needs skip >= 0 and limit > 0.")
        }

        let response = try await apiClient.send(
            apiRequest: UsersRequests.filter(query),
            responseType: UsersFilterResponse.self
        )
        let page = response.toPage(query: query)
        logger.debug("Users listed: role=\(query.role) skip=\(query.skip) count=\(page.items.count) hasMore=\(page.hasMore)")
        return page
    }
}

/// Registers `UsersService` under `UsersServicing`. Always available.
internal struct UsersModule: SDKModule {

    let id = "users"

    func configure(_ context: ModuleContext) async {
        let service = UsersService(apiClient: context.apiClient, logger: context.logger)
        context.registry.register(UsersServicing.self, service)
        context.logger.debug("UsersModule configured and registered")
    }
}
