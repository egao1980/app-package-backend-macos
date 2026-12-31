(defsystem "app-package-backend-macos"
  :version "0.1.0"
  :description "app-package-protocol backend: macOS .app bundles with Info.plist, .icns and launchd plists"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ((:version "app-package-protocol" "0.1.0")
               (:version "compression-protocol" "0.17.0")
               (:version "image-protocol" "0.5.0")
               (:version "xml-protocol" "0.9.0"))
  :pathname "src"
  :serial t
  :components ((:file "package")
               (:file "backend")
               (:file "text")
               (:file "stage")
               (:file "build"))
  :in-order-to ((test-op (test-op "app-package-backend-macos/tests"))))

(defsystem "app-package-backend-macos/tests"
  :depends-on ("app-package-backend-macos"
               "compression-backend-chipz"
               (:version "image-backend-lisp" "0.2.0")
               "xml-backend-native"
               (:version "rove" "0.15.1")
               (:version "rove-fixtures" "0.1.2"))
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "backend-test")
               (:file "text-test")
               (:file "package-test"))
  :perform (test-op (o c)
                    (unless (symbol-call :rove :run c)
                      (error "Tests failed: ~A" (component-name c)))))
