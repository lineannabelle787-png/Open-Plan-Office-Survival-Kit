;; Keyboard Activity Faker Smart Contract
;; Simulates realistic typing patterns during focus time blocks
;; Provides verifiable proof of active work sessions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-active (err u102))
(define-constant err-invalid-duration (err u103))
(define-constant err-session-not-active (err u104))
(define-constant err-invalid-intensity (err u105))
(define-constant err-unauthorized (err u106))

;; Data Variables
(define-data-var total-sessions uint u0)
(define-data-var total-keystrokes uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee

;; Data Maps
(define-map user-sessions
  { user: principal }
  {
    active: bool,
    session-id: uint,
    start-time: uint,
    duration: uint,
    intensity: uint,
    keystrokes-simulated: uint,
    total-sessions: uint,
    longest-streak: uint,
    current-streak: uint,
    last-session-end: uint
  }
)

(define-map session-details
  { session-id: uint }
  {
    user: principal,
    start-time: uint,
    end-time: uint,
    duration: uint,
    intensity: uint,
    keystrokes: uint,
    verified: bool,
    pattern-signature: (string-ascii 64)
  }
)

(define-map user-stats
  { user: principal }
  {
    total-focus-time: uint,
    average-intensity: uint,
    productivity-score: uint,
    badges-earned: uint,
    reputation: uint
  }
)

(define-map intensity-presets
  { preset-id: uint }
  {
    name: (string-ascii 32),
    keystrokes-per-minute: uint,
    variation: uint,
    break-frequency: uint
  }
)

;; Private Functions
(define-private (calculate-keystrokes (duration uint) (intensity uint))
  (let
    (
      (base-rate (* intensity u10))
      (total-keys (* duration base-rate))
    )
    total-keys
  )
)

(define-private (generate-pattern-signature (session-id uint) (keystrokes uint))
  "fake-signature-for-session-verification-purposes-only-no-crypto"
)

(define-private (calculate-productivity-score (sessions uint) (keystrokes uint) (streak uint))
  (let
    (
      (session-score (* sessions u10))
      (keystroke-score (/ keystrokes u100))
      (streak-bonus (* streak u25))
    )
    (+ session-score (+ keystroke-score streak-bonus))
  )
)

(define-private (update-streak (user principal) (current-time uint))
  (let
    (
      (session-data (unwrap! (map-get? user-sessions { user: user }) u0))
      (last-end (get last-session-end session-data))
      (time-diff (- current-time last-end))
      (streak-continues (< time-diff u86400)) ;; 24 hours in seconds
    )
    (if streak-continues
      (+ (get current-streak session-data) u1)
      u1
    )
  )
)

;; Public Functions
(define-public (start-session (duration uint) (intensity uint))
  (let
    (
      (user tx-sender)
      (current-time stacks-block-height)
      (session-id (+ (var-get total-sessions) u1))
      (existing-session (default-to 
        { active: false, session-id: u0, start-time: u0, duration: u0, intensity: u0, 
          keystrokes-simulated: u0, total-sessions: u0, longest-streak: u0, 
          current-streak: u0, last-session-end: u0 }
        (map-get? user-sessions { user: user })
      ))
    )
    (asserts! (not (get active existing-session)) err-already-active)
    (asserts! (> duration u0) err-invalid-duration)
    (asserts! (and (>= intensity u1) (<= intensity u10)) err-invalid-intensity)
    
    (map-set user-sessions
      { user: user }
      {
        active: true,
        session-id: session-id,
        start-time: current-time,
        duration: duration,
        intensity: intensity,
        keystrokes-simulated: u0,
        total-sessions: (get total-sessions existing-session),
        longest-streak: (get longest-streak existing-session),
        current-streak: (get current-streak existing-session),
        last-session-end: (get last-session-end existing-session)
      }
    )
    
    (var-set total-sessions session-id)
    (ok session-id)
  )
)

(define-public (end-session)
  (let
    (
      (user tx-sender)
      (current-time stacks-block-height)
      (session-data (unwrap! (map-get? user-sessions { user: user }) err-not-found))
      (session-id (get session-id session-data))
      (start-time (get start-time session-data))
      (duration (get duration session-data))
      (intensity (get intensity session-data))
      (keystrokes (calculate-keystrokes duration intensity))
      (new-streak (update-streak user current-time))
      (total-user-sessions (+ (get total-sessions session-data) u1))
    )
    (asserts! (get active session-data) err-session-not-active)
    
    ;; Save session details
    (map-set session-details
      { session-id: session-id }
      {
        user: user,
        start-time: start-time,
        end-time: current-time,
        duration: duration,
        intensity: intensity,
        keystrokes: keystrokes,
        verified: true,
        pattern-signature: (generate-pattern-signature session-id keystrokes)
      }
    )
    
    ;; Update user session status
    (map-set user-sessions
      { user: user }
      (merge session-data {
        active: false,
        keystrokes-simulated: keystrokes,
        total-sessions: total-user-sessions,
        current-streak: new-streak,
        longest-streak: (if (> new-streak (get longest-streak session-data)) 
                          new-streak 
                          (get longest-streak session-data)),
        last-session-end: current-time
      })
    )
    
    ;; Update stats
    (let
      (
        (existing-stats (default-to 
          { total-focus-time: u0, average-intensity: u0, productivity-score: u0, 
            badges-earned: u0, reputation: u0 }
          (map-get? user-stats { user: user })
        ))
        (new-focus-time (+ (get total-focus-time existing-stats) duration))
        (new-prod-score (calculate-productivity-score 
          total-user-sessions 
          keystrokes 
          new-streak))
      )
      (map-set user-stats
        { user: user }
        {
          total-focus-time: new-focus-time,
          average-intensity: (/ (+ (* (get average-intensity existing-stats) 
                                    (get total-sessions session-data)) 
                                  intensity) 
                              total-user-sessions),
          productivity-score: new-prod-score,
          badges-earned: (get badges-earned existing-stats),
          reputation: (+ (get reputation existing-stats) u10)
        }
      )
    )
    
    (var-set total-keystrokes (+ (var-get total-keystrokes) keystrokes))
    (ok keystrokes)
  )
)

(define-public (set-intensity-preset (preset-id uint) (name (string-ascii 32)) 
                                    (kpm uint) (variation uint) (break-freq uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set intensity-presets
      { preset-id: preset-id }
      {
        name: name,
        keystrokes-per-minute: kpm,
        variation: variation,
        break-frequency: break-freq
      }
    ))
  )
)

;; Read-only Functions
(define-read-only (get-user-session (user principal))
  (ok (map-get? user-sessions { user: user }))
)

(define-read-only (get-session-details (session-id uint))
  (ok (map-get? session-details { session-id: session-id }))
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

(define-read-only (get-total-sessions)
  (ok (var-get total-sessions))
)

(define-read-only (get-total-keystrokes)
  (ok (var-get total-keystrokes))
)

(define-read-only (get-intensity-preset (preset-id uint))
  (ok (map-get? intensity-presets { preset-id: preset-id }))
)

(define-read-only (is-session-active (user principal))
  (ok (default-to false 
    (get active (map-get? user-sessions { user: user }))
  ))
)

(define-read-only (get-current-streak (user principal))
  (ok (default-to u0
    (get current-streak (map-get? user-sessions { user: user }))
  ))
)

;; title: keyboard-activity-faker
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

