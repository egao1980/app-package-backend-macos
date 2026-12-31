;;;; Builds dist/sample/apkg-sample-1.0.0-macos-<arch>.app.tar.gz around the
;;;; executable named by SAMPLE_PROGRAM (scripts/sample-program.lisp saves
;;;; one): a GUI entry point, an icon, a URL scheme and a launchd agent that
;;;; writes the file named by SAMPLE_MARK.  SAMPLE_INSTALL_LOCATION is where
;;;; the bundle will be unpacked (default /Applications).  CI unpacks it,
;;;; lints the property lists, starts the application and loads the agent:
;;;; .github/workflows/test.yml and scripts/check-app.sh.
;;;;
;;;;   cl-repo run -- sbcl --non-interactive --load scripts/sample-package.lisp

(require "asdf")
(asdf:load-system "app-package-backend-macos")
(asdf:load-system "compression-backend-chipz")
(asdf:load-system "image-backend-lisp")
(asdf:load-system "xml-backend-native")

(defpackage #:apkg-sample
  (:use #:cl #:app-package-protocol #:app-package-backend-macos))

(in-package #:apkg-sample)

(defun icon (side)
  (image-protocol:encode-image
   (image-protocol:make-image
    :width side :height side :format :rgba
    :pixels (make-array (* 4 side side) :element-type '(unsigned-byte 8)
                                        :initial-element 160))
   :png))

(defparameter *application*
  (make-application
   :name "apkg-sample" :version "1.0.0" :display-name "Packaging Sample"
   :identifier "org.cl-stack.apkg-sample"
   :summary "Sample bundle written by app-package-backend-macos"
   :payloads (list (make-payload
                    :source (uiop:parse-native-namestring
                             (or (uiop:getenv "SAMPLE_PROGRAM")
                                 (error "Set SAMPLE_PROGRAM to an executable.")))
                    :role :program :destination "apkg-sample")
                   (make-payload :source "greeting=hello" :role :resource
                                 :destination "sample.conf"))
   :entry-points (list (make-entry-point :name "apkg-sample"
                                         :executable "apkg-sample" :kind :gui))
   :icons (make-icon-set :sources (list (icon 256)))
   :desktop-entry (make-desktop-entry :url-schemes '("apkg-sample"))
   :services (list (make-service
                    :name "agent" :entry-point "apkg-sample" :scope :user
                    :arguments (list "--serve"
                                     (or (uiop:getenv "SAMPLE_MARK")
                                         "/tmp/apkg-sample-agent.txt"))
                    :restart :on-failure :restart-delay 5
                    :environment '(("APKG_SAMPLE_MODE" . "agent"))
                    :working-directory :data))))

(let* ((architecture (or (uiop:getenv "SAMPLE_ARCHITECTURE") "arm64"))
       (location (or (uiop:getenv "SAMPLE_INSTALL_LOCATION") "/Applications"))
       (result (build-package *application*
                              (make-macos-app-backend
                               :architecture architecture
                               :install-location location)
                              :output-directory (merge-pathnames "dist/sample/"
                                                                 (uiop:getcwd))
                              :overwrite t)))
  (format t "~A~%~D bytes, sha256 ~A~%"
          (package-result-path result) (package-result-size result)
          (package-result-checksum result)))
