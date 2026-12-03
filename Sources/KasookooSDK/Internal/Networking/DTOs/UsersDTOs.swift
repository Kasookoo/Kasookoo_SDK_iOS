//
//  UsersDTOs.swift
//  KasookooSDK
//
//  Response of `GET /api/v1/users/filter`. Decoded with the shared decoder's
//  `.convertFromSnakeCase` strategy, so no CodingKeys are needed.
//

import Foundation

internal struct UsersFilterResponse: Decodable, Sendable {
    let items: [UserDTO]
    let pagination: Pagination?

    struct Pagination: Decodable, Sendable {
        let total: Int?
        let skip: Int?
        let limit: Int?
    }
}

internal struct UserDTO: Decodable, Sendable {
    let id: String
    let email: String?
    let phoneNumber: String?
    let firstName: String?
    let lastName: String?
    let role: String?
    let organizationId: String?
    let callerId: String?
    let customerName: String?

    func toModel() -> DirectoryUser {
        DirectoryUser(
            id: id,
            email: email,
            phoneNumber: phoneNumber,
            firstName: firstName,
            lastName: lastName,
            role: role,
            organizationId: organizationId,
            callerId: callerId,
            customerName: customerName
        )
    }
}

extension UsersFilterResponse {

    /// The page as a `PaginatedResult`. Uses the backend's `total` when present,
    /// otherwise assumes more pages while a full page came back.
    func toPage(query: UserListQuery) -> PaginatedResult<DirectoryUser> {
        let users = items.map { $0.toModel() }
        let hasMore: Bool
        if let total = pagination?.total {
            hasMore = query.skip + users.count < total
        } else {
            hasMore = users.count >= query.limit && !users.isEmpty
        }
        return PaginatedResult(items: users, totalCount: pagination?.total, hasMore: hasMore)
    }
}
