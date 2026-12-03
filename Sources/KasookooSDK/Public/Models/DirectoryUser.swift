//
//  DirectoryUser.swift
//  KasookooSDK
//
//  A user from the organization's directory (`GET /api/v1/users/filter`).
//

import Foundation

/// A user in the organization, as listed by `sdk.users.list(_:)`.
public struct DirectoryUser: Sendable, Hashable, Identifiable {

    /// Backend user id. The same id messaging and calling use.
    public let id: String
    public let email: String?
    public let phoneNumber: String?
    public let firstName: String?
    public let lastName: String?
    /// e.g. "agent", "customer".
    public let role: String?
    public let organizationId: String?
    public let callerId: String?
    public let customerName: String?

    public init(
        id: String,
        email: String? = nil,
        phoneNumber: String? = nil,
        firstName: String? = nil,
        lastName: String? = nil,
        role: String? = nil,
        organizationId: String? = nil,
        callerId: String? = nil,
        customerName: String? = nil
    ) {
        self.id = id
        self.email = email
        self.phoneNumber = phoneNumber
        self.firstName = firstName
        self.lastName = lastName
        self.role = role
        self.organizationId = organizationId
        self.callerId = callerId
        self.customerName = customerName
    }

    /// First + last name, falling back to `customerName`, then the email.
    public var displayName: String {
        let name = [firstName, lastName]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !name.isEmpty { return name }
        if let customerName, !customerName.isEmpty { return customerName }
        return email ?? id
    }
}

/// Which users to list.
public struct UserListQuery: Sendable, Hashable {

    /// Role to list, e.g. "agent" or "customer".
    public let role: String
    /// Optional search text, sent as `search` (name/email). Empty means no filter.
    public let search: String?
    public let skip: Int
    public let limit: Int

    public init(role: String, search: String? = nil, skip: Int = 0, limit: Int = 20) {
        self.role = role
        self.search = search
        self.skip = skip
        self.limit = limit
    }
}
