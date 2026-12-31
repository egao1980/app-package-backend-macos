(defsystem "app-package-backend-macos"
  :version "0.1.0"
  :description "app-package-protocol backend: macOS .app bundles with Info.plist, .icns and launchd plists"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ()
  :pathname "src"
  :serial t
  :components ((:file "package")
               (:file "app-package-backend-macos"))
  :in-order-to ((test-op (test-op "app-package-backend-macos/tests"))))

(defsystem "app-package-backend-macos/tests"
  :depends-on ("app-package-backend-macos" "rove")
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "main"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "Tests failed: ~A" (component-name c)))))
