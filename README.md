# app-package-backend-macos

macOS `.app` bundles for [app-package-protocol](https://github.com/egao1980/app-package-protocol): describe an application once, get a bundle with its `Info.plist`, icon and launchd agents. Everything is written in Lisp, so a bundle can be built on any OS. Only the executable inside has to be a macOS one.

## Load

```lisp
(asdf:load-system "app-package-backend-macos")
(asdf:load-system "xml-backend-native")        ; an XML writer, for the property lists
(asdf:load-system "compression-backend-chipz") ; a deflate codec, for the tarball
(asdf:load-system "image-backend-lisp")        ; a PNG and ICNS codec, when there are icons
```

The XML backend is always needed: without one, `info-plist` and everything that stages a bundle signal xml-protocol's `xml-encode-error`.

## Example

A GUI application with an agent that runs in the user's session. The payload here is a literal script; a real one is usually the directory that `cl-repo bundle` writes, `(make-payload :source #p"dist/hello/" :role :program)`.

```lisp
(defpackage #:my-packaging
  (:use #:cl #:app-package-protocol #:app-package-backend-macos))
(in-package #:my-packaging)

(defparameter *app*
  (make-application
   :name "hello" :version "1.2.3"
   :display-name "Hello" :identifier "org.example.hello"
   :payloads (list (make-payload :source (format nil "#!/bin/sh~%echo hello~%")
                                 :role :program :destination "hello"))
   :entry-points (list (make-entry-point :name "hello" :executable "hello"
                                         :kind :gui))
   :services (list (make-service :name "sync" :entry-point "hello"
                                 :arguments '("--sync") :scope :user
                                 :restart :on-failure))))

(defparameter *backend* (make-macos-app-backend :architecture "arm64"))

(validate-application *app* *backend*)          ; => T

(princ (launchd-plist *app* (first (application-services *app*)) *backend*))
;; <?xml version="1.0" encoding="UTF-8"?>
;; <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
;; <plist version="1.0">
;;   <dict>
;;     <key>Label</key>
;;     <string>org.example.hello.sync</string>
;;     <key>ProgramArguments</key>
;;     <array>
;;       <string>/Applications/Hello.app/Contents/MacOS/hello</string>
;;       <string>--sync</string>
;;     </array>
;;     <key>RunAtLoad</key>
;;     <true/>
;;     <key>KeepAlive</key>
;;     <dict>
;;       <key>SuccessfulExit</key>
;;       <false/>
;;     </dict>
;;   </dict>
;; </plist>

(defparameter *result*
  (build-package *app* *backend* :output-directory #p"dist/"))

(file-namestring (package-result-path *result*))
;; => "hello-1.2.3-macos-arm64.app.tar.gz"

(format t "~{~A~%~}" (package-result-paths *result*))
;; Hello.app
;; Hello.app/Contents
;; Hello.app/Contents/Info.plist
;; Hello.app/Contents/Library
;; Hello.app/Contents/Library/LaunchAgents
;; Hello.app/Contents/Library/LaunchAgents/org.example.hello.sync.plist
;; Hello.app/Contents/MacOS
;; Hello.app/Contents/MacOS/app-package.sexp
;; Hello.app/Contents/MacOS/hello
;; Hello.app/Contents/PkgInfo
```

The same description always gives the same bytes: dates in the archive are fixed.

## The backend

`(make-macos-app-backend &key architecture (minimum-system-version "11.0") (install-location "/Applications") (archive :tar.gz))`

| Option | Meaning |
|--------|---------|
| `architecture` | a string such as `"arm64"`, part of the archive's name; the default is this machine's |
| `minimum-system-version` | the oldest macOS the bundle opens on (`LSMinimumSystemVersion`) |
| `install-location` | the absolute directory the bundle will be installed in. Agents name their program by absolute path, so they work only there |
| `archive` | `:tar.gz` keeps file modes on every OS. NIL writes the bundle directory itself into the output directory; built on Windows, that directory has no executable bits |

The last three have readers: `macos-app-backend-minimum-system-version`, `macos-app-backend-install-location`, `macos-app-backend-archive`.

With an archive the package is `<name>-<version>-macos-<architecture>.app.tar.gz`; without one it is `<display name>.app`, which `(bundle-directory-name application backend)` returns. Replacing an existing bundle directory (`:overwrite t`, or the `continue` restart of `package-exists`) writes over it: files the new bundle no longer has stay, so delete the old bundle first.

| Payload role | Directory under `<display name>.app/Contents/` |
|------|-----------|
| `:program`, `:helper` | `MacOS/` |
| `:library` | `MacOS/lib/` |
| `:resource` | `Resources/` |
| `:documentation` | `Resources/doc/` |
| `:license` | `Resources/licenses/` |
| `:configuration` | `Resources/etc/` |
| `:data` | `Resources/data/` |

## What is generated

| From | Files under `Contents/` |
|------|-------|
| The application | `Info.plist`, with its URL schemes, and `PkgInfo` |
| The icon set | `Resources/<name>.icns`, from the largest source and never enlarged |
| A user-scope service | `Library/LaunchAgents/<identifier>.<service>.plist`, and its working directory |

Packaging does not register the agents: the application does (`SMAppService`), or the user with `launchctl bootstrap gui/<uid> <plist>`.

## The text files as strings

| Function | Returns |
|----------|---------|
| `(info-plist application backend)` | the bundle's `Info.plist` |
| `(launchd-plist application service backend)` | the launchd agent of a service, or NIL for a system-scope one |

## Problems and capabilities

`validate-application` and `build-package` signal the protocol's `invalid-application`. Besides the protocol's own problems it can hold `:missing-identifier`: the application has no `:identifier`. Staging and the two functions above signal the same error when a file cannot be written without what is missing, for example for a service that names an unknown entry point.

Text with a character XML does not allow, such as most control characters, signals xml-protocol's `xml-illegal-character-error`.

The backend can express `:gui-entry-point`, `:icons`, `:desktop-entry`, `:url-schemes`, `:service-user-scope`, `:service-restart`, `:service-restart-delay`, `:service-environment` and `:service-working-directory`. Everything else gives a warning and is left out (a console primary entry point is still the bundle's executable, it only has no terminal): a console program as the primary entry point, commands on the PATH, file associations, autostart, system-scope services, service accounts, dependencies and log files, OS requirements, install hooks and signing. The bundle is unsigned.

## Develop

```sh
cl-repo test
```

## Checking a bundle

`scripts/check-app.sh <bundle.app.tar.gz> <install location> <agent mark file>` checks the bundle of `scripts/sample-package.lisp` on macOS: `plutil -lint` on both property lists, modes, the icon read by `sips`, a run of the executable, `open -W` through LaunchServices, and `launchctl bootstrap` / `bootout` of the agent. CI (job `bundle`) saves a small SBCL executable with `scripts/sample-program.lisp`, builds the bundle around it and runs the check.

