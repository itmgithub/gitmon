//
//  SupportTests.swift
//  GitKitTests
//

import Testing
@testable import GitKit

@Suite("RemoteURL")
struct RemoteURLTests {

    @Test func parsesHTTPS() throws {
        let url = try #require(RemoteURL("https://github.com/org/project.git"))
        #expect(url.transport == .https)
        #expect(url.host == "github.com")
        #expect(url.repositoryName == "project")
    }

    @Test func parsesSSHScheme() throws {
        let url = try #require(RemoteURL("ssh://deploy@git.example.com:2222/srv/repo.git"))
        #expect(url.transport == .ssh)
        #expect(url.user == "deploy")
        #expect(url.host == "git.example.com")
        #expect(url.repositoryName == "repo")
    }

    @Test func parsesScpLikeSyntax() throws {
        let url = try #require(RemoteURL("git@github.com:org/project.git"))
        #expect(url.transport == .ssh)
        #expect(url.user == "git")
        #expect(url.host == "github.com")
        #expect(url.path == "org/project.git")
    }

    @Test(arguments: ["", "not a url", "ftp://example.com/repo", "/local/path"])
    func rejectsUnsupported(_ value: String) {
        #expect(RemoteURL(value) == nil)
    }
}

@Suite("SSHKeyInspector")
struct SSHKeyInspectorTests {

    // Throw-away ed25519 keys generated only for these tests.
    static let plainKey = """
    -----BEGIN OPENSSH PRIVATE KEY-----
    b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW
    QyNTUxOQAAACDtStuElJzbaqWhcAde4xXbeAqWj4UAONHeZ1bkGBoLuAAAAIiPadVxj2nV
    cQAAAAtzc2gtZWQyNTUxOQAAACDtStuElJzbaqWhcAde4xXbeAqWj4UAONHeZ1bkGBoLuA
    AAAED4kG1626gcrPbZjzYT5zhVeUib1kMOyfSgDzhrW8nzmu1K24SUnNtqpaFwB17jFdt4
    CpaPhQA40d5nVuQYGgu4AAAABHRlc3QB
    -----END OPENSSH PRIVATE KEY-----
    """

    static let encryptedKey = """
    -----BEGIN OPENSSH PRIVATE KEY-----
    b3BlbnNzaC1rZXktdjEAAAAACmFlczI1Ni1jdHIAAAAGYmNyeXB0AAAAGAAAABBYvM5dQX
    JA1TjOonb26gddAAAAGAAAAAEAAAAzAAAAC3NzaC1lZDI1NTE5AAAAID4hep2P2oL4E3l3
    IRt6rcHExlu8KKOBD0UjM1BsAvQwAAAAkBKi45NbY1sKWIE8RLJGhJmYR1VXr5iRepFwIX
    JGBVoNAh/OZlknFUe87P6ei1tEke2akdVVxY/EtiGEsD9EQX6tNmb7ipiMCVNCmcwoqhI1
    +sEnxRlWmNQIsTzBpzC401aZYgee+UlEXbIHaUyQUGSu97fXMl/YyfLJ3WFj43Fwh8Zrk0
    ERl5UrsQdu3aAKIw==
    -----END OPENSSH PRIVATE KEY-----
    """

    /// Throw-away RSA key in legacy PEM format, passphrase "secret"
    /// (`ssh-keygen -m PEM`, encrypted with DEK-Info AES-128-CBC).
    static let encryptedPEMKey = """
    -----BEGIN RSA PRIVATE KEY-----
    Proc-Type: 4,ENCRYPTED
    DEK-Info: AES-128-CBC,A09879C3464DAA26CA0C077D2392C8F5
    
    AdSvirvHNSZMinbb9QzDDevHaI0GGLCFbQeI1Htd0zGgNH+3Ew1L4Gh6q7YqyDgR
    QFKxXKxxXuYIO61Sim6NYOkeALzAquiqsUzbbJoETdmYR5Hr5F/pHZjI+n191LuT
    uzC1JlO/4Uu0lJZi5dNbjPtPD4ZSUxOlChjGhoVc94v/7tQxBsxgOHlon/FMQDSm
    wOQECoglP5qfctn7eb8Y9W0nVhnLYY+BCwBbePkFqlljzpO/XaxPGKMTMxRq+WzE
    I/JoYCSdwAYNDoqU351iutIT947bK6zsotWWfBvHFXzakvpA2ENyb3IDnx7L7CMm
    HHIY5Z75/vA0urLjV1lJzo9Ti4y52R2Uy7PmNSzQ4iAVrKdZKyPVIFImMrpMjPhy
    mq5WtmdlBM8ar9d6MkzGcVTkxq3zO7H2NnA8+lTKeaZdeYD+MXV0S06AJnrHd9dp
    k9KPChayEvO4QeugexNuL09WiqvUHrFd+aJsZ9mYwZnu/3SEuF9KJOQNjr3MByyz
    MOuCPqwRUy1jk+3BvHbi3y7l1cfdOLGLh0uJVh86HI9O4BqiTkwgy5UbwO1Nrn/S
    L/T9YeNyPzcnG4dPTu7nTnpMoFO8gpl74lK2JZ5iE/EZCamulspPsMHa1TRYwk75
    JvxQKBjj8HJYjOSrSBfvATqrvwWsuLjMZOlQ7ho2LveTn2/VlquOODfNfYWros8N
    0HXxbrih7Tjn4XjW0h/k3g9JbV5/4XifG7LSDlkxF8ZRWcTUhWHynzd9XZLZ5L+L
    v2pjW8qE4lfvCD4EmrSpuCbVJvs5dzOmNWEuvFXC08Q4c3uFUy21P26Jn4augrdz
    NU9mSIImToIkisz/4Us3g3fiAMY1N6hIzMUEYepIGpaCPYOvIi8yUmURDySZizig
    /Yk1xYXmRvwvh4fiXFbgG1yS6NkfuFyfMe0Upd4G+XToz0kRflfFmpkhC3j0DGWS
    8heGzDlB+BDvcvv6dgKSTuiZ79jnFdv1nrnD9y75T/C/bhGjW8BBtw3Mn6SVcYtn
    3VmUpE2DVUevVxuBVMDGEL+LpsqDGZw3MNpK94ud/ueSSN854m/aSH4WsGFNMHIy
    TIpB73VaWwRsJ1gJIZmJEdiju1GiUkFtl313yY9aG8AbLO8voARjNqhVLkMwuRui
    c2wxJRiy7nAFjcUwPQAa1+1FLOGWXc/0t62xrGDkWBppsji2FyNnEIeyFt6Pvw5N
    wu8eVxizaZ+N6DvcA80QpmUF7EqeDLPp+tuNKHujKGu5erYiW2W5BChl/K3OGPnb
    9knPFC0smYbjSWQ2aGBk6MumADt18eOWJgEMZ5ei5Vmu/Ff3x1eKbInXiVXCYO3p
    cRPD+Gu5Xq+NWvx+r33zQs8RyEuaB5b/21yIgDHb5e5QUBG3zObvYrrxNQbEIB3B
    vXqkn7FrNYVLcfLoJ1Yc67/Q2aC2V3NWamd+I48+1EpPYY0eeDky/MhcodX3ukNt
    +3/2seYru1J5js4iwa4fZydruQ8KJdimBNowvH74qIu7BHhYNnNPyVO6LQA2sdj3
    RDdeLAzJjPhoseNlwPa9t0kMAmb8rOVNjQxoLcyl7xfDHkns1a2aLZjbug93sFfN
    -----END RSA PRIVATE KEY-----
    """

    @Test func detectsUnencryptedOpenSSHKey() throws {
        let info = try #require(SSHKeyInspector.inspect(Self.plainKey))
        #expect(info.format == .openSSH)
        #expect(!info.isEncrypted)
    }

    @Test func detectsEncryptedOpenSSHKey() throws {
        let info = try #require(SSHKeyInspector.inspect(Self.encryptedKey))
        #expect(info.isEncrypted)
    }

    @Test func detectsEncryptedPEMKey() throws {
        let pem = """
        -----BEGIN RSA PRIVATE KEY-----
        Proc-Type: 4,ENCRYPTED
        DEK-Info: AES-128-CBC,0000

        AAAA
        -----END RSA PRIVATE KEY-----
        """
        let info = try #require(SSHKeyInspector.inspect(pem))
        #expect(info.format == .pem(type: "RSA"))
        #expect(info.isEncrypted)
    }

    @Test func detectsEncryptedLegacyPEMKey() throws {
        let info = try #require(SSHKeyInspector.inspect(Self.encryptedPEMKey))
        #expect(info == .init(format: .pem(type: "RSA"), isEncrypted: true))
        #expect(SSHKeyInspector.normalize(Self.encryptedPEMKey) == Self.encryptedPEMKey + "\n")
    }

    /// Formatting damage typical for copy & paste from mail, notes or web pages.
    @Test(arguments: [
        "trailing spaces",
        "windows line endings",
        "missing blank line",
        "single line",
        "zero-width spaces",
        "surrounding text",
    ])
    func repairsDamagedPEMKey(_ damage: String) throws {
        let key = Self.encryptedPEMKey
        let damaged: String = switch damage {
        case "trailing spaces": key.split(separator: "\n", omittingEmptySubsequences: false).map { $0 + " \u{00A0} " }.joined(separator: "\n")
        case "windows line endings": key.replacingOccurrences(of: "\n", with: "\r\n")
        case "missing blank line": key.replacingOccurrences(of: "\n\n", with: "\n")
        case "single line": key.replacingOccurrences(of: "\n", with: " ")
        case "zero-width spaces": key.replacingOccurrences(of: "\n", with: "\u{200B}\n")
        default: "Here is my key:\n\n" + key + "\n\nRegards"
        }
        #expect(SSHKeyInspector.inspect(damaged)?.isEncrypted == true)
        #expect(SSHKeyInspector.normalize(damaged) == key + "\n")
    }

    @Test func repairsDamagedOpenSSHKey() throws {
        let damaged = Self.plainKey.replacingOccurrences(of: "\n", with: "  \r\n")
        #expect(SSHKeyInspector.normalize(damaged) == Self.plainKey + "\n")
    }

    @Test func rejectsTruncatedKey() {
        #expect(SSHKeyInspector.inspect(String(Self.encryptedPEMKey.dropLast(40))) == nil)
    }

    @Test func rejectsPublicKey() {
        #expect(SSHKeyInspector.inspect("ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO0 test") == nil)
    }
}

@Suite("NetworkFailure")
struct NetworkFailureTests {

    // Messages as produced by libgit2 1.9 on iOS.
    @Test(arguments: [
        ("failed to resolve address for invalid.example: nodename nor servname provided, or not known", NetworkFailure.hostNotFound),
        ("failed to connect to 127.0.0.1: Connection refused", .connectionRefused),
        ("failed to connect to example.com: Operation timed out", .timedOut),
        ("failed to connect to example.com: Network is unreachable", .offline),
        ("untrusted connection error", .untrustedCertificate),
        ("unexpected http status code: 404", .httpStatus(404)),
        ("unexpected http status code: 500", .httpStatus(500)),
    ])
    func classifiesMessages(_ message: String, _ expected: NetworkFailure) {
        #expect(NetworkFailure.classify(message: message, isTransportError: false) == expected)
    }

    @Test func otherTransportErrors() {
        #expect(NetworkFailure.classify(message: "failed to start SSH session", isTransportError: true) == .other)
        #expect(NetworkFailure.classify(message: "reference not found", isTransportError: false) == nil)
    }
}
