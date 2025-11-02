;; Cooperative Grocery Management System
;; A comprehensive smart contract for managing member-owned grocery cooperatives

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-already-member (err u101))
(define-constant err-not-member (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-product-not-found (err u104))
(define-constant err-insufficient-stock (err u105))
(define-constant err-invalid-amount (err u106))
(define-constant err-proposal-not-found (err u107))
(define-constant err-already-voted (err u108))
(define-constant err-proposal-expired (err u109))
(define-constant err-invalid-proposal (err u110))

;; Minimum contribution to join cooperative (1 STX)
(define-constant min-contribution u1000000)

;; Data Variables
(define-data-var total-members uint u0)
(define-data-var total-contributions uint u0)
(define-data-var cooperative-treasury uint u0)
(define-data-var total-products uint u0)
(define-data-var proposal-counter uint u0)

;; Member Data Structure
(define-map members
    principal
    {
        contribution: uint,
        join-date: uint,
        is-active: bool,
        total-purchases: uint,
        profit-share: uint
    }
)

;; Product Inventory Structure
(define-map products
    (string-ascii 50)
    {
        price: uint,
        stock: uint,
        supplier: (string-ascii 100),
        category: (string-ascii 30),
        low-stock-threshold: uint,
        total-sold: uint
    }
)

;; Governance Proposals
(define-map proposals
    uint
    {
        proposer: principal,
        description: (string-ascii 500),
        votes-for: uint,
        votes-against: uint,
        deadline: uint,
        executed: bool,
        proposal-type: (string-ascii 50)
    }
)

;; Vote Tracking
(define-map votes
    {proposal-id: uint, voter: principal}
    {vote: bool, weight: uint}
)

;; Sales Records
(define-map sales-history
    uint
    {
        product: (string-ascii 50),
        quantity: uint,
        amount: uint,
        buyer: (optional principal),
        timestamp: uint
    }
)

(define-data-var sale-counter uint u0)

;; Read-only functions

;; Get member information
(define-read-only (get-member-info (member principal))
    (ok (map-get? members member))
)

;; Get product information
(define-read-only (get-product-info (product-name (string-ascii 50)))
    (ok (map-get? products product-name))
)

;; Get cooperative statistics
(define-read-only (get-cooperative-stats)
    (ok {
        total-members: (var-get total-members),
        total-contributions: (var-get total-contributions),
        treasury: (var-get cooperative-treasury),
        total-products: (var-get total-products)
    })
)

;; Calculate member's profit share percentage
(define-read-only (calculate-share-percentage (member principal))
    (let
        (
            (member-data (unwrap! (map-get? members member) err-not-member))
            (member-contribution (get contribution member-data))
            (total-contrib (var-get total-contributions))
        )
        (if (> total-contrib u0)
            (ok (/ (* member-contribution u10000) total-contrib))
            (ok u0)
        )
    )
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (ok (map-get? proposals proposal-id))
)

;; Check if member has voted
(define-read-only (has-voted (proposal-id uint) (voter principal))
    (ok (is-some (map-get? votes {proposal-id: proposal-id, voter: voter})))
)

;; Public functions

;; Register as a new member
(define-public (register-member (contribution-amount uint))
    (let
        (
            (sender tx-sender)
        )
        ;; Check if already a member
        (asserts! (is-none (map-get? members sender)) err-already-member)
        
        ;; Check minimum contribution
        (asserts! (>= contribution-amount min-contribution) err-invalid-amount)
        
        ;; Transfer contribution to contract
        (try! (stx-transfer? contribution-amount sender (as-contract tx-sender)))
        
        ;; Add member to map
        (map-set members sender {
            contribution: contribution-amount,
            join-date: block-height,
            is-active: true,
            total-purchases: u0,
            profit-share: u0
        })
        
        ;; Update totals
        (var-set total-members (+ (var-get total-members) u1))
        (var-set total-contributions (+ (var-get total-contributions) contribution-amount))
        (var-set cooperative-treasury (+ (var-get cooperative-treasury) contribution-amount))
        
        (ok true)
    )
)

;; Add additional contribution
(define-public (add-contribution (amount uint))
    (let
        (
            (sender tx-sender)
            (member-data (unwrap! (map-get? members sender) err-not-member))
        )
        (asserts! (> amount u0) err-invalid-amount)
        
        ;; Transfer additional contribution
        (try! (stx-transfer? amount sender (as-contract tx-sender)))
        
        ;; Update member contribution
        (map-set members sender
            (merge member-data {contribution: (+ (get contribution member-data) amount)})
        )
        
        ;; Update totals
        (var-set total-contributions (+ (var-get total-contributions) amount))
        (var-set cooperative-treasury (+ (var-get cooperative-treasury) amount))
        
        (ok true)
    )
)

;; Add new product to inventory
(define-public (add-product 
    (product-name (string-ascii 50))
    (price uint)
    (initial-stock uint)
    (supplier (string-ascii 100))
    (category (string-ascii 30))
    (low-threshold uint)
)
    (begin
        ;; Only members can add products
        (asserts! (is-some (map-get? members tx-sender)) err-not-member)
        
        (asserts! (> price u0) err-invalid-amount)
        
        ;; Add product to inventory
        (map-set products product-name {
            price: price,
            stock: initial-stock,
            supplier: supplier,
            category: category,
            low-stock-threshold: low-threshold,
            total-sold: u0
        })
        
        (var-set total-products (+ (var-get total-products) u1))
        
        (ok true)
    )
)

;; Update product stock
(define-public (update-stock (product-name (string-ascii 50)) (new-stock uint))
    (let
        (
            (product-data (unwrap! (map-get? products product-name) err-product-not-found))
        )
        ;; Only members can update stock
        (asserts! (is-some (map-get? members tx-sender)) err-not-member)
        
        (map-set products product-name
            (merge product-data {stock: new-stock})
        )
        
        (ok true)
    )
)

;; Update product price
(define-public (update-price (product-name (string-ascii 50)) (new-price uint))
    (let
        (
            (product-data (unwrap! (map-get? products product-name) err-product-not-found))
        )
        ;; Only members can update prices
        (asserts! (is-some (map-get? members tx-sender)) err-not-member)
        (asserts! (> new-price u0) err-invalid-amount)
        
        (map-set products product-name
            (merge product-data {price: new-price})
        )
        
        (ok true)
    )
)

;; Record a sale
(define-public (record-sale (product-name (string-ascii 50)) (quantity uint))
    (let
        (
            (product-data (unwrap! (map-get? products product-name) err-product-not-found))
            (current-stock (get stock product-data))
            (price (get price product-data))
            (sale-amount (* price quantity))
            (sale-id (var-get sale-counter))
        )
        ;; Check sufficient stock
        (asserts! (>= current-stock quantity) err-insufficient-stock)
        (asserts! (> quantity u0) err-invalid-amount)
        
        ;; Update product stock and sales
        (map-set products product-name
            (merge product-data {
                stock: (- current-stock quantity),
                total-sold: (+ (get total-sold product-data) quantity)
            })
        )
        
        ;; Record sale
        (map-set sales-history sale-id {
            product: product-name,
            quantity: quantity,
            amount: sale-amount,
            buyer: (some tx-sender),
            timestamp: block-height
        })
        
        (var-set sale-counter (+ sale-id u1))
        
        ;; Add revenue to treasury
        (var-set cooperative-treasury (+ (var-get cooperative-treasury) sale-amount))
        
        (ok sale-id)
    )
)

;; Create governance proposal
(define-public (create-proposal 
    (description (string-ascii 500))
    (proposal-type (string-ascii 50))
    (voting-period uint)
)
    (let
        (
            (sender tx-sender)
            (proposal-id (+ (var-get proposal-counter) u1))
        )
        ;; Only members can create proposals
        (asserts! (is-some (map-get? members sender)) err-not-member)
        (asserts! (> voting-period u0) err-invalid-proposal)
        
        (map-set proposals proposal-id {
            proposer: sender,
            description: description,
            votes-for: u0,
            votes-against: u0,
            deadline: (+ block-height voting-period),
            executed: false,
            proposal-type: proposal-type
        })
        
        (var-set proposal-counter proposal-id)
        
        (ok proposal-id)
    )
)

;; Vote on proposal
(define-public (cast-vote (proposal-id uint) (vote-for bool))
    (let
        (
            (sender tx-sender)
            (member-data (unwrap! (map-get? members sender) err-not-member))
            (proposal-data (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
            (vote-weight (get contribution member-data))
        )
        ;; Check proposal is active
        (asserts! (<= block-height (get deadline proposal-data)) err-proposal-expired)
        
        ;; Check hasn't voted already
        (asserts! (is-none (map-get? votes {proposal-id: proposal-id, voter: sender})) err-already-voted)
        
        ;; Record vote
        (map-set votes {proposal-id: proposal-id, voter: sender} {
            vote: vote-for,
            weight: vote-weight
        })
        
        ;; Update proposal vote counts
        (if vote-for
            (map-set proposals proposal-id
                (merge proposal-data {votes-for: (+ (get votes-for proposal-data) vote-weight)})
            )
            (map-set proposals proposal-id
                (merge proposal-data {votes-against: (+ (get votes-against proposal-data) vote-weight)})
            )
        )
        
        (ok true)
    )
)

;; Distribute profits to members
(define-public (distribute-profits (profit-amount uint))
    (let
        (
            (sender tx-sender)
            (treasury (var-get cooperative-treasury))
        )
        ;; Only members can initiate distribution
        (asserts! (is-some (map-get? members sender)) err-not-member)
        
        ;; Check sufficient treasury funds
        (asserts! (>= treasury profit-amount) err-insufficient-funds)
        (asserts! (> profit-amount u0) err-invalid-amount)
        
        ;; Deduct from treasury
        (var-set cooperative-treasury (- treasury profit-amount))
        
        (ok true)
    )
)

;; Withdraw member's profit share
(define-public (withdraw-profit-share)
    (let
        (
            (sender tx-sender)
            (member-data (unwrap! (map-get? members sender) err-not-member))
            (profit-share (get profit-share member-data))
        )
        (asserts! (> profit-share u0) err-insufficient-funds)
        
        ;; Transfer profit share
        (try! (as-contract (stx-transfer? profit-share tx-sender sender)))
        
        ;; Reset profit share
        (map-set members sender
            (merge member-data {profit-share: u0})
        )
        
        (ok profit-share)
    )
)

;; Check for low stock products
(define-read-only (is-low-stock (product-name (string-ascii 50)))
    (match (map-get? products product-name)
        product-data 
            (ok (<= (get stock product-data) (get low-stock-threshold product-data)))
        (ok false)
    )
)

;; Get sale details
(define-read-only (get-sale-info (sale-id uint))
    (ok (map-get? sales-history sale-id))
)

