;; title: article-hoarding-guilt-metrics
;; version: 1.0.0
;; summary: Calculates emotional and practical weight of 'Read Later' articles accumulation
;; description: A smart contract that tracks Read Later articles, monitors their age,
;;              calculates guilt accumulation metrics, and provides insights into reading procrastination patterns.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-article-read (err u205))

;; Guilt weight factors (in blocks)
(define-constant guilt-factor-fresh u0)        ;; 0 guilt for fresh articles
(define-constant guilt-factor-recent u1)       ;; 1 guilt per day (144 blocks)
(define-constant guilt-factor-old u3)          ;; 3x guilt for old articles
(define-constant guilt-factor-ancient u5)      ;; 5x guilt for ancient articles

;; Age thresholds (in blocks)
(define-constant age-threshold-fresh u1008)     ;; ~1 week
(define-constant age-threshold-old u4320)       ;; ~1 month
(define-constant age-threshold-ancient u17280)  ;; ~4 months

;; Guilt severity thresholds
(define-constant guilt-threshold-low u50)
(define-constant guilt-threshold-medium u200)
(define-constant guilt-threshold-high u500)
(define-constant guilt-threshold-critical u1000)

;; Data Variables
(define-data-var total-articles-tracked uint u0)
(define-data-var total-articles-read uint u0)
(define-data-var total-articles-abandoned uint u0)
(define-data-var global-guilt-score uint u0)

;; Data Maps

;; Main article tracking map
(define-map read-later-articles
  { article-id: uint }
  {
    owner: principal,
    title: (string-utf8 200),
    url: (string-ascii 256),
    category: (string-ascii 50),
    added-at-block: uint,
    read-at-block: (optional uint),
    is-read: bool,
    priority: (string-ascii 20),
    tags: (list 5 (string-ascii 30))
  }
)

;; User guilt profile
(define-map user-guilt-profile
  { user: principal }
  {
    total-articles: uint,
    articles-read: uint,
    articles-unread: uint,
    current-guilt-score: uint,
    highest-guilt-score: uint,
    total-reading-time: uint
  }
)

;; Article counter per user
(define-map user-article-counter
  { user: principal }
  { counter: uint }
)

;; Guilt metrics per article
(define-map article-guilt-metrics
  { article-id: uint }
  {
    guilt-score: uint,
    age-blocks: uint,
    guilt-category: (string-ascii 20),
    psychological-weight: (string-utf8 150)
  }
)

;; Category statistics
(define-map category-stats
  { category: (string-ascii 50) }
  {
    total-articles: uint,
    articles-read: uint,
    average-guilt: uint
  }
)

;; Public Functions

;; Add a new article to Read Later list
(define-public (add-article
    (title (string-utf8 200))
    (url (string-ascii 256))
    (category (string-ascii 50))
    (priority (string-ascii 20))
    (tags (list 5 (string-ascii 30))))
  (let
    (
      (article-id (+ (var-get total-articles-tracked) u1))
      (user-counter (default-to u0 (get counter (map-get? user-article-counter { user: tx-sender }))))
    )
    ;; Validate input
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> (len url) u0) err-invalid-input)
    
    ;; Store article information
    (map-set read-later-articles
      { article-id: article-id }
      {
        owner: tx-sender,
        title: title,
        url: url,
        category: category,
        added-at-block: stacks-block-height,
        read-at-block: none,
        is-read: false,
        priority: priority,
        tags: tags
      }
    )
    
    ;; Update counters
    (var-set total-articles-tracked article-id)
    (map-set user-article-counter
      { user: tx-sender }
      { counter: (+ user-counter u1) }
    )
    
    ;; Update user guilt profile
    (update-user-profile-on-add tx-sender)
    
    ;; Update category stats
    (update-category-stats-on-add category)
    
    (ok article-id)
  )
)

;; Mark article as read
(define-public (mark-article-read (article-id uint))
  (let
    (
      (article (unwrap! (map-get? read-later-articles { article-id: article-id }) err-not-found))
      (time-to-read (- stacks-block-height (get added-at-block article)))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner article) tx-sender) err-unauthorized)
    ;; Verify article not already read
    (asserts! (not (get is-read article)) err-article-read)
    
    ;; Update article status
    (map-set read-later-articles
      { article-id: article-id }
      (merge article {
        read-at-block: (some stacks-block-height),
        is-read: true
      })
    )
    
    ;; Update global counter
    (var-set total-articles-read (+ (var-get total-articles-read) u1))
    
    ;; Update user guilt profile
    (update-user-profile-on-read tx-sender time-to-read)
    
    ;; Update category stats
    (update-category-stats-on-read (get category article))
    
    (ok time-to-read)
  )
)

;; Remove article (abandon without reading)
(define-public (abandon-article (article-id uint))
  (let
    (
      (article (unwrap! (map-get? read-later-articles { article-id: article-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner article) tx-sender) err-unauthorized)
    ;; Verify article not already read
    (asserts! (not (get is-read article)) err-article-read)
    
    ;; Mark as abandoned (we keep the record)
    (map-set read-later-articles
      { article-id: article-id }
      (merge article {
        read-at-block: (some stacks-block-height),
        is-read: false
      })
    )
    
    ;; Update global counter
    (var-set total-articles-abandoned (+ (var-get total-articles-abandoned) u1))
    
    ;; Update user guilt profile
    (update-user-profile-on-abandon tx-sender)
    
    (ok true)
  )
)

;; Calculate guilt metrics for an article
(define-public (calculate-article-guilt (article-id uint))
  (let
    (
      (article (unwrap! (map-get? read-later-articles { article-id: article-id }) err-not-found))
      (age-blocks (- stacks-block-height (get added-at-block article)))
      (guilt-calc (calculate-guilt-score age-blocks))
    )
    ;; Verify article is unread
    (asserts! (not (get is-read article)) err-article-read)
    
    ;; Store guilt metrics
    (map-set article-guilt-metrics
      { article-id: article-id }
      {
        guilt-score: (get score guilt-calc),
        age-blocks: age-blocks,
        guilt-category: (get category guilt-calc),
        psychological-weight: (get weight guilt-calc)
      }
    )
    
    (ok guilt-calc)
  )
)

;; Calculate aggregate guilt for user
(define-public (calculate-user-guilt (user principal))
  (let
    (
      (profile (unwrap! (map-get? user-guilt-profile { user: user }) err-not-found))
      (total-guilt (calculate-total-user-guilt user))
    )
    ;; Update user profile with current guilt
    (map-set user-guilt-profile
      { user: user }
      (merge profile {
        current-guilt-score: total-guilt,
        highest-guilt-score: (if (> total-guilt (get highest-guilt-score profile))
          total-guilt
          (get highest-guilt-score profile)
        )
      })
    )
    
    (ok total-guilt)
  )
)

;; Read-Only Functions

;; Get article details
(define-read-only (get-article-info (article-id uint))
  (ok (map-get? read-later-articles { article-id: article-id }))
)

;; Get user guilt profile
(define-read-only (get-user-profile (user principal))
  (ok (map-get? user-guilt-profile { user: user }))
)

;; Get article guilt metrics
(define-read-only (get-article-guilt-metrics (article-id uint))
  (ok (map-get? article-guilt-metrics { article-id: article-id }))
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-articles: (var-get total-articles-tracked),
    articles-read: (var-get total-articles-read),
    articles-abandoned: (var-get total-articles-abandoned),
    global-guilt: (var-get global-guilt-score)
  })
)

;; Get category statistics
(define-read-only (get-category-stats (category (string-ascii 50)))
  (ok (map-get? category-stats { category: category }))
)

;; Calculate article age in blocks
(define-read-only (get-article-age (article-id uint))
  (match (map-get? read-later-articles { article-id: article-id })
    article (let
      (
        (end-block (default-to stacks-block-height (get read-at-block article)))
      )
      (ok (- end-block (get added-at-block article)))
    )
    err-not-found
  )
)

;; Get user's unread article count
(define-read-only (get-user-unread-count (user principal))
  (match (map-get? user-guilt-profile { user: user })
    profile (ok (get articles-unread profile))
    (ok u0)
  )
)

;; Check reading procrastination level
(define-read-only (get-procrastination-level (user principal))
  (match (map-get? user-guilt-profile { user: user })
    profile (let
      (
        (guilt (get current-guilt-score profile))
      )
      (ok (determine-procrastination-level guilt))
    )
    (ok "none")
  )
)

;; Private Functions

;; Update user profile when adding article
(define-private (update-user-profile-on-add (user principal))
  (let
    (
      (current-profile (default-to
        { total-articles: u0, articles-read: u0, articles-unread: u0, current-guilt-score: u0, highest-guilt-score: u0, total-reading-time: u0 }
        (map-get? user-guilt-profile { user: user })
      ))
    )
    (map-set user-guilt-profile
      { user: user }
      (merge current-profile {
        total-articles: (+ (get total-articles current-profile) u1),
        articles-unread: (+ (get articles-unread current-profile) u1)
      })
    )
  )
)

;; Update user profile when reading article
(define-private (update-user-profile-on-read (user principal) (time-to-read uint))
  (let
    (
      (current-profile (unwrap-panic (map-get? user-guilt-profile { user: user })))
    )
    (map-set user-guilt-profile
      { user: user }
      (merge current-profile {
        articles-read: (+ (get articles-read current-profile) u1),
        articles-unread: (if (> (get articles-unread current-profile) u0)
          (- (get articles-unread current-profile) u1)
          u0
        ),
        total-reading-time: (+ (get total-reading-time current-profile) time-to-read)
      })
    )
  )
)

;; Update user profile when abandoning article
(define-private (update-user-profile-on-abandon (user principal))
  (let
    (
      (current-profile (unwrap-panic (map-get? user-guilt-profile { user: user })))
    )
    (map-set user-guilt-profile
      { user: user }
      (merge current-profile {
        articles-unread: (if (> (get articles-unread current-profile) u0)
          (- (get articles-unread current-profile) u1)
          u0
        )
      })
    )
  )
)

;; Update category statistics on add
(define-private (update-category-stats-on-add (category (string-ascii 50)))
  (let
    (
      (current-stats (default-to
        { total-articles: u0, articles-read: u0, average-guilt: u0 }
        (map-get? category-stats { category: category })
      ))
    )
    (map-set category-stats
      { category: category }
      (merge current-stats {
        total-articles: (+ (get total-articles current-stats) u1)
      })
    )
  )
)

;; Update category statistics on read
(define-private (update-category-stats-on-read (category (string-ascii 50)))
  (let
    (
      (current-stats (unwrap-panic (map-get? category-stats { category: category })))
    )
    (map-set category-stats
      { category: category }
      (merge current-stats {
        articles-read: (+ (get articles-read current-stats) u1)
      })
    )
  )
)

;; Calculate guilt score based on article age
(define-private (calculate-guilt-score (age-blocks uint))
  (if (< age-blocks age-threshold-fresh)
    {
      score: (* age-blocks guilt-factor-fresh),
      category: "guilt-free",
      weight: u"Fresh article, no guilt yet - read when you're ready"
    }
    (if (< age-blocks age-threshold-old)
      {
        score: (* (/ age-blocks u144) guilt-factor-recent),
        category: "light-guilt",
        weight: u"Article is accumulating dust - consider reading soon"
      }
      (if (< age-blocks age-threshold-ancient)
        {
          score: (* (/ age-blocks u144) guilt-factor-old),
          category: "moderate-guilt",
          weight: u"Significant guilt weight - this article has been waiting a while"
        }
        {
          score: (* (/ age-blocks u144) guilt-factor-ancient),
          category: "heavy-guilt",
          weight: u"Maximum guilt achieved - read or abandon to reduce psychological burden"
        }
      )
    )
  )
)

;; Calculate total guilt for user (simplified calculation)
(define-private (calculate-total-user-guilt (user principal))
  (match (map-get? user-guilt-profile { user: user })
    profile (* (get articles-unread profile) u10)
    u0
  )
)

;; Determine procrastination level
(define-private (determine-procrastination-level (guilt-score uint))
  (if (< guilt-score guilt-threshold-low)
    "minimal"
    (if (< guilt-score guilt-threshold-medium)
      "moderate"
      (if (< guilt-score guilt-threshold-high)
        "concerning"
        "critical"
      )
    )
  )
)

