import Foundation

@main
struct UpdateRevisionChecks {
    static func main() {
        let body = "Current release notes.\n\n<!-- macspaces-build:6 -->\n"
        let revision = ReleaseRevision.build(in: body)!
        precondition(ReleaseRevision.version(fromTag: "v1.1") == "1.1")
        precondition(ReleaseRevision.version(fromTag: "v1.0.0") == "1.0.0")
        precondition(ReleaseRevision.version(fromTag: "2.0") == "2.0")
        for invalid in ["", "v", "v1.", "v.1", "v1.1.1.1", "v1.1-beta", "latest", "v1..1", "v12345.0"] {
            precondition(ReleaseRevision.version(fromTag: invalid) == nil, invalid)
        }
        precondition(ReleaseRevision.isNewer(revision, than: 5), "Same public version must still update")
        precondition(!ReleaseRevision.isNewer(revision, than: 6), "Don't reinstall the current build")
        precondition(!ReleaseRevision.isNewer(revision, than: 7), "Don't downgrade a newer build")
        precondition(ReleaseRevision.isNewer(7, than: revision), "The next replacement must update")
        for invalid in [nil, "", "<!-- macspaces-build:0 -->", "<!-- macspaces-build:-1 -->",
                        "<!-- macspaces-build:6", "<!-- macspaces-build:6.0 -->",
                        "<!-- macspaces-build:99999999999999999999999999999 -->",
                        "<!-- macspaces-build:6 -->\n<!-- macspaces-build:7 -->"] {
            precondition(ReleaseRevision.build(in: invalid) == nil)
        }

        // Pre-release channel: newest build within the installed major only.
        func release(_ tag: String, _ build: Int?, draft: Bool = false, prerelease: Bool = true) -> ReleaseRevision.Candidate {
            .init(tag: tag, body: build.map { "Notes\n<!-- macspaces-build:\($0) -->" }, draft: draft, prerelease: prerelease)
        }
        let feed = [release("v2.34", 34), release("v1.14", 14, prerelease: false), release("v2.36", 36, draft: true),
                    release("v3.40", 40), release("v2.35", 35), release("v2.33", 33), release("v2.99", nil)]
        precondition(ReleaseRevision.major(of: "2.35") == 2 && ReleaseRevision.major(of: "1.0.0") == 1)
        precondition(ReleaseRevision.newest(in: feed, major: 2) == .init(index: 4, version: "2.35", build: 35),
                     "Newest 2.x wins; drafts, other majors and unmarked releases are skipped")
        precondition(ReleaseRevision.newest(in: feed, major: 1)?.build == 14)
        precondition(ReleaseRevision.newest(in: [release("v2.40", 40, prerelease: false)], major: 2)?.build == 40,
                     "A 2.x that becomes stable still reaches 2.x installs")
        precondition(ReleaseRevision.newest(in: [], major: 2) == nil)
        precondition(ReleaseRevision.newest(in: [release("v3.1", 50)], major: 2) == nil)
        // What the updater trusts: https from GitHub's release hosts, and a real signing team.
        precondition(ReleaseRevision.isTrustedDownload(URL(string: "https://github.com/zlichtman/MacSpaces/releases/download/v3.2/MacSpaces.dmg")!))
        precondition(ReleaseRevision.isTrustedDownload(URL(string: "HTTPS://Release-Assets.GitHubUserContent.com/x")!))
        precondition(!ReleaseRevision.isTrustedDownload(URL(string: "http://github.com/x.dmg")!), "plain http is refused")
        precondition(!ReleaseRevision.isTrustedDownload(URL(string: "https://github.com.evil.example/x.dmg")!), "look-alike hosts are refused")
        precondition(!ReleaseRevision.isTrustedDownload(URL(string: "https://evil.example/github.com/x.dmg")!))
        precondition(!ReleaseRevision.isTrustedDownload(URL(string: "file:///Users/x/MacSpaces.dmg")!))
        let signed = "Executable=/Applications/MacSpaces.app/Contents/MacOS/MacSpaces\nAuthority=Developer ID Application: Zach Lichtman (28LJG7MXT3)\nTeamIdentifier=28LJG7MXT3\nSealed Resources version=2"
        precondition(ReleaseRevision.signingTeam(fromCodesignOutput: signed) == "28LJG7MXT3")
        precondition(ReleaseRevision.signingTeam(fromCodesignOutput: "Signature=adhoc\nTeamIdentifier=not set") == nil, "ad-hoc builds have no team")
        precondition(ReleaseRevision.signingTeam(fromCodesignOutput: "TeamIdentifier=\n") == nil)
        precondition(ReleaseRevision.signingTeam(fromCodesignOutput: "code object is not signed at all") == nil)
        releaseSteps()
        print("Update checks passed: what pre-Sparkle copies accept (versions, replacement, current, older and malformed releases, pre-release channel, trusted download hosts, signing teams), the release steps that feed them and Sparkle, and Sparkle's settings")
    }

    /// Copies from before Sparkle reach the Sparkle version only through a release they accept, and
    /// Sparkle copies read the appcast beside it: the release steps must produce both.
    static func releaseSteps() {
        func read(_ path: String) -> String { try! String(contentsOfFile: path, encoding: .utf8) }
        let plist = try! PropertyListSerialization.propertyList(from: Data(contentsOf: URL(fileURLWithPath: "Sources/Resources/Info.plist")),
                                                               format: nil) as! [String: Any]
        let version = plist["CFBundleShortVersionString"] as! String, build = Int(plist["CFBundleVersion"] as! String)!

        // The notes publish-release.sh writes: RELEASE_NOTES.md, a blank line, one build marker.
        let publish = read("Scripts/publish-release.sh")
        precondition(publish.contains("(root/'notes.md').write_text(f'{notes}\\n\\n<!-- macspaces-build:{build} -->\\n')"),
                     "publish-release.sh writes the notes with one build marker")
        let notes = read("RELEASE_NOTES.md").trimmingCharacters(in: .whitespacesAndNewlines)
        let body = "\(notes)\n\n<!-- macspaces-build:\(build) -->\n"
        precondition(ReleaseRevision.build(in: body) == build, "Old copies read this release's build from its notes")
        precondition(ReleaseRevision.version(fromTag: "v\(version)") == version, "Old copies read the version from the tag")
        precondition(ReleaseRevision.newest(in: [.init(tag: "v\(version)", body: body, draft: false, prerelease: false)],
                                            major: ReleaseRevision.major(of: version)!)?.build == build)
        // The installer old copies download and the appcast Sparkle reads, both on the Latest release.
        for needed in ["gh release create \"$tag\" Releases/MacSpaces.dmg \"$staging/appcast/appcast.xml\"",
                       "gh release upload \"$tag\" Releases/MacSpaces.dmg \"$staging/appcast/appcast.xml\"",
                       "--latest", "generate_appcast", "sign_update", "--download-url-prefix"] {
            precondition(publish.contains(needed), "publish-release.sh: \(needed)")
        }
        // Sparkle's nested code is signed with the app's team before the app seals it.
        let package = read("Scripts/package-release.sh")
        for needed in ["SPARKLE_STAGED=\"$APP_STAGED/Contents/Frameworks/Sparkle.framework\"", "$SPARKLE_STAGED/Versions/B/XPCServices/Installer.xpc",
                       "$SPARKLE_STAGED/Versions/B/XPCServices/Downloader.xpc", "$SPARKLE_STAGED/Versions/B/Autoupdate",
                       "$SPARKLE_STAGED/Versions/B/Updater.app", "sign_sparkle \"$SIGNING_IDENTITY\" --timestamp\n"] {
            precondition(package.contains(needed), "package-release.sh signs \(needed)")
        }

        // Sparkle: the feed on the Latest release, the release key, hourly automatic checks and downloads.
        precondition(plist["SUFeedURL"] as? String == "https://github.com/zlichtman/MacSpaces/releases/latest/download/appcast.xml")
        precondition(plist["SUPublicEDKey"] as? String == "pZBzE9oqTKqoJLqNZBuuZRJXjyN1yDy4tNKSiNeiwTg=")
        precondition(plist["SUEnableAutomaticChecks"] as? Bool == true && plist["SUAutomaticallyUpdate"] as? Bool == true)
        precondition(plist["SUScheduledCheckInterval"] as? Int == 3600)
        precondition(plist["LSMinimumSystemVersion"] as? String == "13.0", "1.14's updater can't check the minimum macOS")
        precondition(read("project.yml").contains("url: https://github.com/sparkle-project/Sparkle.git\n    exactVersion: 2.10.1"))
    }
}
