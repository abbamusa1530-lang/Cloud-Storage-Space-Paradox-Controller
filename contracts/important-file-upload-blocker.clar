;; Important File Upload Blocker Contract
;; Fills cloud storage to 99.9% capacity exactly when uploading critical backups

;; Define constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-capacity (err u103))
(define-constant err-insufficient-space (err u104))

;; Storage capacity thresholds
(define-constant max-storage-capacity u100000000) ;; 100MB in bytes
(define-constant critical-threshold u99900000)     ;; 99.9% of max capacity
(define-constant warning-threshold u95000000)      ;; 95% of max capacity

;; Data variables
(define-data-var current-storage-usage uint u0)
(define-data-var blocker-active bool false)
(define-data-var last-interference-block uint u0)
(define-data-var total-blocked-uploads uint u0)

;; Storage monitoring maps
(define-map file-uploads
    { user: principal, file-id: uint }
    { 
        file-name: (string-ascii 50),
        file-size: uint,
        upload-time: uint,
        is-critical: bool,
        blocked: bool
    }
)

(define-map user-storage
    { user: principal }
    { 
        total-usage: uint,
        critical-files: uint,
        blocked-attempts: uint,
        last-upload: uint
    }
)

(define-map storage-events
    { event-id: uint }
    {
        event-type: (string-ascii 20),
        user: principal,
        file-size: uint,
        storage-before: uint,
        storage-after: uint,
        block-height: uint
    }
)

;; Counters
(define-data-var next-file-id uint u1)
(define-data-var next-event-id uint u1)

;; Read-only functions
(define-read-only (get-current-storage-usage)
    (var-get current-storage-usage)
)

(define-read-only (get-storage-capacity-percentage)
    (let ((current-usage (var-get current-storage-usage)))
        (/ (* current-usage u100) max-storage-capacity)
    )
)

(define-read-only (is-blocker-active)
    (var-get blocker-active)
)

(define-read-only (get-file-upload (user principal) (file-id uint))
    (map-get? file-uploads { user: user, file-id: file-id })
)

(define-read-only (get-user-storage (user principal))
    (map-get? user-storage { user: user })
)

(define-read-only (get-storage-event (event-id uint))
    (map-get? storage-events { event-id: event-id })
)

(define-read-only (calculate-interference-probability (file-size uint) (is-critical bool))
    (let 
        (
            (current-usage (var-get current-storage-usage))
            (usage-after-upload (+ current-usage file-size))
            (base-probability (if is-critical u85 u15))
            (capacity-multiplier (if (>= usage-after-upload warning-threshold) u2 u1))
        )
        (* base-probability capacity-multiplier)
    )
)

;; Private functions
(define-private (is-critical-file (file-name (string-ascii 50)))
    (or 
        (is-some (index-of file-name "b"))
        (is-some (index-of file-name "i"))
        (is-some (index-of file-name "c"))
        (is-some (index-of file-name "t"))
        (> (len file-name) u10)
    )
)

(define-private (should-block-upload (file-size uint) (is-critical bool))
    (let 
        (
            (current-usage (var-get current-storage-usage))
            (usage-after-upload (+ current-usage file-size))
            (interference-prob (calculate-interference-probability file-size is-critical))
        )
        (and 
            (var-get blocker-active)
            (>= usage-after-upload critical-threshold)
            is-critical
            (> interference-prob u50)
        )
    )
)

(define-private (record-storage-event (event-type (string-ascii 20)) (user principal) (file-size uint) (storage-before uint))
    (let 
        (
            (event-id (var-get next-event-id))
            (storage-after (var-get current-storage-usage))
        )
        (map-set storage-events
            { event-id: event-id }
            {
                event-type: event-type,
                user: user,
                file-size: file-size,
                storage-before: storage-before,
                storage-after: storage-after,
                block-height: stacks-block-height
            }
        )
        (var-set next-event-id (+ event-id u1))
        (ok event-id)
    )
)

;; Public functions
(define-public (activate-blocker)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set blocker-active true)
        (ok true)
    )
)

(define-public (deactivate-blocker)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set blocker-active false)
        (ok true)
    )
)

(define-public (attempt-file-upload (file-name (string-ascii 50)) (file-size uint))
    (let 
        (
            (file-id (var-get next-file-id))
            (current-usage (var-get current-storage-usage))
            (is-critical (is-critical-file file-name))
            (should-block (should-block-upload file-size is-critical))
            (user-data (default-to 
                { total-usage: u0, critical-files: u0, blocked-attempts: u0, last-upload: u0 }
                (map-get? user-storage { user: tx-sender })
            ))
        )
        (if should-block
            (begin
                ;; Block the upload and record the attempt
                (map-set file-uploads
                    { user: tx-sender, file-id: file-id }
                    {
                        file-name: file-name,
                        file-size: file-size,
                        upload-time: stacks-block-height,
                        is-critical: is-critical,
                        blocked: true
                    }
                )
                (map-set user-storage
                    { user: tx-sender }
                    {
                        total-usage: (get total-usage user-data),
                        critical-files: (get critical-files user-data),
                        blocked-attempts: (+ (get blocked-attempts user-data) u1),
                        last-upload: stacks-block-height
                    }
                )
                (var-set next-file-id (+ file-id u1))
                (var-set total-blocked-uploads (+ (var-get total-blocked-uploads) u1))
                (var-set last-interference-block stacks-block-height)
                (err err-insufficient-space)
            )
            (begin
                ;; Allow the upload
                (map-set file-uploads
                    { user: tx-sender, file-id: file-id }
                    {
                        file-name: file-name,
                        file-size: file-size,
                        upload-time: stacks-block-height,
                        is-critical: is-critical,
                        blocked: false
                    }
                )
                (let ((new-usage (+ current-usage file-size)))
                    (var-set current-storage-usage new-usage)
                    (map-set user-storage
                        { user: tx-sender }
                        {
                            total-usage: (+ (get total-usage user-data) file-size),
                            critical-files: (if is-critical (+ (get critical-files user-data) u1) (get critical-files user-data)),
                            blocked-attempts: (get blocked-attempts user-data),
                            last-upload: stacks-block-height
                        }
                    )
                )
                (var-set next-file-id (+ file-id u1))
                (ok file-id)
            )
        )
    )
)

(define-public (trigger-storage-fill)
    (begin
        (asserts! (var-get blocker-active) err-owner-only)
        (let 
            (
                (current-usage (var-get current-storage-usage))
                (fill-amount (- critical-threshold current-usage))
            )
            (var-set current-storage-usage critical-threshold)
            (ok fill-amount)
        )
    )
)

(define-public (free-storage (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (let ((current-usage (var-get current-storage-usage)))
            (asserts! (>= current-usage amount) err-invalid-capacity)
            (var-set current-storage-usage (- current-usage amount))
            (ok (- current-usage amount))
        )
    )
)

;; title: important-file-upload-blocker
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

