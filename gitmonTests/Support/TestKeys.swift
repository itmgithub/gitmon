//
//  TestKeys.swift
//  gitmonTests
//

/// Throw-away SSH keys, generated only for these tests. They give access to
/// nothing.
enum TestKeys {

    static let plain = """
    -----BEGIN OPENSSH PRIVATE KEY-----
    b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW
    QyNTUxOQAAACCteBSGe27lim9ynmgTuadnAkOiuTIjKOOnV8Y/ybXFSAAAAIg2k0MrNpND
    KwAAAAtzc2gtZWQyNTUxOQAAACCteBSGe27lim9ynmgTuadnAkOiuTIjKOOnV8Y/ybXFSA
    AAAECAepwbp/B67skYOCvL/FdjfGhmXu+uE7y+xGYrQallKa14FIZ7buWKb3KeaBO5p2cC
    Q6K5MiMo46dXxj/JtcVIAAAABHRlc3QB
    -----END OPENSSH PRIVATE KEY-----
    """

    /// Passphrase: "secret".
    static let encrypted = """
    -----BEGIN OPENSSH PRIVATE KEY-----
    b3BlbnNzaC1rZXktdjEAAAAACmFlczI1Ni1jdHIAAAAGYmNyeXB0AAAAGAAAABC94f2im/
    IMV2jgCnI13bdFAAAAIAAAAAEAAAAzAAAAC3NzaC1lZDI1NTE5AAAAIJ57PAPPSVVisILk
    otuL7aEvxYpWDYYRsG+hFON+ghmzAAAAkPYfcouC9IZKb9YMr9+rSs+PKSysOjovHPDzlr
    /IEnuAss4kP96LsnOrDL6L3DKB5Zx2eyu9H+FVcjCs1Mol1jr2qeKWwQ13ytU7Mdmclsqz
    Kj7DRKmm/0FMXEhv0J6I5cpVwoXUs0g/BEuw+Yvb7wvBHtkaxIyWVNOGyEgb3DWI8ImRis
    PGk62iJ9RxnKQ1LQ==
    -----END OPENSSH PRIVATE KEY-----
    """

    static let publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK14FIZ7buWKb3KeaBO5p2cCQ6K5MiMo46dXxj/JtcVI test"
}
