# Multi-Vendor Escrow Platform (Clarity Smart Contract)

A secure **multi-vendor escrow and payment processing system** built with Clarity for the Stacks blockchain.

This smart contract enables protected buyer–vendor transactions with built-in escrow, dispute management, vendor approval controls, commission automation, and reentrancy protection.

---

## 🚀 Overview

The Multi-Vendor Escrow Platform provides:

* 🔐 Secure escrow-based payments
* 🛡 Buyer protection window (~5 days)
* ⚖ Dispute resolution with admin arbitration
* 🏪 Approved vendor management
* 💰 Automated 2% processing fee
* 🔒 Reentrancy guard protection
* 📊 On-chain transparency & auditability

It is designed for decentralized marketplaces and service platforms that require structured vendor onboarding and secure settlement logic.

---

## ⚙️ Core Platform Parameters

| Parameter               | Value                 | Description                |
| ----------------------- | --------------------- | -------------------------- |
| Processing Fee          | 2% (200 basis points) | Platform commission        |
| Buyer Protection Window | 720 blocks (~5 days)  | Dispute eligibility period |
| Minimum Transaction     | 0.5 STX               | Anti-spam threshold        |
| Maximum Transaction     | 100,000 STX           | Risk exposure cap          |
| Max Description Length  | 100 characters        | Item description limit     |
| Max Dispute Length      | 200 characters        | Dispute explanation limit  |

---

## 🏗 Architecture

### 🔢 State Variables

* `transaction-id-counter` – Tracks unique transaction IDs
* `contract-commission-balance` – Accumulated processing fees
* `platform-operational` – Global enable/disable switch
* `reentrancy-lock` – Prevents concurrent execution attacks

---

### 🗂 Data Maps

#### 1️⃣ Transaction Ledger

Stores:

* Buyer address
* Vendor address
* Purchase amount
* Processing fee amount
* Creation block height
* Transaction state
* Buyer delivery confirmation
* Item details

---

#### 2️⃣ Approved Vendors

Stores:

* Approval status
* Merchant reputation score
* Total transaction count

---

#### 3️⃣ Transaction Disputes

Stores:

* Dispute description
* Active dispute status
* Dispute timestamp

---

## 🔄 Transaction Lifecycle

### 1️⃣ Initiate Transaction

`initiate-vendor-transaction`

Buyer:

* Pays purchase amount + 2% fee
* Funds are locked in escrow
* Transaction state → `"pending"`

---

### 2️⃣ Settlement Options

#### ✅ Buyer Confirms Delivery

`confirm-purchase-delivery`

* Vendor receives purchase amount
* Platform keeps processing fee
* State → `"completed"`

---

#### ⏳ Auto Release After Protection Window

`auto-release-escrow-funds`

* Triggered after ~5 days
* Vendor receives funds automatically
* State → `"auto-released"`

---

#### ⚠ File Dispute (Within Protection Window)

`file-transaction-dispute`

* Buyer files dispute
* State → `"under-review"`

---

#### ⚖ Admin Resolves Dispute

`admin-resolve-transaction-dispute`

Admin decides:

* Refund buyer
* Pay vendor

State → `"dispute-resolved"`

Processing fee is retained by the platform.

---

## 🛡 Security Features

### 🔒 Reentrancy Guard

Prevents concurrent transaction execution via `reentrancy-lock`.

### 📏 Strict Validation

Ensures:

* Valid transaction IDs
* Approved vendors only
* Proper amount bounds
* Valid string lengths
* Authorized callers

### 🧾 Deterministic Escrow Logic

Funds are never released without:

* Buyer confirmation
* Protection window expiration
* Admin resolution

---

## 👮 Administrative Controls

Only `CONTRACT_ADMIN` can:

* Register approved vendors
* Deactivate vendors
* Update vendor reputation score
* Toggle platform operations
* Withdraw accumulated commissions

---

## 📊 Read-Only Functions

| Function                  | Purpose                    |
| ------------------------- | -------------------------- |
| `get-transaction-details` | View transaction record    |
| `get-vendor-credentials`  | View vendor profile        |
| `get-dispute-details`     | View dispute data          |
| `get-platform-metrics`    | System-wide stats          |
| `compute-fee-estimate`    | Estimate 2% processing fee |

---

## 💰 Processing Fee Model

Fee formula:

```
processing_fee = (transaction_amount × 200) / 10000
```

* Deducted at initiation
* Stored in contract commission balance
* Withdrawable by admin

---

## ❗ Error Codes

| Code  | Meaning                        |
| ----- | ------------------------------ |
| u1001 | Unauthorized access            |
| u1002 | Invalid transaction data       |
| u1003 | Transaction not found          |
| u1004 | Transaction already completed  |
| u1005 | Vendor not approved            |
| u1006 | Buyer protection window active |
| u1007 | Invalid input parameters       |
| u1008 | Invalid principal address      |
| u1009 | Insufficient contract balance  |
| u1010 | Reentrancy guard failed        |

---

## 📈 Platform Metrics Example

`get-platform-metrics` returns:

* Total transactions processed
* Accumulated commission balance
* Platform operational status
* Protection window duration

---

## 🧪 Recommended Test Cases

* Transaction below minimum amount (fail)
* Non-approved vendor (fail)
* Double confirmation attempt (fail)
* Dispute after protection window (fail)
* Commission withdrawal above balance (fail)
* Reentrancy simulation (fail)

---

## 📌 Deployment Notes

* Ensure `CONTRACT_ADMIN` is set correctly at deployment.
* Consider multi-signature admin controls for added governance security.
* Monitor commission withdrawals for transparency.
* Ideal for decentralized marketplace front-end integration.

---

## 📄 License

Open-source escrow framework for decentralized multi-vendor marketplaces on Stacks.


