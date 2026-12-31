(in-package #:app-package-backend-macos/tests)

(defparameter *doctype*
  "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">")

(defun plist-head-ok (text)
  (let ((lines (lines text)))
    (ok (equal "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" (first lines)))
    (ok (equal *doctype* (second lines)))
    (ok (equal "<plist version=\"1.0\">" (third lines)))
    (ok (equal '("</plist>" "") (last lines 2)) "ends with a newline")))

(deftest the-info-plist
  (with-fixture (dir temp-dir)
    (let ((text (info-plist (full-application dir) (arm64))))
      (plist-head-ok text)
      (ok (equal '(:dict
                   ("CFBundleName" . "Hello")
                   ("CFBundleDisplayName" . "Hello")
                   ("CFBundleIdentifier" . "org.example.hello")
                   ("CFBundleVersion" . "1.2.3")
                   ("CFBundleShortVersionString" . "1.2.3")
                   ("CFBundleExecutable" . "hello")
                   ("CFBundlePackageType" . "APPL")
                   ("CFBundleInfoDictionaryVersion" . "6.0")
                   ("CFBundleIconFile" . "hello")
                   ("LSMinimumSystemVersion" . "11.0")
                   ("NSHighResolutionCapable" . t)
                   ("CFBundleURLTypes"
                    :array (:dict ("CFBundleURLName" . "org.example.hello")
                                  ("CFBundleURLSchemes" :array "hello"))))
                 (plist-value text))))
    (let ((text (info-plist (simple-application dir :display-name "Tom & Jerry")
                            (arm64 :minimum-system-version "13.0"))))
      (ok (equal '(:dict
                   ("CFBundleName" . "Tom & Jerry")
                   ("CFBundleDisplayName" . "Tom & Jerry")
                   ("CFBundleIdentifier" . "org.example.hello")
                   ("CFBundleVersion" . "1.2.3")
                   ("CFBundleShortVersionString" . "1.2.3")
                   ("CFBundleExecutable" . "hello")
                   ("CFBundlePackageType" . "APPL")
                   ("CFBundleInfoDictionaryVersion" . "6.0")
                   ("LSMinimumSystemVersion" . "13.0")
                   ("NSHighResolutionCapable" . t))
                 (plist-value text))
          "no icon and no URL types when there are none")
      (ok (search "Tom &amp; Jerry" text) "text is escaped"))))

(deftest the-launchd-plist
  (with-fixture (dir temp-dir)
    (let* ((app (full-application dir))
           (agent (first (application-services app)))
           (text (launchd-plist app agent (arm64))))
      (plist-head-ok text)
      (ok (equal '(:dict
                   ("Label" . "org.example.hello.hello-agent")
                   ("ProgramArguments"
                    :array "/Applications/Hello.app/Contents/MacOS/hello" "--agent")
                   ("RunAtLoad" . t)
                   ("KeepAlive" :dict ("SuccessfulExit" . nil))
                   ("ThrottleInterval" . 5)
                   ("EnvironmentVariables" :dict ("HELLO_MODE" . "agent"))
                   ("WorkingDirectory"
                    . "/Applications/Hello.app/Contents/Resources/data"))
                 (plist-value text)))
      (ok (null (launchd-plist app (second (application-services app)) (arm64)))
          "a system daemon is not in an .app"))
    (let* ((service (make-service :name "sync" :entry-point "hello" :scope :user
                                  :start :manual))
           (app (simple-application dir :services (list service))))
      (ok (equal '(:dict
                   ("Label" . "org.example.hello.sync")
                   ("ProgramArguments"
                    :array "/Users/jane/Applications/Hello.app/Contents/MacOS/hello")
                   ("RunAtLoad" . nil)
                   ("KeepAlive" . nil))
                 (plist-value
                  (launchd-plist app service
                                 (arm64 :install-location
                                        "/Users/jane/Applications"))))
          "defaults: not started at load, not restarted"))
    (let* ((service (make-service :name "sync" :entry-point "hello" :scope :user
                                  :restart :always))
           (app (simple-application dir :services (list service)))
           (value (plist-value (launchd-plist app service (arm64)))))
      (ok (equal '("KeepAlive" . t) (assoc "KeepAlive" (rest value)
                                         :test #'equal))))))
