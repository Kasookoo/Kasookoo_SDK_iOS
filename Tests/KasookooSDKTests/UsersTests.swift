//
//  UsersTests.swift
//  KasookooSDKTests
//
//  `sdk.users.list`: the request it builds and how it reads the response.
//

import Foundation
import Testing
@testable import KasookooSDK

@Suite struct UsersTests {

    private func decode(_ json: String) throws -> UsersFilterResponse {
        let response = HTTPURLResponse(
            url: URL(string: "https://stub.test")!, statusCode: 200, httpVersion: nil, headerFields: nil
        )!
        return try ResponseDecoder().decode(
            UsersFilterResponse.self, from: Data(json.utf8), response: response, requestId: nil
        )
    }

    // MARK: - Request

    @Test("Request carries role, skip and limit")
    func requestQuery() {
        let request = UsersRequests.filter(UserListQuery(role: "customer", skip: 20, limit: 20))
        #expect(request.method == .get)
        #expect(request.requiresAuth)
        #expect(request.resolvedPath == "/api/v1/users/filter?role=customer&skip=20&limit=20")
    }

    @Test("Search is sent only when it has text")
    func searchParam() {
        let empty = UsersRequests.filter(UserListQuery(role: "agent", search: "  "))
        #expect(!empty.resolvedPath.contains("search="))

        let withText = UsersRequests.filter(UserListQuery(role: "agent", search: "Bilal"))
        #expect(withText.resolvedPath == "/api/v1/users/filter?role=agent&search=Bilal&skip=0&limit=20")
    }

    // MARK: - Response

    @Test("Decodes the backend shape, null fields included")
    func decodesResponse() throws {
        let json = """
        {"items":[{"id":"68d29e30a7ffd8a57faea581","email":"a@b.com","phone_number":null,
        "first_name":"Load","last_name":"Caller","role":"customer","organization_id":"org1",
        "caller_id":null,"customer_id":null,"customer_name":"Load Caller","provisioning_source":null}],
        "pagination":{"total":45,"skip":0,"limit":20}}
        """
        let page = try decode(json).toPage(query: UserListQuery(role: "customer"))
        let user = try #require(page.items.first)
        #expect(user.id == "68d29e30a7ffd8a57faea581")
        #expect(user.phoneNumber == nil)
        #expect(user.firstName == "Load")
        #expect(user.organizationId == "org1")
        #expect(user.customerName == "Load Caller")
        #expect(page.totalCount == 45)
    }

    @Test("hasMore follows pagination.total")
    func hasMoreFromTotal() throws {
        let json = #"{"items":[{"id":"1"},{"id":"2"}],"pagination":{"total":22,"skip":20,"limit":20}}"#
        let last = try decode(json).toPage(query: UserListQuery(role: "agent", skip: 20, limit: 20))
        #expect(!last.hasMore)

        let first = try decode(#"{"items":[{"id":"1"}],"pagination":{"total":22}}"#)
            .toPage(query: UserListQuery(role: "agent", skip: 0, limit: 20))
        #expect(first.hasMore)
    }

    @Test("Without pagination, a full page means there may be more")
    func hasMoreWithoutTotal() throws {
        let full = try decode(#"{"items":[{"id":"1"},{"id":"2"}]}"#)
            .toPage(query: UserListQuery(role: "agent", limit: 2))
        #expect(full.hasMore)

        let short = try decode(#"{"items":[{"id":"1"}]}"#)
            .toPage(query: UserListQuery(role: "agent", limit: 2))
        #expect(!short.hasMore)
    }

    @Test("Display name falls back to customer name, then email")
    func displayName() {
        #expect(DirectoryUser(id: "1", firstName: "Load", lastName: "Caller").displayName == "Load Caller")
        #expect(DirectoryUser(id: "1", firstName: "", customerName: "Acme").displayName == "Acme")
        #expect(DirectoryUser(id: "1", email: "a@b.com").displayName == "a@b.com")
    }
}
