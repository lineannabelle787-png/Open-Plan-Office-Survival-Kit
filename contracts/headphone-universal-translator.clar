;; Headphone Universal Translator Smart Contract
;; Converts 'I'm wearing headphones' into 47 languages of 'please don't talk to me'
;; Blockchain-verified do-not-disturb status indicator

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-status (err u202))
(define-constant err-invalid-urgency (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-blocked-user (err u205))
(define-constant err-invalid-language (err u206))

;; Status levels
(define-constant status-available u0)
(define-constant status-busy u1)
(define-constant status-deep-focus u2)
(define-constant status-do-not-disturb u3)
(define-constant status-emergency-only u4)

;; Data Variables
(define-data-var total-users uint u0)
(define-data-var total-status-changes uint u0)
(define-data-var total-interruption-attempts uint u0)
(define-data-var total-languages-supported uint u47)

;; Data Maps
(define-map user-status
  { user: principal }
  {
    current-status: uint,
    status-message: (string-utf8 256),
    language-preference: uint,
    auto-reply-enabled: bool,
    status-start-time: uint,
    expected-duration: uint,
    interruption-count: uint,
    respect-score: uint
  }
)

(define-map language-translations
  { language-id: uint, status-level: uint }
  {
    translation: (string-utf8 128),
    cultural-context: (string-utf8 256),
    politeness-level: uint
  }
)

(define-map urgency-filters
  { user: principal }
  {
    allow-urgent: bool,
    allow-important: bool,
    allow-casual: bool,
    emergency-contacts: (list 10 principal),
    blocked-users: (list 20 principal)
  }
)

(define-map interruption-log
  { log-id: uint }
  {
    target-user: principal,
    initiator: principal,
    timestamp: uint,
    urgency-level: uint,
    allowed: bool,
    override-reason: (optional (string-utf8 128))
  }
)

(define-map colleague-relationships
  { user: principal, colleague: principal }
  {
    trust-level: uint,
    total-interactions: uint,
    successful-interruptions: uint,
    blocked: bool,
    notes: (string-utf8 256)
  }
)

(define-map status-history
  { user: principal, timestamp: uint }
  {
    status: uint,
    duration: uint,
    productivity-rating: uint
  }
)

;; Private Functions
(define-private (calculate-respect-score (interruptions uint) (status-adherence uint))
  (if (is-eq interruptions u0)
    u100
    (let
      (
        (base-score u100)
        (penalty (* interruptions u5))
      )
      (if (> penalty base-score)
        u0
        (- base-score penalty)
      )
    )
  )
)

(define-private (is-emergency-contact (user principal) (contact principal))
  (let
    (
      (filters (default-to 
        { allow-urgent: true, allow-important: true, allow-casual: false,
          emergency-contacts: (list), blocked-users: (list) }
        (map-get? urgency-filters { user: user })
      ))
      (emergency-list (get emergency-contacts filters))
    )
    (is-some (index-of emergency-list contact))
  )
)

(define-private (is-user-blocked (user principal) (requester principal))
  (let
    (
      (filters (default-to 
        { allow-urgent: true, allow-important: true, allow-casual: false,
          emergency-contacts: (list), blocked-users: (list) }
        (map-get? urgency-filters { user: user })
      ))
      (blocked-list (get blocked-users filters))
    )
    (is-some (index-of blocked-list requester))
  )
)

(define-private (get-status-message (status uint) (language uint))
  (let
    (
      (translation-data (map-get? language-translations 
        { language-id: language, status-level: status }))
    )
    (if (is-some translation-data)
      (get translation (unwrap-panic translation-data))
      u"Status not available"
    )
  )
)

;; Public Functions
(define-public (set-status (status uint) (message (string-utf8 256)) (duration uint))
  (let
    (
      (user tx-sender)
      (current-time stacks-block-height)
      (existing-status (default-to
        { current-status: u0, status-message: u"", language-preference: u1,
          auto-reply-enabled: false, status-start-time: u0, expected-duration: u0,
          interruption-count: u0, respect-score: u100 }
        (map-get? user-status { user: user })
      ))
    )
    (asserts! (<= status status-emergency-only) err-invalid-status)
    
    ;; Update status history
    (map-set status-history
      { user: user, timestamp: current-time }
      {
        status: status,
        duration: duration,
        productivity-rating: u0
      }
    )
    
    ;; Update current status
    (map-set user-status
      { user: user }
      (merge existing-status {
        current-status: status,
        status-message: message,
        status-start-time: current-time,
        expected-duration: duration,
        interruption-count: u0
      })
    )
    
    (var-set total-status-changes (+ (var-get total-status-changes) u1))
    (ok true)
  )
)

(define-public (request-interruption (target principal) (urgency uint))
  (let
    (
      (requester tx-sender)
      (current-time stacks-block-height)
      (target-status-data (unwrap! (map-get? user-status { user: target }) err-not-found))
      (target-status (get current-status target-status-data))
      (filters (default-to
        { allow-urgent: true, allow-important: true, allow-casual: false,
          emergency-contacts: (list), blocked-users: (list) }
        (map-get? urgency-filters { user: target })
      ))
      (is-blocked (is-user-blocked target requester))
      (is-emergency (is-emergency-contact target requester))
      (log-id (+ (var-get total-interruption-attempts) u1))
    )
    (asserts! (not is-blocked) err-blocked-user)
    (asserts! (<= urgency u3) err-invalid-urgency)
    
    (let
      (
        (allowed (or
          is-emergency
          (and (is-eq urgency u3) (get allow-urgent filters))
          (and (is-eq urgency u2) (get allow-important filters))
          (and (is-eq urgency u1) (get allow-casual filters))
          (is-eq target-status status-available)
        ))
      )
      ;; Log the interruption attempt
      (map-set interruption-log
        { log-id: log-id }
        {
          target-user: target,
          initiator: requester,
          timestamp: current-time,
          urgency-level: urgency,
          allowed: allowed,
          override-reason: none
        }
      )
      
      ;; Update interruption count if not allowed
      (if (not allowed)
        (map-set user-status
          { user: target }
          (merge target-status-data {
            interruption-count: (+ (get interruption-count target-status-data) u1)
          })
        )
        true
      )
      
      (var-set total-interruption-attempts log-id)
      (ok allowed)
    )
  )
)

(define-public (set-urgency-filters (urgent bool) (important bool) (casual bool))
  (let
    (
      (user tx-sender)
      (existing-filters (default-to
        { allow-urgent: true, allow-important: true, allow-casual: false,
          emergency-contacts: (list), blocked-users: (list) }
        (map-get? urgency-filters { user: user })
      ))
    )
    (ok (map-set urgency-filters
      { user: user }
      (merge existing-filters {
        allow-urgent: urgent,
        allow-important: important,
        allow-casual: casual
      })
    ))
  )
)

(define-public (add-emergency-contact (contact principal))
  (let
    (
      (user tx-sender)
      (existing-filters (default-to
        { allow-urgent: true, allow-important: true, allow-casual: false,
          emergency-contacts: (list), blocked-users: (list) }
        (map-get? urgency-filters { user: user })
      ))
      (current-list (get emergency-contacts existing-filters))
    )
    (ok (map-set urgency-filters
      { user: user }
      (merge existing-filters {
        emergency-contacts: (unwrap-panic (as-max-len? 
          (append current-list contact) u10))
      })
    ))
  )
)

(define-public (block-user (blocked-user principal))
  (let
    (
      (user tx-sender)
      (existing-filters (default-to
        { allow-urgent: true, allow-important: true, allow-casual: false,
          emergency-contacts: (list), blocked-users: (list) }
        (map-get? urgency-filters { user: user })
      ))
      (current-list (get blocked-users existing-filters))
    )
    (ok (map-set urgency-filters
      { user: user }
      (merge existing-filters {
        blocked-users: (unwrap-panic (as-max-len? 
          (append current-list blocked-user) u20))
      })
    ))
  )
)

(define-public (set-language-preference (language-id uint))
  (let
    (
      (user tx-sender)
      (existing-status (default-to
        { current-status: u0, status-message: u"", language-preference: u1,
          auto-reply-enabled: false, status-start-time: u0, expected-duration: u0,
          interruption-count: u0, respect-score: u100 }
        (map-get? user-status { user: user })
      ))
    )
    (asserts! (<= language-id (var-get total-languages-supported)) err-invalid-language)
    (ok (map-set user-status
      { user: user }
      (merge existing-status {
        language-preference: language-id
      })
    ))
  )
)

(define-public (register-translation (lang-id uint) (status-lvl uint) 
                                    (trans (string-utf8 128)) 
                                    (context (string-utf8 256)) 
                                    (politeness uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set language-translations
      { language-id: lang-id, status-level: status-lvl }
      {
        translation: trans,
        cultural-context: context,
        politeness-level: politeness
      }
    ))
  )
)

;; Read-only Functions
(define-read-only (get-user-status (user principal))
  (ok (map-get? user-status { user: user }))
)

(define-read-only (get-translation (language-id uint) (status-level uint))
  (ok (map-get? language-translations { language-id: language-id, status-level: status-level }))
)

(define-read-only (get-urgency-filters (user principal))
  (ok (map-get? urgency-filters { user: user }))
)

(define-read-only (can-interrupt (target principal) (requester principal) (urgency uint))
  (let
    (
      (target-status-data (map-get? user-status { user: target }))
      (filters (map-get? urgency-filters { user: target }))
    )
    (if (and (is-some target-status-data) (is-some filters))
      (let
        (
          (status (get current-status (unwrap-panic target-status-data)))
          (filter-data (unwrap-panic filters))
          (is-blocked (is-user-blocked target requester))
          (is-emergency (is-emergency-contact target requester))
        )
        (ok (and
          (not is-blocked)
          (or
            is-emergency
            (is-eq status status-available)
            (and (is-eq urgency u3) (get allow-urgent filter-data))
          )
        ))
      )
      (ok false)
    )
  )
)

(define-read-only (get-interruption-log (log-id uint))
  (ok (map-get? interruption-log { log-id: log-id }))
)

(define-read-only (get-status-history (user principal) (timestamp uint))
  (ok (map-get? status-history { user: user, timestamp: timestamp }))
)

(define-read-only (get-total-users)
  (ok (var-get total-users))
)

(define-read-only (get-total-status-changes)
  (ok (var-get total-status-changes))
)

(define-read-only (get-colleague-relationship (user principal) (colleague principal))
  (ok (map-get? colleague-relationships { user: user, colleague: colleague }))
)

;; title: headphone-universal-translator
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

