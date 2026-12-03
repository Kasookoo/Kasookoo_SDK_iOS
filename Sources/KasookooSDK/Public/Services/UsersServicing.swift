//
//  UsersServicing.swift
//  KasookooSDK
//
//  Public protocol for the user directory.
//

import Foundation

/// The organization's user directory. Accessed via `sdk.users`.
///
/// Needs a session (the SDK must be initialized). Listing does not require
/// `identify`, but the backend may scope results to the session's organization.
public protocol UsersServicing: Sendable {

    /// Lists users of one role, a page at a time.
    ///
    /// `GET /api/v1/users/filter?role=&search=&skip=&limit=` (`search` only when set)
    func list(_ query: UserListQuery) async throws -> PaginatedResult<DirectoryUser>
}
