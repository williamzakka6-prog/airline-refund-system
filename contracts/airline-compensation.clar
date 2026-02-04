;; Airline Refund & Overbooking Compensation System
;; A smart contract for automated flight delay, cancellation, and overbooking compensation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-already-claimed (err u105))
(define-constant err-not-registered (err u106))
(define-constant err-invalid-delay (err u107))
(define-constant err-flight-not-cancelled (err u108))
(define-constant err-flight-not-delayed (err u109))
(define-constant err-pool-empty (err u110))
(define-constant err-transfer-failed (err u111))
(define-constant err-claim-record-failed (err u112))

;; Flight status constants
(define-constant status-scheduled u1)
(define-constant status-delayed u2)
(define-constant status-cancelled u3)
(define-constant status-departed u4)
(define-constant status-arrived u5)

;; Compensation percentage tiers (in basis points, 10000 = 100%)
(define-constant delay-tier-1 u2500)  ;; 25% for 1-2 hour delay
(define-constant delay-tier-2 u5000)  ;; 50% for 2-4 hour delay
(define-constant delay-tier-3 u7500)  ;; 75% for 4-6 hour delay
(define-constant delay-tier-4 u10000) ;; 100% for 6+ hour delay
(define-constant cancellation-rate u10000) ;; 100% for cancellation
(define-constant overbooking-rate u15000) ;; 150% for overbooking

;; Data Variables
(define-data-var total-flights-registered uint u0)
(define-data-var total-compensation-paid uint u0)
(define-data-var total-claims-processed uint u0)

;; Data Maps
(define-map flights
  { flight-id: (string-ascii 20) }
  {
    operator: principal,
    scheduled-departure: uint,
    scheduled-arrival: uint,
    actual-departure: (optional uint),
    actual-arrival: (optional uint),
    status: uint,
    passenger-capacity: uint,
    total-passengers: uint,
    overbooking-limit: uint
  }
)

(define-map compensation-pools
  { flight-id: (string-ascii 20) }
  { balance: uint }
)

(define-map passengers
  { flight-id: (string-ascii 20), passenger: principal }
  {
    ticket-price: uint,
    registered-at: uint,
    delay-claimed: bool,
    cancellation-claimed: bool,
    overbooking-claimed: bool
  }
)

(define-map claim-history
  { flight-id: (string-ascii 20), passenger: principal, claim-id: uint }
  {
    claim-type: (string-ascii 20),
    amount: uint,
    claimed-at: uint,
    status: (string-ascii 10)
  }
)

(define-map passenger-claim-counter
  { flight-id: (string-ascii 20), passenger: principal }
  { count: uint }
)

;; Private Functions
(define-private (calculate-delay-compensation (ticket-price uint) (delay-minutes uint))
  (let
    (
      (delay-hours (/ delay-minutes u60))
      (compensation-rate
        (if (>= delay-hours u6)
          delay-tier-4
          (if (>= delay-hours u4)
            delay-tier-3
            (if (>= delay-hours u2)
              delay-tier-2
              (if (>= delay-hours u1)
                delay-tier-1
                u0
              )
            )
          )
        )
      )
    )
    (/ (* ticket-price compensation-rate) u10000)
  )
)

(define-private (record-claim (flight-id (string-ascii 20)) (passenger principal) (claim-type (string-ascii 20)) (amount uint))
  (begin
    (let
      (
        (current-count (default-to { count: u0 } (map-get? passenger-claim-counter { flight-id: flight-id, passenger: passenger })))
        (claim-id (get count current-count))
        (current-block stacks-block-height)
      )
      (map-set claim-history
        { flight-id: flight-id, passenger: passenger, claim-id: claim-id }
        {
          claim-type: claim-type,
          amount: amount,
          claimed-at: current-block,
          status: "approved"
        }
      )
      (map-set passenger-claim-counter
        { flight-id: flight-id, passenger: passenger }
        { count: (+ claim-id u1) }
      )
      (var-set total-claims-processed (+ (var-get total-claims-processed) u1))
      (var-set total-compensation-paid (+ (var-get total-compensation-paid) amount))
      true
    )
  )
)

;; Public Functions

;; Register a new flight
(define-public (register-flight 
    (flight-id (string-ascii 20))
    (scheduled-departure uint)
    (scheduled-arrival uint)
    (passenger-capacity uint)
    (overbooking-limit uint)
  )
  (begin
    (asserts! (is-none (map-get? flights { flight-id: flight-id })) err-already-exists)
    (map-set flights
      { flight-id: flight-id }
      {
        operator: tx-sender,
        scheduled-departure: scheduled-departure,
        scheduled-arrival: scheduled-arrival,
        actual-departure: none,
        actual-arrival: none,
        status: status-scheduled,
        passenger-capacity: passenger-capacity,
        total-passengers: u0,
        overbooking-limit: overbooking-limit
      }
    )
    (map-set compensation-pools
      { flight-id: flight-id }
      { balance: u0 }
    )
    (var-set total-flights-registered (+ (var-get total-flights-registered) u1))
    (ok true)
  )
)

;; Update flight status
(define-public (update-flight-status
    (flight-id (string-ascii 20))
    (new-status uint)
    (actual-departure (optional uint))
    (actual-arrival (optional uint))
  )
  (let
    (
      (flight (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get operator flight)) err-owner-only)
    (map-set flights
      { flight-id: flight-id }
      (merge flight {
        status: new-status,
        actual-departure: actual-departure,
        actual-arrival: actual-arrival
      })
    )
    (ok true)
  )
)

;; Deposit compensation pool for a flight
(define-public (deposit-compensation-pool (flight-id (string-ascii 20)) (amount uint))
  (let
    (
      (flight (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
      (pool (unwrap! (map-get? compensation-pools { flight-id: flight-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get operator flight)) err-owner-only)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set compensation-pools
      { flight-id: flight-id }
      { balance: (+ (get balance pool) amount) }
    )
    (ok true)
  )
)

;; Withdraw from compensation pool
(define-public (withdraw-pool (flight-id (string-ascii 20)) (amount uint))
  (let
    (
      (flight (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
      (pool (unwrap! (map-get? compensation-pools { flight-id: flight-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get operator flight)) err-owner-only)
    (asserts! (>= (get balance pool) amount) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender (get operator flight))))
    (map-set compensation-pools
      { flight-id: flight-id }
      { balance: (- (get balance pool) amount) }
    )
    (ok true)
  )
)

;; Register passenger for a flight
(define-public (register-passenger (flight-id (string-ascii 20)) (ticket-price uint))
  (let
    (
      (flight (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-none (map-get? passengers { flight-id: flight-id, passenger: tx-sender })) err-already-exists)
    (map-set passengers
      { flight-id: flight-id, passenger: tx-sender }
      {
        ticket-price: ticket-price,
        registered-at: current-block,
        delay-claimed: false,
        cancellation-claimed: false,
        overbooking-claimed: false
      }
    )
    (map-set flights
      { flight-id: flight-id }
      (merge flight { total-passengers: (+ (get total-passengers flight) u1) })
    )
    (ok true)
  )
)

;; Claim delay compensation
(define-public (claim-delay-refund (flight-id (string-ascii 20)) (delay-minutes uint))
  (let
    (
      (flight (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
      (passenger-data (unwrap! (map-get? passengers { flight-id: flight-id, passenger: tx-sender }) err-not-registered))
      (pool (unwrap! (map-get? compensation-pools { flight-id: flight-id }) err-not-found))
      (compensation (calculate-delay-compensation (get ticket-price passenger-data) delay-minutes))
    )
    (asserts! (is-eq (get status flight) status-delayed) err-flight-not-delayed)
    (asserts! (not (get delay-claimed passenger-data)) err-already-claimed)
    (asserts! (>= delay-minutes u60) err-invalid-delay)
    (asserts! (> (get balance pool) u0) err-pool-empty)
    (asserts! (>= (get balance pool) compensation) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? compensation tx-sender tx-sender)))
    
    (map-set passengers
      { flight-id: flight-id, passenger: tx-sender }
      (merge passenger-data { delay-claimed: true })
    )
    (map-set compensation-pools
      { flight-id: flight-id }
      { balance: (- (get balance pool) compensation) }
    )
    (record-claim flight-id tx-sender "delay" compensation)
    (ok compensation)
  )
)

;; Claim cancellation refund
(define-public (claim-cancellation-refund (flight-id (string-ascii 20)))
  (let
    (
      (flight (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
      (passenger-data (unwrap! (map-get? passengers { flight-id: flight-id, passenger: tx-sender }) err-not-registered))
      (pool (unwrap! (map-get? compensation-pools { flight-id: flight-id }) err-not-found))
      (compensation (/ (* (get ticket-price passenger-data) cancellation-rate) u10000))
    )
    (asserts! (is-eq (get status flight) status-cancelled) err-flight-not-cancelled)
    (asserts! (not (get cancellation-claimed passenger-data)) err-already-claimed)
    (asserts! (> (get balance pool) u0) err-pool-empty)
    (asserts! (>= (get balance pool) compensation) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? compensation tx-sender tx-sender)))
    
    (map-set passengers
      { flight-id: flight-id, passenger: tx-sender }
      (merge passenger-data { cancellation-claimed: true })
    )
    (map-set compensation-pools
      { flight-id: flight-id }
      { balance: (- (get balance pool) compensation) }
    )
    (record-claim flight-id tx-sender "cancellation" compensation)
    (ok compensation)
  )
)

;; Claim overbooking compensation
(define-public (claim-overbooking-compensation (flight-id (string-ascii 20)))
  (let
    (
      (flight (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
      (passenger-data (unwrap! (map-get? passengers { flight-id: flight-id, passenger: tx-sender }) err-not-registered))
      (pool (unwrap! (map-get? compensation-pools { flight-id: flight-id }) err-not-found))
      (compensation (/ (* (get ticket-price passenger-data) overbooking-rate) u10000))
    )
    (asserts! (> (get total-passengers flight) (get passenger-capacity flight)) err-invalid-status)
    (asserts! (not (get overbooking-claimed passenger-data)) err-already-claimed)
    (asserts! (> (get balance pool) u0) err-pool-empty)
    (asserts! (>= (get balance pool) compensation) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? compensation tx-sender tx-sender)))
    
    (map-set passengers
      { flight-id: flight-id, passenger: tx-sender }
      (merge passenger-data { overbooking-claimed: true })
    )
    (map-set compensation-pools
      { flight-id: flight-id }
      { balance: (- (get balance pool) compensation) }
    )
    (record-claim flight-id tx-sender "overbooking" compensation)
    (ok compensation)
  )
)

;; Read-only functions

(define-read-only (get-flight-details (flight-id (string-ascii 20)))
  (ok (unwrap! (map-get? flights { flight-id: flight-id }) err-not-found))
)

(define-read-only (get-passenger-info (flight-id (string-ascii 20)) (passenger principal))
  (ok (unwrap! (map-get? passengers { flight-id: flight-id, passenger: passenger }) err-not-found))
)

(define-read-only (get-compensation-pool (flight-id (string-ascii 20)))
  (ok (unwrap! (map-get? compensation-pools { flight-id: flight-id }) err-not-found))
)

(define-read-only (get-claim-status (flight-id (string-ascii 20)) (passenger principal) (claim-id uint))
  (ok (unwrap! (map-get? claim-history { flight-id: flight-id, passenger: passenger, claim-id: claim-id }) err-not-found))
)

(define-read-only (get-total-flights-registered)
  (ok (var-get total-flights-registered))
)

(define-read-only (get-total-compensation-paid)
  (ok (var-get total-compensation-paid))
)

(define-read-only (get-total-claims-processed)
  (ok (var-get total-claims-processed))
)

(define-read-only (calculate-potential-delay-refund (ticket-price uint) (delay-minutes uint))
  (ok (calculate-delay-compensation ticket-price delay-minutes))
)

(define-read-only (calculate-potential-cancellation-refund (ticket-price uint))
  (ok (/ (* ticket-price cancellation-rate) u10000))
)

(define-read-only (calculate-potential-overbooking-refund (ticket-price uint))
  (ok (/ (* ticket-price overbooking-rate) u10000))
)

;; title: airline-compensation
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

