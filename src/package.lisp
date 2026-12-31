(defpackage #:app-package-backend-macos
  (:use #:cl #:app-package-protocol)
  (:export #:macos-app-backend #:make-macos-app-backend
           #:macos-app-backend-minimum-system-version
           #:macos-app-backend-install-location
           #:macos-app-backend-archive
           #:bundle-directory-name
           ;; the text files of a bundle, as strings
           #:info-plist #:launchd-plist))
