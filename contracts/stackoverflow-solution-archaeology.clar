;; title: stackoverflow-solution-archaeology
;; version: 1.0.0
;; summary: Tracks StackOverflow solution tabs lifecycle from opening to forgetting the original problem
;; description: A smart contract that monitors and analyzes browser tabs containing StackOverflow
;;              solutions, tracking how long they remain open and calculating solution decay metrics.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-tab-closed (err u105))

;; Decay thresholds (in blocks)
(define-constant decay-threshold-low u144)      ;; ~1 day
(define-constant decay-threshold-medium u1008)  ;; ~1 week  
(define-constant decay-threshold-high u4320)    ;; ~1 month
(define-constant decay-threshold-critical u34560) ;; ~8 months

;; Data Variables
(define-data-var total-tabs-tracked uint u0)
(define-data-var total-tabs-resolved uint u0)
(define-data-var total-tabs-forgotten uint u0)

;; Data Maps

;; Main tab tracking map
(define-map stackoverflow-tabs
  { tab-id: uint }
  {
    owner: principal,
    url: (string-ascii 256),
    problem-context: (string-utf8 500),
    opened-at-block: uint,
    closed-at-block: (optional uint),
    is-resolved: bool,
    tags: (list 5 (string-ascii 50)),
    solution-helpful: (optional bool)
  }
)

;; User statistics tracking
(define-map user-stats
  { user: principal }
  {
    total-tabs: uint,
    resolved-tabs: uint,
    forgotten-tabs: uint,
    average-tab-age: uint,
    longest-open-tab: uint
  }
)

;; Tab counter per user
(define-map user-tab-counter
  { user: principal }
  { counter: uint }
)

;; Decay metrics per tab
(define-map tab-decay-metrics
  { tab-id: uint }
  {
    decay-level: (string-ascii 20),
    blocks-open: uint,
    recommendation: (string-utf8 200)
  }
)

;; Public Functions

;; Register a new StackOverflow tab
(define-public (register-stackoverflow-tab 
    (url (string-ascii 256))
    (problem-context (string-utf8 500))
    (tags (list 5 (string-ascii 50))))
  (let
    (
      (tab-id (+ (var-get total-tabs-tracked) u1))
      (user-counter (default-to u0 (get counter (map-get? user-tab-counter { user: tx-sender }))))
    )
    ;; Validate input
    (asserts! (> (len url) u0) err-invalid-input)
    (asserts! (> (len problem-context) u0) err-invalid-input)
    
    ;; Store tab information
    (map-set stackoverflow-tabs
      { tab-id: tab-id }
      {
        owner: tx-sender,
        url: url,
        problem-context: problem-context,
        opened-at-block: stacks-block-height,
        closed-at-block: none,
        is-resolved: false,
        tags: tags,
        solution-helpful: none
      }
    )
    
    ;; Update counters
    (var-set total-tabs-tracked tab-id)
    (map-set user-tab-counter
      { user: tx-sender }
      { counter: (+ user-counter u1) }
    )
    
    ;; Update user stats
    (update-user-stats-on-open tx-sender)
    
    (ok tab-id)
  )
)

;; Close a tab and mark as resolved
(define-public (close-tab-resolved (tab-id uint) (was-helpful bool))
  (let
    (
      (tab (unwrap! (map-get? stackoverflow-tabs { tab-id: tab-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner tab) tx-sender) err-unauthorized)
    ;; Verify tab is still open
    (asserts! (is-none (get closed-at-block tab)) err-tab-closed)
    
    ;; Update tab status
    (map-set stackoverflow-tabs
      { tab-id: tab-id }
      (merge tab {
        closed-at-block: (some stacks-block-height),
        is-resolved: true,
        solution-helpful: (some was-helpful)
      })
    )
    
    ;; Update global counter
    (var-set total-tabs-resolved (+ (var-get total-tabs-resolved) u1))
    
    ;; Update user stats
    (update-user-stats-on-resolve tx-sender)
    
    (ok true)
  )
)

;; Close a tab without resolution (forgotten problem)
(define-public (close-tab-forgotten (tab-id uint))
  (let
    (
      (tab (unwrap! (map-get? stackoverflow-tabs { tab-id: tab-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner tab) tx-sender) err-unauthorized)
    ;; Verify tab is still open
    (asserts! (is-none (get closed-at-block tab)) err-tab-closed)
    
    ;; Update tab status
    (map-set stackoverflow-tabs
      { tab-id: tab-id }
      (merge tab {
        closed-at-block: (some stacks-block-height),
        is-resolved: false,
        solution-helpful: none
      })
    )
    
    ;; Update global counter
    (var-set total-tabs-forgotten (+ (var-get total-tabs-forgotten) u1))
    
    ;; Update user stats
    (update-user-stats-on-forget tx-sender)
    
    (ok true)
  )
)

;; Calculate and store decay metrics for a tab
(define-public (calculate-decay-metrics (tab-id uint))
  (let
    (
      (tab (unwrap! (map-get? stackoverflow-tabs { tab-id: tab-id }) err-not-found))
      (blocks-open (- stacks-block-height (get opened-at-block tab)))
      (decay-info (determine-decay-level blocks-open))
    )
    ;; Verify tab is still open
    (asserts! (is-none (get closed-at-block tab)) err-tab-closed)
    
    ;; Store decay metrics
    (map-set tab-decay-metrics
      { tab-id: tab-id }
      {
        decay-level: (get level decay-info),
        blocks-open: blocks-open,
        recommendation: (get recommendation decay-info)
      }
    )
    
    (ok decay-info)
  )
)

;; Read-Only Functions

;; Get tab details
(define-read-only (get-tab-info (tab-id uint))
  (ok (map-get? stackoverflow-tabs { tab-id: tab-id }))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

;; Get decay metrics for a tab
(define-read-only (get-decay-metrics (tab-id uint))
  (ok (map-get? tab-decay-metrics { tab-id: tab-id }))
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-tabs: (var-get total-tabs-tracked),
    resolved-tabs: (var-get total-tabs-resolved),
    forgotten-tabs: (var-get total-tabs-forgotten)
  })
)

;; Calculate current age of a tab in blocks
(define-read-only (get-tab-age (tab-id uint))
  (match (map-get? stackoverflow-tabs { tab-id: tab-id })
    tab (let
      (
        (end-block (default-to stacks-block-height (get closed-at-block tab)))
      )
      (ok (- end-block (get opened-at-block tab)))
    )
    err-not-found
  )
)

;; Check if user owns a tab
(define-read-only (is-tab-owner (tab-id uint) (user principal))
  (match (map-get? stackoverflow-tabs { tab-id: tab-id })
    tab (ok (is-eq (get owner tab) user))
    err-not-found
  )
)

;; Get user's tab count
(define-read-only (get-user-tab-count (user principal))
  (ok (default-to u0 (get counter (map-get? user-tab-counter { user: user }))))
)

;; Private Functions

;; Update user stats when opening a tab
(define-private (update-user-stats-on-open (user principal))
  (let
    (
      (current-stats (default-to 
        { total-tabs: u0, resolved-tabs: u0, forgotten-tabs: u0, average-tab-age: u0, longest-open-tab: u0 }
        (map-get? user-stats { user: user })
      ))
    )
    (map-set user-stats
      { user: user }
      (merge current-stats { total-tabs: (+ (get total-tabs current-stats) u1) })
    )
  )
)

;; Update user stats when resolving a tab
(define-private (update-user-stats-on-resolve (user principal))
  (let
    (
      (current-stats (unwrap-panic (map-get? user-stats { user: user })))
    )
    (map-set user-stats
      { user: user }
      (merge current-stats { resolved-tabs: (+ (get resolved-tabs current-stats) u1) })
    )
  )
)

;; Update user stats when forgetting a tab
(define-private (update-user-stats-on-forget (user principal))
  (let
    (
      (current-stats (unwrap-panic (map-get? user-stats { user: user })))
    )
    (map-set user-stats
      { user: user }
      (merge current-stats { forgotten-tabs: (+ (get forgotten-tabs current-stats) u1) })
    )
  )
)

;; Determine decay level based on blocks open
(define-private (determine-decay-level (blocks-open uint))
  (if (< blocks-open decay-threshold-low)
    { 
      level: "fresh",
      recommendation: u"Tab is still fresh, solution likely still relevant"
    }
    (if (< blocks-open decay-threshold-medium)
      {
        level: "aging",
        recommendation: u"Tab is aging, consider resolving or closing soon"
      }
      (if (< blocks-open decay-threshold-high)
        {
          level: "stale",
          recommendation: u"Tab is stale, problem context may be lost"
        }
        (if (< blocks-open decay-threshold-critical)
          {
            level: "decayed",
            recommendation: u"Tab has decayed, original problem likely forgotten"
          }
          {
            level: "archaeological",
            recommendation: u"Tab is archaeological artifact, close immediately"
          }
        )
      )
    )
  )
)

