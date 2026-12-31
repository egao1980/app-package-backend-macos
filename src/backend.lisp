(in-package #:app-package-backend-macos)

(defclass macos-app-backend (package-backend)
  ((minimum-system-version :initarg :minimum-system-version :initform "11.0"
                           :reader macos-app-backend-minimum-system-version
                           :documentation "The oldest macOS the application runs on.")
   (install-location :initarg :install-location :initform "/Applications"
                     :reader macos-app-backend-install-location
                     :documentation "The absolute directory the bundle is installed in.")
   (archive :initarg :archive :initform :tar.gz
            :reader macos-app-backend-archive
            :documentation "The archive format, or NIL for the bundle directory."))
  (:documentation "Writes macOS .app bundles. See MAKE-MACOS-APP-BACKEND."))

(defun make-macos-app-backend (&key architecture (minimum-system-version "11.0")
                                 (install-location "/Applications")
                                 (archive :tar.gz))
  "A backend that writes .app bundles for ARCHITECTURE, such as \"arm64\" (NIL:
this machine's). MINIMUM-SYSTEM-VERSION is the oldest macOS the bundle opens on.
INSTALL-LOCATION is the absolute directory it will be installed in: launchd
agents name their program by absolute path. ARCHIVE is :TAR.GZ, or NIL to write
the bundle directory itself."
  (check-type architecture (or null string))
  (check-type minimum-system-version string)
  (check-type install-location string)
  (check-type archive (member :tar.gz nil))
  (apply #'make-instance 'macos-app-backend
         :minimum-system-version minimum-system-version
         :install-location install-location :archive archive
         (when architecture (list :architecture architecture))))

(defmethod backend-format ((backend macos-app-backend)) :app)

(defmethod backend-os ((backend macos-app-backend)) :darwin)

(defmethod backend-capabilities ((backend macos-app-backend))
  '(:gui-entry-point :icons :desktop-entry :url-schemes :service-user-scope
    :service-restart :service-restart-delay :service-environment
    :service-working-directory))

(defun bundle-directory-name (application backend)
  "The name of APPLICATION's bundle directory: its display name and .app."
  (declare (ignore backend))
  (format nil "~A.app" (application-display-name application)))

(defun contents-path (application backend relative)
  "The path in the package of RELATIVE, a path under the bundle's Contents/."
  (format nil "~A/Contents/~A" (bundle-directory-name application backend)
          relative))

(defmethod role-directory ((backend macos-app-backend) application role)
  (contents-path application backend
                 (ecase role
                   ((:program :helper) "MacOS/")
                   (:library "MacOS/lib/")
                   (:resource "Resources/")
                   (:documentation "Resources/doc/")
                   (:license "Resources/licenses/")
                   (:configuration "Resources/etc/")
                   (:data "Resources/data/"))))

(defmethod package-file-name (application (backend macos-app-backend))
  (ecase (macos-app-backend-archive backend)
    (:tar.gz (format nil "~A-~A-macos-~A.app.tar.gz"
                     (application-name application)
                     (application-version application)
                     (backend-architecture backend)))
    ((nil) (bundle-directory-name application backend))))

;;; Problems

(defun problem (kind subject message)
  (make-condition 'application-problem :kind kind :subject subject
                                       :message message))

(defun missing-identifier (application)
  (problem :missing-identifier application
           "an .app needs an identifier such as org.example.hello"))

;; Only BACKEND is specialised, so the protocol's own problems come first.
(defmethod application-problems append (application (backend macos-app-backend))
  (unless (application-identifier application)
    (list (missing-identifier application))))
