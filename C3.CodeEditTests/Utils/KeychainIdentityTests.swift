//
//  KeychainIdentityTests.swift
//  C3.CodeEditTests
//
//  Copyright (c) 2026 C0D3D.
//

import Security
import XCTest
@testable import C3CodeEdit

final class KeychainIdentityTests: XCTestCase {
    func testQueriesUseForkServiceWithoutAccessGroup() {
        let keychain = C3CodeEditKeychain()
        let query = keychain.addAccessGroupWhenPresent([:])

        XCTAssertEqual(query[kSecAttrService as String] as? String, "net.c0d3d.C3CodeEdit")
        XCTAssertNil(query[kSecAttrAccessGroup as String])
    }

    func testAccessGroupDoesNotRemoveForkService() {
        let keychain = C3CodeEditKeychain()
        keychain.accessGroup = "test.C3CodeEdit"
        let query = keychain.addAccessGroupWhenPresent([kSecClass as String: kSecClassGenericPassword])

        XCTAssertEqual(query[kSecAttrService as String] as? String, "net.c0d3d.C3CodeEdit")
        XCTAssertEqual(query[kSecAttrAccessGroup as String] as? String, "test.C3CodeEdit")
        XCTAssertNotNil(query[kSecClass as String])
    }
}
