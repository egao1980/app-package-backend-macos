---
system: app-package-backend-macos
test-system: app-package-backend-macos/tests
brief: .team-solve/brief.md
---

# app-package-backend-macos 0.1.0: `.app` bundles (cl-stack#1465, first slice)

Implement `macos-app-backend` for `app-package-protocol` 0.1.0 (published; README at https://github.com/egao1980/app-package-protocol) so that `app-package-backend-macos/tests` passes.

`.team-solve/brief.md` is a snapshot of cl-stack `docs/capabilities/app-package.md`; its section "Backend: macOS `.app`" plus the protocol sections are the specification. `tests/` is the sealed contract. `src/package.lisp` is a skeleton: keep its exports, add files and the `.asd` components, and rewrite `README.md` for the real API (the scaffold's text is a placeholder), with one worked example that you ran.

## Details the tests rely on (they refine the brief)

- `(make-macos-app-backend &key architecture (minimum-system-version "11.0") (install-location "/Applications") (archive :tar.gz))`, readers `macos-app-backend-minimum-system-version`, `-install-location`, `-archive` (`:tar.gz` or NIL).
- `(bundle-directory-name application backend)` is `<display name>.app`. Every role directory starts with it.
- `backend-capabilities`: the brief's list, in the order of the protocol's feature table.
- `application-problems append (application (backend macos-app-backend))` leaves the application argument unspecialised, so the protocol's problems come first. It adds `:missing-identifier` (subject the application).
- `info-plist` and `launchd-plist` return XML property lists as strings: the XML declaration, the Apple DOCTYPE line exactly as in `tests/text-test.lisp`, `<plist version="1.0">`, one top-level `<dict>`, `</plist>` and a final newline. Keys in the order the tests show; a key with nothing to say is left out. Booleans are `<true/>` / `<false/>`, numbers `<integer>`. Text is escaped. Build the document with xml-protocol (its escaping at least); the exact indentation is yours.
- `Info.plist`: `CFBundleExecutable` is the primary entry point's executable name, `CFBundleIconFile` the application's name (only with an icon set), `CFBundleURLTypes` one dict (`CFBundleURLName` the identifier, `CFBundleURLSchemes` the schemes) only with URL schemes.
- `launchd-plist application service backend`: NIL for a system-scope service. `Label` is `<identifier>.<service name>`. `ProgramArguments` is the absolute path of the entry point's executable under `<install location>/<bundle>/Contents/MacOS/`, then the entry point's and the service's arguments. `RunAtLoad` true for `:auto`. `KeepAlive`: `<false/>` for `:never`, a dict `SuccessfulExit` false for `:on-failure`, `<true/>` for `:always`. `ThrottleInterval`, `EnvironmentVariables`, `WorkingDirectory` (absolute, no final `/`) only when set.
- `stage-application`: `stage-payloads`, `Contents/Info.plist`, `Contents/PkgInfo` (`APPL????`, no newline), `Contents/Resources/<name>.icns` with an icon set (`image-protocol:icon-images` of `(icon-image icons (icon-set-largest-size icons))` for `:icns`, then `encode-image … :icns`), one `Contents/Library/LaunchAgents/<label>.plist` per user-scope service, and a service's working directory as a directory.
- `package-file-name`: `<name>-<version>-macos-<architecture>.app.tar.gz`, or the bundle directory name with `:archive nil`.
- `build-package`: with `:tar.gz`, one archive of `tree-archive-entries … :directories t` (the bundle directory first, modes kept, compression-protocol's fixed dates so that the same description gives the same bytes). With `:archive nil`, `write-tree` into the output directory; the result's path is the bundle directory as a directory pathname. The protocol's `:around` method must refuse an existing bundle directory with `package-exists`; if the published protocol does not do that for a directory, stop and report it.
- `sign-package` is not implemented here: the protocol's default method stands.
## Working rules (workspace)

- Lisp files (`.lisp`, `.asd`) are read and edited with the `lisp-code` MCP tools only (`source-*`, `edit`); paths are relative to the workspace root `D:\work\cl-workspace`, so this repository is `lane-app-package-backend-macos-app-package-win-5d08/…`. No Edit, Write or sed on Lisp files, no generic grep over them.
- One live image for the loop: `repl-spawn` with a connection name of your own (prefix `app-package-macos-`), `directory` this repository, `command` `cl-repo run -- ros +Q run --` (the first spawn may time out while it syncs: check `repl-list` before spawning again); pass `connection` on every call; `repl-compile` changed forms and rerun the focused test there. Bind `*standard-output*` to a broadcast stream around `asdf:load-system`. Disconnect with `kill` before you return, and stop only processes you started, by process id.
- Shell commands run through `pwsh D:\work\cl-workspace\scripts\run_cmd.ps1 -- …` (PowerShell, not Git Bash). Do not commit, push or open PRs: the coordinator does.
- Use only what `app-package-protocol`, `compression-protocol`, `image-protocol` and the other dependencies export; no `pkg::internal`. Something missing from a public interface: stop and say what, do not work around it. No new third-party dependencies; no private archive, image, XML or JSON code. Dependency floors as `(:version "name" "x.y.z")`.
- Conditions and restarts are the protocol's. Docstrings on every exported function.
- Install nothing on the machine. Do not register, start or stop Windows services and do not touch the registry: generated scripts are checked as text only. Do not touch `tests/`, this file or the brief.
- `app-package-backend-deb` (https://github.com/egao1980/app-package-backend-deb, checkout `D:\work\cl-workspace\lane-app-package-backend-deb-app-package-win-5d08`, read-only) is the finished sibling backend: follow its file split and style.
