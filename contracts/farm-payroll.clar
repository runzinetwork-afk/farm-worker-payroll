;; Farm Worker Payroll Smart Contract
;; Manages daily wage payments for agricultural workers with verification and transparency

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-invalid-hours (err u104))
(define-constant err-worker-inactive (err u105))
(define-constant err-already-paid (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-contract-paused (err u108))
(define-constant err-invalid-rate (err u109))
(define-constant err-invalid-date (err u110))
(define-constant err-unauthorized (err u111))

;; Maximum values for validation
(define-constant max-hours-per-day u24)
(define-constant max-rate u1000000)
(define-constant min-rate u1)

;; Data Variables
(define-data-var farm-owner principal contract-owner)
(define-data-var contract-paused bool false)
(define-data-var total-workers-count uint u0)
(define-data-var total-payments-processed uint u0)
(define-data-var total-amount-paid uint u0)
(define-data-var work-record-counter uint u0)
(define-data-var payment-record-counter uint u0)

;; Data Maps

;; Worker registry with employment details
(define-map workers
  principal
  {
    hourly-rate: uint,
    total-hours-worked: uint,
    total-amount-earned: uint,
    total-amount-paid: uint,
    pending-wages: uint,
    is-active: bool,
    registration-date: uint,
    last-work-date: uint,
    worker-id: uint
  }
)

;; Daily work records
(define-map work-records
  uint
  {
    worker: principal,
    work-date: uint,
    hours-worked: uint,
    work-type: (string-ascii 50),
    wage-amount: uint,
    is-paid: bool,
    logged-at: uint,
    notes: (string-ascii 200)
  }
)

;; Worker work record index for quick lookup
(define-map worker-work-index
  { worker: principal, date: uint }
  uint
)

;; Payment transaction records
(define-map payment-records
  uint
  {
    worker: principal,
    amount: uint,
    payment-date: uint,
    work-period-start: uint,
    work-period-end: uint,
    work-records-paid: (list 50 uint),
    processed-by: principal
  }
)

;; Worker payment history index
(define-map worker-payment-index
  { worker: principal, payment-id: uint }
  bool
)

;; Work type definitions with rate multipliers
(define-map work-types
  (string-ascii 50)
  {
    rate-multiplier: uint,
    description: (string-ascii 100),
    is-active: bool
  }
)

;; Track worker statistics
(define-map worker-stats
  principal
  {
    total-work-days: uint,
    average-hours: uint,
    last-payment-date: uint,
    total-payments-received: uint
  }
)

;; Private Functions

;; Check if caller is farm owner
(define-private (is-farm-owner)
  (is-eq tx-sender (var-get farm-owner))
)

;; Check if contract is paused
(define-private (is-contract-active)
  (not (var-get contract-paused))
)

;; Validate hours worked
(define-private (is-valid-hours (hours uint))
  (and (> hours u0) (<= hours max-hours-per-day))
)

;; Validate wage rate
(define-private (is-valid-rate (rate uint))
  (and (>= rate min-rate) (<= rate max-rate))
)

;; Calculate wage based on hours and rate
(define-private (calculate-wage (hours uint) (rate uint) (multiplier uint))
  (/ (* (* hours rate) multiplier) u100)
)

;; Update worker statistics after work logged
(define-private (update-worker-stats-work (worker principal) (hours uint))
  (let
    (
      (current-stats (default-to 
        { total-work-days: u0, average-hours: u0, last-payment-date: u0, total-payments-received: u0 }
        (map-get? worker-stats worker)
      ))
      (new-work-days (+ (get total-work-days current-stats) u1))
      (total-hours (+ (* (get average-hours current-stats) (get total-work-days current-stats)) hours))
      (new-average (/ total-hours new-work-days))
    )
    (map-set worker-stats worker
      (merge current-stats {
        total-work-days: new-work-days,
        average-hours: new-average
      })
    )
  )
)

;; Update worker statistics after payment
(define-private (update-worker-stats-payment (worker principal) (payment-height uint))
  (let
    (
      (current-stats (default-to 
        { total-work-days: u0, average-hours: u0, last-payment-date: u0, total-payments-received: u0 }
        (map-get? worker-stats worker)
      ))
    )
    (map-set worker-stats worker
      (merge current-stats {
        last-payment-date: payment-height,
        total-payments-received: (+ (get total-payments-received current-stats) u1)
      })
    )
  )
)

;; Public Functions

;; Register a new worker
(define-public (register-worker (worker principal) (hourly-rate uint))
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (is-none (map-get? workers worker)) err-already-exists)
    (asserts! (is-valid-rate hourly-rate) err-invalid-rate)
    
    (let
      (
        (new-worker-id (+ (var-get total-workers-count) u1))
      )
      (map-set workers worker {
        hourly-rate: hourly-rate,
        total-hours-worked: u0,
        total-amount-earned: u0,
        total-amount-paid: u0,
        pending-wages: u0,
        is-active: true,
        registration-date: burn-block-height,
        last-work-date: u0,
        worker-id: new-worker-id
      })
      
      (var-set total-workers-count new-worker-id)
      (ok new-worker-id)
    )
  )
)

;; Update worker hourly rate
(define-public (update-worker-rate (worker principal) (new-rate uint))
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (is-valid-rate new-rate) err-invalid-rate)
    
    (match (map-get? workers worker)
      worker-data
        (begin
          (map-set workers worker (merge worker-data { hourly-rate: new-rate }))
          (ok true)
        )
      err-not-found
    )
  )
)

;; Log a work day for a worker
(define-public (log-work-day 
  (worker principal) 
  (work-date uint) 
  (hours-worked uint) 
  (work-type (string-ascii 50))
  (notes (string-ascii 200))
)
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (is-valid-hours hours-worked) err-invalid-hours)
    (asserts! (> work-date u0) err-invalid-date)
    (asserts! (is-none (map-get? worker-work-index { worker: worker, date: work-date })) err-already-exists)
    
    (match (map-get? workers worker)
      worker-data
        (begin
          (asserts! (get is-active worker-data) err-worker-inactive)
          
          (let
            (
              (work-type-data (default-to 
                { rate-multiplier: u100, description: "", is-active: true }
                (map-get? work-types work-type)
              ))
              (wage-amount (calculate-wage hours-worked (get hourly-rate worker-data) (get rate-multiplier work-type-data)))
              (record-id (+ (var-get work-record-counter) u1))
            )
            
            ;; Create work record
            (map-set work-records record-id {
              worker: worker,
              work-date: work-date,
              hours-worked: hours-worked,
              work-type: work-type,
              wage-amount: wage-amount,
              is-paid: false,
              logged-at: burn-block-height,
              notes: notes
            })
            
            ;; Update index
            (map-set worker-work-index { worker: worker, date: work-date } record-id)
            
            ;; Update worker data
            (map-set workers worker (merge worker-data {
              total-hours-worked: (+ (get total-hours-worked worker-data) hours-worked),
              total-amount-earned: (+ (get total-amount-earned worker-data) wage-amount),
              pending-wages: (+ (get pending-wages worker-data) wage-amount),
              last-work-date: work-date
            }))
            
            ;; Update statistics
            (update-worker-stats-work worker hours-worked)
            
            (var-set work-record-counter record-id)
            (ok record-id)
          )
        )
      err-not-found
    )
  )
)

;; Process payment to worker
(define-public (process-payment 
  (worker principal) 
  (amount uint) 
  (work-records-list (list 50 uint))
  (period-start uint)
  (period-end uint)
)
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (> amount u0) err-invalid-amount)
    
    (match (map-get? workers worker)
      worker-data
        (begin
          (asserts! (get is-active worker-data) err-worker-inactive)
          (asserts! (>= (get pending-wages worker-data) amount) err-invalid-amount)
          
          (let
            (
              (payment-id (+ (var-get payment-record-counter) u1))
            )
            
            ;; Create payment record
            (map-set payment-records payment-id {
              worker: worker,
              amount: amount,
              payment-date: burn-block-height,
              work-period-start: period-start,
              work-period-end: period-end,
              work-records-paid: work-records-list,
              processed-by: tx-sender
            })
            
            ;; Update payment index
            (map-set worker-payment-index { worker: worker, payment-id: payment-id } true)
            
            ;; Update worker data
            (map-set workers worker (merge worker-data {
              total-amount-paid: (+ (get total-amount-paid worker-data) amount),
              pending-wages: (- (get pending-wages worker-data) amount)
            }))
            
            ;; Update contract totals
            (var-set total-payments-processed (+ (var-get total-payments-processed) u1))
            (var-set total-amount-paid (+ (var-get total-amount-paid) amount))
            
            ;; Update statistics
            (update-worker-stats-payment worker burn-block-height)
            
            (var-set payment-record-counter payment-id)
            (ok payment-id)
          )
        )
      err-not-found
    )
  )
)

;; Mark work records as paid
(define-public (mark-records-paid (record-ids (list 50 uint)))
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (asserts! (is-contract-active) err-contract-paused)
    (ok (map mark-single-record-paid record-ids))
  )
)

;; Helper for marking individual record as paid
(define-private (mark-single-record-paid (record-id uint))
  (match (map-get? work-records record-id)
    record-data
      (begin
        (map-set work-records record-id (merge record-data { is-paid: true }))
        true
      )
    false
  )
)

;; Add bonus payment to worker
(define-public (add-bonus (worker principal) (bonus-amount uint) (reason (string-ascii 200)))
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (> bonus-amount u0) err-invalid-amount)
    
    (match (map-get? workers worker)
      worker-data
        (begin
          (asserts! (get is-active worker-data) err-worker-inactive)
          
          (let
            (
              (record-id (+ (var-get work-record-counter) u1))
            )
            ;; Create bonus work record
            (map-set work-records record-id {
              worker: worker,
              work-date: burn-block-height,
              hours-worked: u0,
              work-type: "bonus",
              wage-amount: bonus-amount,
              is-paid: false,
              logged-at: burn-block-height,
              notes: reason
            })
            
            ;; Update worker pending wages
            (map-set workers worker (merge worker-data {
              total-amount-earned: (+ (get total-amount-earned worker-data) bonus-amount),
              pending-wages: (+ (get pending-wages worker-data) bonus-amount)
            }))
            
            (var-set work-record-counter record-id)
            (ok record-id)
          )
        )
      err-not-found
    )
  )
)

;; Deactivate a worker
(define-public (deactivate-worker (worker principal))
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    
    (match (map-get? workers worker)
      worker-data
        (begin
          (map-set workers worker (merge worker-data { is-active: false }))
          (ok true)
        )
      err-not-found
    )
  )
)

;; Reactivate a worker
(define-public (reactivate-worker (worker principal))
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    
    (match (map-get? workers worker)
      worker-data
        (begin
          (map-set workers worker (merge worker-data { is-active: true }))
          (ok true)
        )
      err-not-found
    )
  )
)

;; Define or update work type
(define-public (set-work-type 
  (work-type (string-ascii 50)) 
  (rate-multiplier uint) 
  (description (string-ascii 100))
)
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (asserts! (> rate-multiplier u0) err-invalid-rate)
    
    (map-set work-types work-type {
      rate-multiplier: rate-multiplier,
      description: description,
      is-active: true
    })
    (ok true)
  )
)

;; Set new farm owner
(define-public (set-farm-owner (new-owner principal))
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (var-set farm-owner new-owner)
    (ok true)
  )
)

;; Pause contract
(define-public (pause-contract)
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Unpause contract
(define-public (unpause-contract)
  (begin
    (asserts! (is-farm-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Read-only Functions

;; Get worker information
(define-read-only (get-worker-info (worker principal))
  (map-get? workers worker)
)

;; Get work record
(define-read-only (get-work-record (record-id uint))
  (map-get? work-records record-id)
)

;; Get work record by worker and date
(define-read-only (get-work-record-by-date (worker principal) (date uint))
  (match (map-get? worker-work-index { worker: worker, date: date })
    record-id (map-get? work-records record-id)
    none
  )
)

;; Get payment record
(define-read-only (get-payment-record (payment-id uint))
  (map-get? payment-records payment-id)
)

;; Get worker statistics
(define-read-only (get-worker-stats (worker principal))
  (map-get? worker-stats worker)
)

;; Get work type info
(define-read-only (get-work-type-info (work-type (string-ascii 50)))
  (map-get? work-types work-type)
)

;; Calculate pending wages for worker
(define-read-only (get-pending-wages (worker principal))
  (match (map-get? workers worker)
    worker-data (ok (get pending-wages worker-data))
    err-not-found
  )
)

;; Get total hours worked by worker
(define-read-only (get-total-hours (worker principal))
  (match (map-get? workers worker)
    worker-data (ok (get total-hours-worked worker-data))
    err-not-found
  )
)

;; Get total amount paid to worker
(define-read-only (get-total-paid (worker principal))
  (match (map-get? workers worker)
    worker-data (ok (get total-amount-paid worker-data))
    err-not-found
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  (ok {
    total-workers: (var-get total-workers-count),
    total-payments: (var-get total-payments-processed),
    total-paid: (var-get total-amount-paid),
    is-paused: (var-get contract-paused),
    owner: (var-get farm-owner)
  })
)

;; Check if worker is active
(define-read-only (is-worker-active (worker principal))
  (match (map-get? workers worker)
    worker-data (ok (get is-active worker-data))
    err-not-found
  )
)

;; Get current farm owner
(define-read-only (get-farm-owner)
  (ok (var-get farm-owner))
)

;; Check if contract is paused
(define-read-only (is-paused)
  (ok (var-get contract-paused))
)

;; Get work record counter
(define-read-only (get-total-work-records)
  (ok (var-get work-record-counter))
)

;; Get payment record counter
(define-read-only (get-total-payment-records)
  (ok (var-get payment-record-counter))
)

;; title: farm-payroll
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

