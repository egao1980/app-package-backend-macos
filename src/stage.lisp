(in-package #:app-package-backend-macos)

;;; The files of the bundle that are not payloads.

(defun stage-icons (tree application backend)
  "The .icns file, made from the largest source and never larger than it."
  (let ((icons (application-icons application)))
    (when icons
      (tree-add-file
       tree (format nil "~A~A.icns" (role-directory backend application :resource)
                    (application-name application))
       (image-protocol:encode-image
        (image-protocol:icon-images
         (icon-image icons (icon-set-largest-size icons)) :icns)
        :icns)))))

(defun stage-agents (tree application backend)
  "The launchd agents, and the directories they run in."
  (dolist (service (application-services application))
    (let ((text (launchd-plist application service backend))
          (role (service-working-directory service)))
      (when text
        (tree-add-file
         tree (contents-path application backend
                             (format nil "Library/LaunchAgents/~A.plist"
                                     (service-label application service backend)))
         text)
        (when role
          (let ((directory (role-directory backend application role)))
            ;; payloads or another service may have made it
            (unless (tree-entry tree directory)
              (tree-add-directory tree directory))))))))

(defmethod stage-application (application (backend macos-app-backend))
  (let ((tree (stage-payloads application backend)))
    (tree-add-file tree (contents-path application backend "Info.plist")
                   (info-plist application backend))
    (tree-add-file tree (contents-path application backend "PkgInfo") "APPL????")
    (stage-icons tree application backend)
    (stage-agents tree application backend)
    tree))
