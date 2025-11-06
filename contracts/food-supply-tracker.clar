;; title: food-supply-tracker
;; version: 1.0.0
;; summary: Tracks food products from farm to consumer table
;; description: Records farm harvest data with certifications, logs processing and 
;;              distribution steps, manages batch recalls, and provides consumer verification

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-data (err u104))
(define-constant err-recalled (err u105))
(define-constant err-not-authorized (err u106))

;; Data Variables
(define-data-var farm-id-nonce uint u0)
(define-data-var batch-id-nonce uint u0)
(define-data-var step-id-nonce uint u0)

;; Data Maps

;; Farm registry with certification details
(define-map farms
  { farm-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    location: (string-ascii 200),
    certified-organic: bool,
    certification-id: (string-ascii 100),
    registration-block: uint,
    active: bool
  }
)

;; Harvest batches with product information
(define-map harvest-batches
  { batch-id: uint }
  {
    farm-id: uint,
    product-name: (string-ascii 100),
    quantity: uint,
    unit: (string-ascii 20),
    harvest-date: uint,
    expiry-date: uint,
    certifications: (string-ascii 200),
    batch-code: (string-ascii 50),
    recalled: bool,
    created-at: uint
  }
)

;; Processing steps in the supply chain
(define-map processing-steps
  { step-id: uint }
  {
    batch-id: uint,
    facility-name: (string-ascii 100),
    facility-location: (string-ascii 200),
    process-type: (string-ascii 50),
    temperature: int,
    duration: uint,
    operator: principal,
    timestamp: uint
  }
)

;; Distribution checkpoints
(define-map distribution-steps
  { step-id: uint }
  {
    batch-id: uint,
    checkpoint-type: (string-ascii 50),
    location: (string-ascii 200),
    handler: principal,
    condition: (string-ascii 100),
    timestamp: uint
  }
)

;; Recall records
(define-map recalls
  { batch-id: uint }
  {
    initiated-by: principal,
    reason: (string-ascii 500),
    severity: (string-ascii 20),
    initiated-at: uint,
    affected-quantity: uint,
    status: (string-ascii 20)
  }
)

;; Batch step tracking
(define-map batch-steps
  { batch-id: uint }
  { 
    processing-count: uint,
    distribution-count: uint
  }
)

;; Farm ownership mapping
(define-map farm-owners
  { owner: principal }
  { farm-ids: (list 50 uint) }
)

;; Authorization for supply chain participants
(define-map authorized-operators
  { operator: principal }
  { authorized: bool, role: (string-ascii 50) }
)

;; Public Functions

;; Register a new farm
(define-public (register-farm 
    (name (string-ascii 100))
    (location (string-ascii 200))
    (certified-organic bool)
    (certification-id (string-ascii 100)))
  (let
    (
      (new-farm-id (+ (var-get farm-id-nonce) u1))
    )
    (asserts! (> (len name) u0) err-invalid-data)
    (asserts! (> (len location) u0) err-invalid-data)
    
    (map-set farms
      { farm-id: new-farm-id }
      {
        owner: tx-sender,
        name: name,
        location: location,
        certified-organic: certified-organic,
        certification-id: certification-id,
        registration-block: stacks-block-height,
        active: true
      }
    )
    
    (var-set farm-id-nonce new-farm-id)
    (ok new-farm-id)
  )
)

;; Record a harvest batch
(define-public (record-harvest
    (farm-id uint)
    (product-name (string-ascii 100))
    (quantity uint)
    (unit (string-ascii 20))
    (harvest-date uint)
    (expiry-date uint)
    (certifications (string-ascii 200))
    (batch-code (string-ascii 50)))
  (let
    (
      (new-batch-id (+ (var-get batch-id-nonce) u1))
      (farm-data (unwrap! (map-get? farms { farm-id: farm-id }) err-not-found))
    )
    (asserts! (is-eq (get owner farm-data) tx-sender) err-unauthorized)
    (asserts! (get active farm-data) err-unauthorized)
    (asserts! (> quantity u0) err-invalid-data)
    (asserts! (> (len product-name) u0) err-invalid-data)
    
    (map-set harvest-batches
      { batch-id: new-batch-id }
      {
        farm-id: farm-id,
        product-name: product-name,
        quantity: quantity,
        unit: unit,
        harvest-date: harvest-date,
        expiry-date: expiry-date,
        certifications: certifications,
        batch-code: batch-code,
        recalled: false,
        created-at: stacks-block-height
      }
    )
    
    (map-set batch-steps
      { batch-id: new-batch-id }
      { processing-count: u0, distribution-count: u0 }
    )
    
    (var-set batch-id-nonce new-batch-id)
    (ok new-batch-id)
  )
)

;; Add a processing step
(define-public (add-processing-step
    (batch-id uint)
    (facility-name (string-ascii 100))
    (facility-location (string-ascii 200))
    (process-type (string-ascii 50))
    (temperature int)
    (duration uint))
  (let
    (
      (new-step-id (+ (var-get step-id-nonce) u1))
      (batch-data (unwrap! (map-get? harvest-batches { batch-id: batch-id }) err-not-found))
      (steps-data (unwrap! (map-get? batch-steps { batch-id: batch-id }) err-not-found))
    )
    (asserts! (not (get recalled batch-data)) err-recalled)
    (asserts! (> (len facility-name) u0) err-invalid-data)
    
    (map-set processing-steps
      { step-id: new-step-id }
      {
        batch-id: batch-id,
        facility-name: facility-name,
        facility-location: facility-location,
        process-type: process-type,
        temperature: temperature,
        duration: duration,
        operator: tx-sender,
        timestamp: stacks-block-height
      }
    )
    
    (map-set batch-steps
      { batch-id: batch-id }
      {
        processing-count: (+ (get processing-count steps-data) u1),
        distribution-count: (get distribution-count steps-data)
      }
    )
    
    (var-set step-id-nonce new-step-id)
    (ok new-step-id)
  )
)

;; Add a distribution step
(define-public (add-distribution-step
    (batch-id uint)
    (checkpoint-type (string-ascii 50))
    (location (string-ascii 200))
    (condition (string-ascii 100)))
  (let
    (
      (new-step-id (+ (var-get step-id-nonce) u1))
      (batch-data (unwrap! (map-get? harvest-batches { batch-id: batch-id }) err-not-found))
      (steps-data (unwrap! (map-get? batch-steps { batch-id: batch-id }) err-not-found))
    )
    (asserts! (not (get recalled batch-data)) err-recalled)
    (asserts! (> (len checkpoint-type) u0) err-invalid-data)
    
    (map-set distribution-steps
      { step-id: new-step-id }
      {
        batch-id: batch-id,
        checkpoint-type: checkpoint-type,
        location: location,
        handler: tx-sender,
        condition: condition,
        timestamp: stacks-block-height
      }
    )
    
    (map-set batch-steps
      { batch-id: batch-id }
      {
        processing-count: (get processing-count steps-data),
        distribution-count: (+ (get distribution-count steps-data) u1)
      }
    )
    
    (var-set step-id-nonce new-step-id)
    (ok new-step-id)
  )
)

;; Initiate a recall for a batch
(define-public (initiate-recall
    (batch-id uint)
    (reason (string-ascii 500))
    (severity (string-ascii 20))
    (affected-quantity uint))
  (let
    (
      (batch-data (unwrap! (map-get? harvest-batches { batch-id: batch-id }) err-not-found))
      (farm-data (unwrap! (map-get? farms { farm-id: (get farm-id batch-data) }) err-not-found))
    )
    (asserts! 
      (or 
        (is-eq tx-sender contract-owner)
        (is-eq tx-sender (get owner farm-data))
      )
      err-unauthorized
    )
    (asserts! (> (len reason) u0) err-invalid-data)
    
    (map-set harvest-batches
      { batch-id: batch-id }
      (merge batch-data { recalled: true })
    )
    
    (map-set recalls
      { batch-id: batch-id }
      {
        initiated-by: tx-sender,
        reason: reason,
        severity: severity,
        initiated-at: stacks-block-height,
        affected-quantity: affected-quantity,
        status: "active"
      }
    )
    
    (ok true)
  )
)

;; Update farm status
(define-public (update-farm-status (farm-id uint) (active bool))
  (let
    (
      (farm-data (unwrap! (map-get? farms { farm-id: farm-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner farm-data)) err-unauthorized)
    
    (map-set farms
      { farm-id: farm-id }
      (merge farm-data { active: active })
    )
    
    (ok true)
  )
)

;; Authorize an operator
(define-public (authorize-operator (operator principal) (role (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-operators
      { operator: operator }
      { authorized: true, role: role }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get farm details
(define-read-only (get-farm (farm-id uint))
  (ok (map-get? farms { farm-id: farm-id }))
)

;; Get harvest batch details
(define-read-only (get-batch (batch-id uint))
  (ok (map-get? harvest-batches { batch-id: batch-id }))
)

;; Get processing step details
(define-read-only (get-processing-step (step-id uint))
  (ok (map-get? processing-steps { step-id: step-id }))
)

;; Get distribution step details
(define-read-only (get-distribution-step (step-id uint))
  (ok (map-get? distribution-steps { step-id: step-id }))
)

;; Get recall information
(define-read-only (get-recall (batch-id uint))
  (ok (map-get? recalls { batch-id: batch-id }))
)

;; Verify product by batch-id (consumer verification)
(define-read-only (verify-product (batch-id uint))
  (let
    (
      (batch-data (unwrap! (map-get? harvest-batches { batch-id: batch-id }) err-not-found))
      (farm-data (unwrap! (map-get? farms { farm-id: (get farm-id batch-data) }) err-not-found))
    )
    (ok {
      batch: batch-data,
      farm: farm-data,
      recalled: (get recalled batch-data)
    })
  )
)

;; Get batch journey step counts
(define-read-only (get-batch-journey-summary (batch-id uint))
  (let
    (
      (batch-data (unwrap! (map-get? harvest-batches { batch-id: batch-id }) err-not-found))
      (steps-data (unwrap! (map-get? batch-steps { batch-id: batch-id }) err-not-found))
    )
    (ok {
      batch-id: batch-id,
      product: (get product-name batch-data),
      processing-steps: (get processing-count steps-data),
      distribution-steps: (get distribution-count steps-data),
      recalled: (get recalled batch-data)
    })
  )
)

;; Check if operator is authorized
(define-read-only (is-authorized (operator principal))
  (match (map-get? authorized-operators { operator: operator })
    auth-data (ok (get authorized auth-data))
    (ok false)
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  (ok {
    total-farms: (var-get farm-id-nonce),
    total-batches: (var-get batch-id-nonce),
    total-steps: (var-get step-id-nonce)
  })
)

