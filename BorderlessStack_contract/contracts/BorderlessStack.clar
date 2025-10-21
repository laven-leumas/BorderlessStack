;; title: BorderlessStack
;; version: 1.0.0
;; summary: A jurisdiction-agnostic invoicing protocol with localized tax calculations and regulatory compliance
;; description: BorderlessStack enables businesses to create, manage, and pay invoices with automated tax calculations
;;              based on jurisdiction-specific rules, ensuring compliance across different regulatory frameworks.

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-paid (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-invalid-tax-rate (err u106))
(define-constant err-invoice-cancelled (err u107))
(define-constant err-invalid-status (err u108))

;; Invoice status constants
(define-constant status-pending u1)
(define-constant status-paid u2)
(define-constant status-cancelled u3)
(define-constant status-disputed u4)

;; data vars
;;
(define-data-var invoice-nonce uint u0)
(define-data-var jurisdiction-nonce uint u0)

;; data maps
;;

;; Jurisdiction tax rules
;; jurisdiction-id => { name, base-tax-rate, additional-rate, is-active }
(define-map jurisdictions
    uint
    {
        name: (string-ascii 64),
        base-tax-rate: uint,  ;; Base tax rate in basis points (e.g., 1500 = 15%)
        additional-rate: uint, ;; Additional local tax in basis points
        is-active: bool,
        regulatory-contact: (string-ascii 128)
    }
)

;; Invoice data structure
;; invoice-id => invoice details
(define-map invoices
    uint
    {
        issuer: principal,
        recipient: principal,
        amount: uint,  ;; Base amount before tax
        tax-amount: uint,  ;; Calculated tax amount
        total-amount: uint,  ;; Total including tax
        jurisdiction-id: uint,
        status: uint,
        created-at: uint,
        paid-at: (optional uint),
        description: (string-utf8 256),
        metadata-uri: (optional (string-ascii 256))
    }
)

;; Track invoices by issuer
(define-map issuer-invoices
    { issuer: principal, index: uint }
    uint
)

;; Track invoice count per issuer
(define-map issuer-invoice-count
    principal
    uint
)

;; Track invoices by recipient
(define-map recipient-invoices
    { recipient: principal, index: uint }
    uint
)

;; Track invoice count per recipient
(define-map recipient-invoice-count
    principal
    uint
)

;; Authorized tax adjusters per jurisdiction
(define-map jurisdiction-adjusters
    { jurisdiction-id: uint, adjuster: principal }
    bool
)

;; Payment records for audit trail
(define-map payment-records
    uint  ;; invoice-id
    {
        paid-by: principal,
        paid-amount: uint,
        payment-method: (string-ascii 32),
        timestamp: uint
    }
)

;; public functions
;;

;; Create a new jurisdiction with tax rules
(define-public (create-jurisdiction
    (name (string-ascii 64))
    (base-tax-rate uint)
    (additional-rate uint)
    (regulatory-contact (string-ascii 128)))
    (let
        (
            (jurisdiction-id (+ (var-get jurisdiction-nonce) u1))
        )
        ;; Validate tax rates (max 100% = 10000 basis points)
        (asserts! (and (<= base-tax-rate u10000) (<= additional-rate u10000)) err-invalid-tax-rate)
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        ;; Store jurisdiction
        (map-set jurisdictions jurisdiction-id
            {
                name: name,
                base-tax-rate: base-tax-rate,
                additional-rate: additional-rate,
                is-active: true,
                regulatory-contact: regulatory-contact
            }
        )

        ;; Increment nonce
        (var-set jurisdiction-nonce jurisdiction-id)

        (ok jurisdiction-id)
    )
)

;; Update jurisdiction tax rates
(define-public (update-jurisdiction-rates
    (jurisdiction-id uint)
    (base-tax-rate uint)
    (additional-rate uint))
    (let
        (
            (jurisdiction (unwrap! (map-get? jurisdictions jurisdiction-id) err-not-found))
        )
        ;; Validate tax rates
        (asserts! (and (<= base-tax-rate u10000) (<= additional-rate u10000)) err-invalid-tax-rate)
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        ;; Update rates
        (map-set jurisdictions jurisdiction-id
            (merge jurisdiction {
                base-tax-rate: base-tax-rate,
                additional-rate: additional-rate
            })
        )

        (ok true)
    )
)

;; Calculate tax for an amount in a specific jurisdiction
(define-private (calculate-tax (amount uint) (jurisdiction-id uint))
    (let
        (
            (jurisdiction (unwrap! (map-get? jurisdictions jurisdiction-id) err-not-found))
            (total-tax-rate (+ (get base-tax-rate jurisdiction) (get additional-rate jurisdiction)))
        )
        ;; Tax = amount * tax-rate / 10000 (basis points conversion)
        (ok (/ (* amount total-tax-rate) u10000))
    )
)

;; Create a new invoice
(define-public (create-invoice
    (recipient principal)
    (amount uint)
    (jurisdiction-id uint)
    (description (string-utf8 256))
    (metadata-uri (optional (string-ascii 256))))
    (let
        (
            (invoice-id (+ (var-get invoice-nonce) u1))
            (jurisdiction (unwrap! (map-get? jurisdictions jurisdiction-id) err-not-found))
            (tax-amount (unwrap! (calculate-tax amount jurisdiction-id) err-not-found))
            (total-amount (+ amount tax-amount))
            (issuer-count (default-to u0 (map-get? issuer-invoice-count tx-sender)))
            (recipient-count (default-to u0 (map-get? recipient-invoice-count recipient)))
        )
        ;; Validate inputs
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (get is-active jurisdiction) err-invalid-status)

        ;; Create invoice
        (map-set invoices invoice-id
            {
                issuer: tx-sender,
                recipient: recipient,
                amount: amount,
                tax-amount: tax-amount,
                total-amount: total-amount,
                jurisdiction-id: jurisdiction-id,
                status: status-pending,
                created-at: stacks-block-height,
                paid-at: none,
                description: description,
                metadata-uri: metadata-uri
            }
        )

        ;; Track by issuer
        (map-set issuer-invoices { issuer: tx-sender, index: issuer-count } invoice-id)
        (map-set issuer-invoice-count tx-sender (+ issuer-count u1))

        ;; Track by recipient
        (map-set recipient-invoices { recipient: recipient, index: recipient-count } invoice-id)
        (map-set recipient-invoice-count recipient (+ recipient-count u1))

        ;; Increment invoice nonce
        (var-set invoice-nonce invoice-id)

        (ok invoice-id)
    )
)

;; Pay an invoice
(define-public (pay-invoice
    (invoice-id uint)
    (payment-method (string-ascii 32)))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
        )
        ;; Validate invoice status
        (asserts! (is-eq (get status invoice) status-pending) err-already-paid)
        (asserts! (is-eq tx-sender (get recipient invoice)) err-unauthorized)

        ;; Transfer payment to issuer
        (try! (stx-transfer? (get total-amount invoice) tx-sender (get issuer invoice)))

        ;; Update invoice status
        (map-set invoices invoice-id
            (merge invoice {
                status: status-paid,
                paid-at: (some stacks-block-height)
            })
        )

        ;; Record payment for audit trail
        (map-set payment-records invoice-id
            {
                paid-by: tx-sender,
                paid-amount: (get total-amount invoice),
                payment-method: payment-method,
                timestamp: stacks-block-height
            }
        )

        (ok true)
    )
)

;; Cancel an invoice (only issuer can cancel)
(define-public (cancel-invoice (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
        )
        ;; Only issuer can cancel
        (asserts! (is-eq tx-sender (get issuer invoice)) err-unauthorized)
        ;; Can only cancel pending invoices
        (asserts! (is-eq (get status invoice) status-pending) err-invalid-status)

        ;; Update status
        (map-set invoices invoice-id
            (merge invoice { status: status-cancelled })
        )

        (ok true)
    )
)

;; Dispute an invoice (only recipient can dispute)
(define-public (dispute-invoice (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
        )
        ;; Only recipient can dispute
        (asserts! (is-eq tx-sender (get recipient invoice)) err-unauthorized)
        ;; Can only dispute pending invoices
        (asserts! (is-eq (get status invoice) status-pending) err-invalid-status)

        ;; Update status
        (map-set invoices invoice-id
            (merge invoice { status: status-disputed })
        )

        (ok true)
    )
)

;; Resolve a disputed invoice (only contract owner)
(define-public (resolve-dispute
    (invoice-id uint)
    (new-status uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
        )
        ;; Only owner can resolve disputes
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        ;; Must be disputed
        (asserts! (is-eq (get status invoice) status-disputed) err-invalid-status)
        ;; Valid status (pending or cancelled)
        (asserts! (or (is-eq new-status status-pending) (is-eq new-status status-cancelled)) err-invalid-status)

        ;; Update status
        (map-set invoices invoice-id
            (merge invoice { status: new-status })
        )

        (ok true)
    )
)

;; Deactivate a jurisdiction (only owner)
(define-public (deactivate-jurisdiction (jurisdiction-id uint))
    (let
        (
            (jurisdiction (unwrap! (map-get? jurisdictions jurisdiction-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        (map-set jurisdictions jurisdiction-id
            (merge jurisdiction { is-active: false })
        )

        (ok true)
    )
)

;; read only functions
;;

;; Get invoice details
(define-read-only (get-invoice (invoice-id uint))
    (ok (map-get? invoices invoice-id))
)

;; Get jurisdiction details
(define-read-only (get-jurisdiction (jurisdiction-id uint))
    (ok (map-get? jurisdictions jurisdiction-id))
)

;; Get payment record
(define-read-only (get-payment-record (invoice-id uint))
    (ok (map-get? payment-records invoice-id))
)

;; Get invoice by issuer index
(define-read-only (get-issuer-invoice (issuer principal) (index uint))
    (ok (map-get? issuer-invoices { issuer: issuer, index: index }))
)

;; Get invoice count for issuer
(define-read-only (get-issuer-invoice-count (issuer principal))
    (ok (default-to u0 (map-get? issuer-invoice-count issuer)))
)

;; Get invoice by recipient index
(define-read-only (get-recipient-invoice (recipient principal) (index uint))
    (ok (map-get? recipient-invoices { recipient: recipient, index: index }))
)

;; Get invoice count for recipient
(define-read-only (get-recipient-invoice-count (recipient principal))
    (ok (default-to u0 (map-get? recipient-invoice-count recipient)))
)

;; Calculate tax preview for an amount and jurisdiction
(define-read-only (preview-tax (amount uint) (jurisdiction-id uint))
    (let
        (
            (jurisdiction (unwrap! (map-get? jurisdictions jurisdiction-id) err-not-found))
            (total-tax-rate (+ (get base-tax-rate jurisdiction) (get additional-rate jurisdiction)))
            (tax-amount (/ (* amount total-tax-rate) u10000))
        )
        (ok {
            base-amount: amount,
            tax-amount: tax-amount,
            total-amount: (+ amount tax-amount),
            tax-rate: total-tax-rate
        })
    )
)

;; Get total invoice nonce (total number of invoices created)
(define-read-only (get-invoice-nonce)
    (ok (var-get invoice-nonce))
)

;; Get total jurisdiction nonce
(define-read-only (get-jurisdiction-nonce)
    (ok (var-get jurisdiction-nonce))
)

;; Check if invoice is payable
(define-read-only (is-invoice-payable (invoice-id uint))
    (match (map-get? invoices invoice-id)
        invoice (ok (is-eq (get status invoice) status-pending))
        (ok false)
    )
)

;; private functions
;;
