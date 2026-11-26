import XCTest
@testable import CallerAPILiveCallerID

/// The SDK's HTTPS requests must refuse a root that the device owner installed,
/// which is how an interception proxy such as Burp reads app traffic.
final class PublicRootsTests: XCTestCase {
    private func certificate(_ base64: String) throws -> SecCertificate {
        let der = try XCTUnwrap(Data(base64Encoded: base64))
        return try XCTUnwrap(SecCertificateCreateWithData(nil, der as CFData))
    }

    func testAChainFromAnInstalledRootIsRefused() throws {
        guard #available(macOS 10.15, iOS 13.0, *) else { throw XCTSkip("needs macOS 10.15") }
        let root = try certificate(Fixture.proxyRoot)
        let leaf = try certificate(Fixture.proxyLeaf)
        var made: SecTrust?
        XCTAssertEqual(SecTrustCreateWithCertificates([leaf, root] as CFArray,
                                                      SecPolicyCreateSSL(true, "api.callerapi.com" as CFString),
                                                      &made), errSecSuccess)
        let trust = try XCTUnwrap(made)
        // The device owner installed and trusted this root.
        SecTrustSetAnchorCertificates(trust, [root] as CFArray)
        // 1 June 2027 is inside the leaf's validity, so the test does not expire.
        SecTrustSetVerifyDate(trust, Date(timeIntervalSince1970: 1_811_808_000) as CFDate)
        XCTAssertTrue(SecTrustEvaluateWithError(trust, nil), "the system trusts the installed root")
        XCTAssertFalse(PublicRoots.accepts(trust), "the SDK must refuse a chain that reaches no public root")
    }

    func testAPublicRootMatchesByKey() throws {
        guard #available(macOS 10.15, iOS 13.0, *) else { throw XCTSkip("needs macOS 10.15") }
        // GTS Root R4 from the bundle, and the copy cross-signed by GlobalSign
        // that Cloudflare sends for api.callerapi.com. GlobalSign Root CA is no
        // longer in the bundle, so only the key match accepts the cross-signed copy.
        XCTAssertTrue(PublicRoots.isPinned(try XCTUnwrap(Data(base64Encoded: Fixture.gtsRootR4))))
        XCTAssertTrue(PublicRoots.isPinned(try XCTUnwrap(Data(base64Encoded: Fixture.gtsRootR4CrossSigned))))
        XCTAssertFalse(PublicRoots.isPinned(try XCTUnwrap(Data(base64Encoded: Fixture.proxyRoot))))
        XCTAssertFalse(PublicRoots.isPinned(Data([0x30, 0x82, 0xFF])))
        XCTAssertNil(PublicRoots.subjectPublicKeyInfo(Data()))
    }
}

private enum Fixture {
    static let proxyRoot =
        "MIIBrzCCAVWgAwIBAgIUMKQNnIP7d4HxS92Hh8Bg3mCYR38wCgYIKoZIzj0EAwIwJTEjMCEGA1UE" +
        "AwwaSW50ZXJjZXB0aW9uIFByb3h5IFRlc3QgQ0EwHhcNMjYxMTI2MDQ1NTIyWhcNMzYxMTIzMDQ1" +
        "NTIyWjAlMSMwIQYDVQQDDBpJbnRlcmNlcHRpb24gUHJveHkgVGVzdCBDQTBZMBMGByqGSM49AgEG" +
        "CCqGSM49AwEHA0IABAuRNDwKU5LMw1zM5UljxYH38pzWTwg+rjGcA0H4PJ1/O7vihf4a7l0sIfTk" +
        "4Amx7gdpYUCPKmKWW980V/puf0WjYzBhMB0GA1UdDgQWBBQP5mkzEEeD56O6nN6rfny8uYT01DAf" +
        "BgNVHSMEGDAWgBQP5mkzEEeD56O6nN6rfny8uYT01DAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB" +
        "/wQEAwIBBjAKBggqhkjOPQQDAgNIADBFAiEA0Ti7GKjBbUFny1BPtj48V0pvwZMxZHDLQ/k330Jh" +
        "XIYCIHLwHYK3+DhjXNPyDr8ces5943mpHcrhdNL5aEKRMkDP"
    static let proxyLeaf =
        "MIIB2TCCAX6gAwIBAgIUGUWT4gmPJdywM6wJBuK4EnKb198wCgYIKoZIzj0EAwIwJTEjMCEGA1UE" +
        "AwwaSW50ZXJjZXB0aW9uIFByb3h5IFRlc3QgQ0EwHhcNMjYxMTI2MDQ1NTIyWhcNMjkwMjAzMDQ1" +
        "NTIyWjAcMRowGAYDVQQDDBFhcGkuY2FsbGVyYXBpLmNvbTBZMBMGByqGSM49AgEGCCqGSM49AwEH" +
        "A0IABMuO+JyaMG0TbYD0XK18eglhUnbjKs1bhDufeaD5R1EnGkshJ+nm2z13RHtGfrcjMOTp8lnG" +
        "2afr2cXP97qeZ2mjgZQwgZEwHAYDVR0RBBUwE4IRYXBpLmNhbGxlcmFwaS5jb20wEwYDVR0lBAww" +
        "CgYIKwYBBQUHAwEwDAYDVR0TAQH/BAIwADAOBgNVHQ8BAf8EBAMCB4AwHQYDVR0OBBYEFGx3Es4S" +
        "2RKeiOJ1YdMbKmsl2Nh1MB8GA1UdIwQYMBaAFA/maTMQR4Pno7qc3qt+fLy5hPTUMAoGCCqGSM49" +
        "BAMCA0kAMEYCIQC60qa5VU/iutgh5vjG0n8q5RSIDVKan3c3nZcVFxvjKwIhANOGHvYyx1wVZkiP" +
        "zz+C3Ku/sT5aI6x2Mp0fmLMH0Deq"
    static let gtsRootR4 =
        "MIICCTCCAY6gAwIBAgINAgPlwGjvYxqccpBQUjAKBggqhkjOPQQDAzBHMQswCQYDVQQGEwJVUzEi" +
        "MCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEUMBIGA1UEAxMLR1RTIFJvb3QgUjQw" +
        "HhcNMTYwNjIyMDAwMDAwWhcNMzYwNjIyMDAwMDAwWjBHMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZ" +
        "R29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEUMBIGA1UEAxMLR1RTIFJvb3QgUjQwdjAQBgcqhkjO" +
        "PQIBBgUrgQQAIgNiAATzdHOnaItgrkO4NcWBMHtLSZ37wWHO5t5GvWvVYRg1rkDdc/eJkTBa6zzu" +
        "hXyiQHY7qca4R9gq55KRanPpsXI5nymfopjTX15YhmUPoYRlBtHci8nHc8iMai/lxKvRHYqjQjBA" +
        "MA4GA1UdDwEB/wQEAwIBhjAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQWBBSATNbrdP9JNqPV2Py1" +
        "PsVq8JQdjDAKBggqhkjOPQQDAwNpADBmAjEA6ED/g94D9J+uHXqnLrmvT/aDHQ4thQEd0dlq7A/C" +
        "r8deVl5c1RxYIigL9zC2L7F8AjEA8GE8p/SgguMh1YQdc4acLa/KNJvxn7kjNuK8YAOdgLOaVsjh" +
        "4rsUecrNIdSUtUlD"
    static let gtsRootR4CrossSigned =
        "MIIDejCCAmKgAwIBAgIQf+UwvzMTQ77dghYQST2KGzANBgkqhkiG9w0BAQsFADBXMQswCQYDVQQG" +
        "EwJCRTEZMBcGA1UEChMQR2xvYmFsU2lnbiBudi1zYTEQMA4GA1UECxMHUm9vdCBDQTEbMBkGA1UE" +
        "AxMSR2xvYmFsU2lnbiBSb290IENBMB4XDTIzMTExNTAzNDMyMVoXDTI4MDEyODAwMDA0MlowRzEL" +
        "MAkGA1UEBhMCVVMxIjAgBgNVBAoTGUdvb2dsZSBUcnVzdCBTZXJ2aWNlcyBMTEMxFDASBgNVBAMT" +
        "C0dUUyBSb290IFI0MHYwEAYHKoZIzj0CAQYFK4EEACIDYgAE83Rzp2iLYK5DuDXFgTB7S0md+8Fh" +
        "zubeRr1r1WEYNa5A3XP3iZEwWus87oV8okB2O6nGuEfYKueSkWpz6bFyOZ8pn6KY019eWIZlD6GE" +
        "ZQbR3IvJx3PIjGov5cSr0R2Ko4H/MIH8MA4GA1UdDwEB/wQEAwIBhjAdBgNVHSUEFjAUBggrBgEF" +
        "BQcDAQYIKwYBBQUHAwIwDwYDVR0TAQH/BAUwAwEB/zAdBgNVHQ4EFgQUgEzW63T/STaj1dj8tT7F" +
        "avCUHYwwHwYDVR0jBBgwFoAUYHtmGkUNl8qJUC99BM00qP/8/UswNgYIKwYBBQUHAQEEKjAoMCYG" +
        "CCsGAQUFBzAChhpodHRwOi8vaS5wa2kuZ29vZy9nc3IxLmNydDAtBgNVHR8EJjAkMCKgIKAehhxo" +
        "dHRwOi8vYy5wa2kuZ29vZy9yL2dzcjEuY3JsMBMGA1UdIAQMMAowCAYGZ4EMAQIBMA0GCSqGSIb3" +
        "DQEBCwUAA4IBAQAYQrsPBtYDh5bjP2OBDwmkoWhIDDkic574y04tfzHpn+cJodI2D4SseesQ6bDr" +
        "arZ7C30ddLibZatoKiws3UL9xnELz4ct92vID24FfVbiI1hY+SW6FoVHkNeWIP0GCbaM4C6uVdF5" +
        "dTUsMVs/ZbzNnIdCp5Gxmx5ejvEau8otR/CskGN+hr/W5GvT1tMBjgWKZ1i4//emhA1JG1BbPzoL" +
        "JQvyEotc03lXjTaCzv8mEbep8RqZ7a2CPsgRbuvTPBwcOMBBmuFeU88+FSBX6+7iP0il8b4Z0QFq" +
        "IwwMHfs/L6K1vepuoxtGzi4CZ68zJpiq1UvSqTbFJjtbD4seiMHl"
}
