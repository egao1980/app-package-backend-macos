# app-package-backend-macos

app-package-protocol backend: macOS .app bundles with Info.plist, .icns and launchd plists

```lisp
(asdf:load-system "app-package-backend-macos")
(app-package-backend-macos:greet "Ada") ; => "Hello, Ada!"
```

## Develop

```sh
cl-repo test                  # install the dependencies, run the Rove suite
cl-repo version --bump minor  # new API: bump the .asd :version
```

Dependencies go in `:depends-on`; `cl-repo sync` installs them from
`ghcr.io/egao1980/cl-systems` and writes `cl-repo.lock` (kept out of git).

## Publish

`.github/workflows/test.yml` runs the suite on Linux, macOS and Windows.
After a merge to `main`, publish the source package:

```sh
gh workflow run publish-checkout.yml
```
