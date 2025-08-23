;; Vault Strategy Manager Contract
;; Create automated yield optimization strategies

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-funds (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-strategy-not-found (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var total-vault-value uint u0)
(define-data-var strategy-counter uint u0)

;; Data Maps
(define-map vault-deposits principal uint)
(define-map strategy-allocations uint {
    strategy-name: (string-ascii 50),
    allocation-percentage: uint,
    target-yield: uint,
    risk-level: uint,
    total-allocated: uint,
    created-at: uint
})
(define-map user-strategies principal (list 10 uint))

;; Function 1: Deploy Strategy - Allows users to create and deploy yield optimization strategies
(define-public (deploy-strategy 
    (strategy-name (string-ascii 50))
    (allocation-percentage uint)
    (target-yield uint)
    (risk-level uint)
    (initial-deposit uint))
  (let (
    (strategy-id (+ (var-get strategy-counter) u1))
    (current-deposit (default-to u0 (map-get? vault-deposits tx-sender)))
  )
    ;; Validation checks
    (asserts! (> initial-deposit u0) err-invalid-amount)
    (asserts! (<= allocation-percentage u100) err-invalid-amount)
    (asserts! (<= risk-level u10) err-invalid-amount)
    (asserts! (>= (stx-get-balance tx-sender) initial-deposit) err-insufficient-funds)
    
    ;; Transfer STX to contract vault
    (try! (stx-transfer? initial-deposit tx-sender (as-contract tx-sender)))
    
    ;; Create strategy record
    (map-set strategy-allocations strategy-id {
        strategy-name: strategy-name,
        allocation-percentage: allocation-percentage,
        target-yield: target-yield,
        risk-level: risk-level,
        total-allocated: initial-deposit,
        created-at: stacks-block-height
    })
    
    ;; Update user's vault deposit
    (map-set vault-deposits tx-sender (+ current-deposit initial-deposit))
    
    ;; Add strategy to user's strategy list
    (let ((current-strategies (default-to (list) (map-get? user-strategies tx-sender))))
      (map-set user-strategies tx-sender (unwrap! (as-max-len? (append current-strategies strategy-id) u10) err-invalid-amount))
    )
    
    ;; Update counters
    (var-set strategy-counter strategy-id)
    (var-set total-vault-value (+ (var-get total-vault-value) initial-deposit))
    
    (ok {strategy-id: strategy-id, allocated-amount: initial-deposit})
  )
)

;; Function 2: Optimize Yield - Automatically rebalances strategies based on performance metrics
(define-public (optimize-yield (strategy-id uint) (new-allocation-percentage uint))
  (let (
    (strategy (unwrap! (map-get? strategy-allocations strategy-id) err-strategy-not-found))
    (user-deposit (default-to u0 (map-get? vault-deposits tx-sender)))
    (current-allocation (get total-allocated strategy))
  )
    ;; Validation checks
    (asserts! (<= new-allocation-percentage u100) err-invalid-amount)
    (asserts! (> user-deposit u0) err-insufficient-funds)
    
    ;; Calculate new allocation amount
    (let (
      (new-allocation-amount (/ (* user-deposit new-allocation-percentage) u100))
      (allocation-diff (if (> new-allocation-amount current-allocation)
                          (- new-allocation-amount current-allocation)
                          (- current-allocation new-allocation-amount)))
    )
      
      ;; Rebalance strategy allocation
      (if (> new-allocation-amount current-allocation)
        ;; Increase allocation
        (begin
          (asserts! (>= (stx-get-balance tx-sender) allocation-diff) err-insufficient-funds)
          (try! (stx-transfer? allocation-diff tx-sender (as-contract tx-sender)))
          (map-set vault-deposits tx-sender (+ user-deposit allocation-diff))
          (var-set total-vault-value (+ (var-get total-vault-value) allocation-diff))
        )
        ;; Decrease allocation
        (begin
          (try! (as-contract (stx-transfer? allocation-diff tx-sender tx-sender)))
          (map-set vault-deposits tx-sender (- user-deposit allocation-diff))
          (var-set total-vault-value (- (var-get total-vault-value) allocation-diff))
        )
      )
      
      ;; Update strategy with new allocation
      (map-set strategy-allocations strategy-id (merge strategy {
          allocation-percentage: new-allocation-percentage,
          total-allocated: new-allocation-amount
      }))
      
      (ok {
          strategy-id: strategy-id,
          old-allocation: current-allocation,
          new-allocation: new-allocation-amount,
          rebalance-amount: allocation-diff
      })
    )
  )
)

;; Read-only functions for getting strategy and vault information
(define-read-only (get-strategy (strategy-id uint))
  (map-get? strategy-allocations strategy-id)
)

(define-read-only (get-user-vault-balance (user principal))
  (default-to u0 (map-get? vault-deposits user))
)

(define-read-only (get-user-strategies (user principal))
  (default-to (list) (map-get? user-strategies user))
)

(define-read-only (get-total-vault-value)
  (var-get total-vault-value)
)

(define-read-only (get-strategy-count)
  (var-get strategy-counter)
)