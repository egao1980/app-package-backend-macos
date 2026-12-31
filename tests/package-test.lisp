(in-package #:app-package-backend-macos/tests)

(defun file-paths (tree)
  (sort (loop for entry in (tree-entries tree)
              when (eq :file (tree-entry-type entry))
                collect (tree-entry-path entry))
        #'string<))

(deftest the-staged-bundle
  (with-fixture (dir temp-dir)
    (let* ((app (full-application dir))
           (backend (arm64))
           (tree (stage-application app backend)))
      (ok (equal '("Hello.app/Contents/Info.plist"
                   "Hello.app/Contents/Library/LaunchAgents/org.example.hello.hello-agent.plist"
                   "Hello.app/Contents/MacOS/app-package.sexp"
                   "Hello.app/Contents/MacOS/hello"
                   "Hello.app/Contents/MacOS/lib/libfoo.dylib"
                   "Hello.app/Contents/PkgInfo"
                   "Hello.app/Contents/Resources/hello.icns"
                   "Hello.app/Contents/Resources/www/index.html")
                 (file-paths tree)))
      (flet ((mode (path) (tree-entry-mode (tree-entry tree path))))
        (ok (eql #o755 (mode "Hello.app/Contents/MacOS/hello")))
        (ok (eql #o755 (mode "Hello.app/Contents/MacOS/lib/libfoo.dylib")))
        (ok (eql #o644 (mode "Hello.app/Contents/Info.plist")))
        (ok (eql #o644 (mode "Hello.app/Contents/Resources/hello.icns"))))
      (ok (equal "APPL????" (tree-file-string tree "Hello.app/Contents/PkgInfo")))
      (ok (equal (info-plist app backend)
                 (tree-file-string tree "Hello.app/Contents/Info.plist")))
      (ok (equal (launchd-plist app (first (application-services app)) backend)
                 (tree-file-string
                  tree "Hello.app/Contents/Library/LaunchAgents/org.example.hello.hello-agent.plist")))
      (ok (eq :directory
              (tree-entry-type
               (tree-entry tree "Hello.app/Contents/Resources/data")))
          "a service's working directory exists")
      (let ((icns (tree-entry-octets
                   (tree-entry tree "Hello.app/Contents/Resources/hello.icns"))))
        (ok (eq :icns (image-protocol:sniff-format icns)))
        (ok (= 64 (image-protocol:image-width
                   (image-protocol:decode-image icns :formats '(:icns :png))))
            "the largest member is the source's size: nothing is enlarged"))
      (let ((layout (let ((*read-eval* nil))
                      (read-from-string
                       (tree-file-string
                        tree "Hello.app/Contents/MacOS/app-package.sexp")))))
        (ok (eq :app (getf layout :format)))
        (ok (equal "../Resources/"
                   (cdr (assoc :resource (getf layout :roles)))))))
    (ok (equal '("Hello.app/Contents/Info.plist"
                 "Hello.app/Contents/MacOS/app-package.sexp"
                 "Hello.app/Contents/MacOS/hello"
                 "Hello.app/Contents/MacOS/lib/libfoo.dylib"
                 "Hello.app/Contents/PkgInfo")
               (file-paths (stage-application (simple-application dir) (arm64))))
        "a plain application has nothing else")))

(defun members (archive)
  (mapcar #'compression-protocol:archive-entry-name
          (compression-protocol:archive-entries archive)))

(defun member-mode (archive name)
  (compression-protocol:archive-entry-mode
   (find name (compression-protocol:archive-entries archive) :test #'equal
         :key #'compression-protocol:archive-entry-name)))

(deftest the-archive
  (with-fixture (dir temp-dir)
    (let* ((app (full-application dir))
           (backend (arm64))
           (result (quietly
                     (build-package app backend
                                    :output-directory (merge-pathnames "out/" dir))))
           (path (package-result-path result))
           (archive (compression-protocol:open-archive (file-octets path)
                                                       :format :tar.gz))
           (names (members archive)))
      (ok (equal "hello-1.2.3-macos-arm64.app.tar.gz" (file-namestring path)))
      (ok (eq :app (package-result-format result)))
      (ok (= 64 (length (package-result-checksum result))))
      (ok (equal "Hello.app/" (first names)) "the bundle directory comes first")
      (ok (every (lambda (name) (eql 0 (search "Hello.app/" name))) names))
      (ok (member "Hello.app/Contents/MacOS/" names :test #'equal)
          "directories are members")
      (ok (equal (info-plist app backend)
                 (text (compression-protocol:read-entry
                        archive "Hello.app/Contents/Info.plist"))))
      (ok (eql #o755 (member-mode archive "Hello.app/Contents/MacOS/hello")))
      (ok (eql #o644 (member-mode archive "Hello.app/Contents/Info.plist")))
      (ok (eql #o755 (member-mode archive "Hello.app/Contents/MacOS/"))))))

(deftest the-bundle-directory
  (with-fixture (dir temp-dir)
    (let* ((app (simple-application dir))
           (result (build-package app (arm64 :archive nil)
                                  :output-directory (merge-pathnames "out/" dir)))
           (path (package-result-path result)))
      (ok (uiop:directory-pathname-p path))
      (ok (equal "Hello.app" (first (last (pathname-directory path)))))
      (ok (equal (info-plist app (arm64 :archive nil))
                 (text (file-octets (merge-pathnames "Contents/Info.plist" path)))))
      (ok (uiop:file-exists-p (merge-pathnames "Contents/MacOS/hello" path)))
      (ok (null (package-result-checksum result)) "a directory has no checksum")
      (ok (signals (build-package app (arm64 :archive nil)
                                  :output-directory (merge-pathnames "out/" dir))
                   'package-exists)
          "an existing bundle is not replaced silently"))))

(deftest building-is-repeatable
  (with-fixture (dir temp-dir)
    (let* ((app (full-application dir))
           (one (quietly (build-package
                          app (arm64)
                          :output-directory (merge-pathnames "one/" dir))))
           (two (quietly (build-package
                          app (arm64)
                          :output-directory (merge-pathnames "two/" dir)))))
      (ok (equal (package-result-checksum one) (package-result-checksum two))
          "the same description gives the same bytes"))))

(deftest signing-is-a-warning-for-now
  (with-fixture (dir temp-dir)
    (let* ((warned '())
           (app (simple-application
                 dir :signing (make-signing
                               :identity (stack-secrets:make-secret-ref
                                          :name "codesign" :key "identity"))))
           (result (handler-bind ((unsupported-feature
                                    (lambda (c)
                                      (push (unsupported-feature-name c) warned)
                                      (muffle-warning c))))
                     (build-package app (arm64) :output-directory dir))))
      (ok (equal '(:signing) warned))
      (ok (uiop:file-exists-p (package-result-path result))))))
