(in-package #:app-package-backend-macos/tests)

(deftest the-macos-backend
  (let ((backend (arm64)))
    (ok (typep backend 'macos-app-backend))
    (ok (typep backend 'package-backend))
    (ok (eq :app (backend-format backend)))
    (ok (eq :darwin (backend-os backend)))
    (ok (equal "arm64" (backend-architecture backend)))
    (ok (equal "11.0" (macos-app-backend-minimum-system-version backend)))
    (ok (equal "/Applications" (macos-app-backend-install-location backend)))
    (ok (eq :tar.gz (macos-app-backend-archive backend))))
  (let ((backend (arm64 :minimum-system-version "13.0"
                        :install-location "/Users/jane/Applications"
                        :archive nil)))
    (ok (equal "13.0" (macos-app-backend-minimum-system-version backend)))
    (ok (equal "/Users/jane/Applications"
               (macos-app-backend-install-location backend)))
    (ok (null (macos-app-backend-archive backend)))))

(deftest what-an-app-bundle-can-express
  (ok (equal '(:gui-entry-point :icons :desktop-entry :url-schemes
               :service-user-scope :service-restart :service-restart-delay
               :service-environment :service-working-directory)
             (backend-capabilities (arm64))))
  (with-fixture (dir temp-dir)
    (ok (null (unsupported-features (simple-application dir) (arm64))))
    (ok (equal '(:commands-on-path :file-associations :autostart
                 :service-system-scope :service-user-account
                 :service-dependencies :service-log-file :os-requirements
                 :install-hooks)
               (mapcar #'unsupported-feature-name
                       (unsupported-features (full-application dir) (arm64)))))
    (let ((console (simple-application
                    dir :entry-points (list (make-entry-point
                                             :name "hello"
                                             :executable "hello")))))
      (ok (equal '(:console-entry-point)
                 (mapcar #'unsupported-feature-name
                         (unsupported-features console (arm64))))
          "an .app has no terminal"))))

(deftest role-directories-are-in-the-bundle
  (with-fixture (dir temp-dir)
    (let ((app (simple-application dir))
          (backend (arm64)))
      (ok (equal "Hello.app" (bundle-directory-name app backend)))
      (loop for (role directory)
              in '((:program "Hello.app/Contents/MacOS/")
                   (:helper "Hello.app/Contents/MacOS/")
                   (:library "Hello.app/Contents/MacOS/lib/")
                   (:resource "Hello.app/Contents/Resources/")
                   (:documentation "Hello.app/Contents/Resources/doc/")
                   (:license "Hello.app/Contents/Resources/licenses/")
                   (:configuration "Hello.app/Contents/Resources/etc/")
                   (:data "Hello.app/Contents/Resources/data/"))
            do (ok (equal directory (role-directory backend app role))
                   (format nil "~(~A~)" role))))
    (let ((app (simple-application dir :display-name "Hello World")))
      (ok (equal "Hello World.app" (bundle-directory-name app (arm64)))
          "the display name, spaces kept"))))

(deftest the-file-name
  (with-fixture (dir temp-dir)
    (let ((app (simple-application dir)))
      (ok (equal "hello-1.2.3-macos-arm64.app.tar.gz"
                 (package-file-name app (arm64))))
      (ok (equal "Hello.app" (package-file-name app (arm64 :archive nil)))
          "without an archive the package is the bundle directory"))))

(deftest what-an-app-bundle-requires
  (with-fixture (dir temp-dir)
    (ok (null (application-problems (simple-application dir) (arm64))))
    (let ((problems (application-problems
                     (simple-application dir :identifier nil) (arm64))))
      (ok (equal '(:missing-identifier) (mapcar #'problem-kind problems))))
    (let* ((app (simple-application dir :identifier nil :entry-points '()))
           (kinds (mapcar #'problem-kind (application-problems app (arm64)))))
      (ok (equal '(:missing-entry-point :missing-identifier) kinds)
          "the protocol's problems come first"))
    (ok (signals (validate-application (simple-application dir :identifier nil)
                                       (arm64))
                 'invalid-application))))
