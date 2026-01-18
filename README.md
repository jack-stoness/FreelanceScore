# FreelanceScore

A decentralized freelancer reputation tracking smart contract built on the Stacks blockchain. FreelanceScore enables trustless freelance engagements through escrow-based payments, comprehensive reputation scoring, and on-chain dispute resolution mechanisms.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

FreelanceScore addresses the trust problem in freelance marketplaces by providing:

- **Immutable Reputation Records**: All job completions, ratings, and dispute outcomes are permanently recorded on-chain
- **Escrow Protection**: Client funds are locked in the smart contract until job completion or dispute resolution
- **Transparent Scoring**: A weighted reputation algorithm combining delivery reliability (30%), quality ratings (35%), and client satisfaction (35%)
- **Decentralized Arbitration**: Designated arbitrators can resolve disputes with configurable fund distribution

## Features

### User Registration
- Separate registration flows for freelancers and clients
- Profile tracking with historical statistics
- Automatic stat updates upon job completion

### Job Lifecycle Management
- **Job Creation**: Clients create jobs with automatic escrow funding
- **Job Acceptance**: Freelancers accept and start assigned jobs
- **Delivery Tracking**: On-time delivery monitoring against block-height deadlines
- **Completion with Rating**: Clients approve deliveries with quality and satisfaction ratings
- **Cancellation**: Pre-start job cancellation with full escrow refund

### Reputation System
- **Delivery Score**: Percentage of on-time deliveries (0-100)
- **Quality Rating**: Average quality rating scaled to 1-500 (for precision)
- **Satisfaction Rating**: Average satisfaction rating scaled to 1-500
- **Composite Score**: Weighted reputation score (0-100) combining all metrics

### Dispute Resolution
- Both parties can raise disputes during active job states
- Evidence hash support for off-chain documentation
- Arbitrator-based resolution with configurable fund splits
- Three resolution outcomes: favor client, favor freelancer, or split

### Administrative Controls
- Contract owner can add/remove arbitrators
- Arbitrators have exclusive dispute resolution authority

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Rating Scale | 1-5 (stored as u1-u5) |
| Deadline Format | Block height |
| Evidence Storage | 32-byte hash (off-chain reference) |

### Job States

| State | Code | Description |
|-------|------|-------------|
| CREATED | u0 | Initial state |
| FUNDED | u1 | Escrow deposited |
| IN_PROGRESS | u2 | Freelancer working |
| DELIVERED | u3 | Work submitted |
| COMPLETED | u4 | Client approved |
| DISPUTED | u5 | Under arbitration |
| CANCELLED | u6 | Job cancelled |
| RESOLVED | u7 | Dispute resolved |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR_UNAUTHORIZED | Caller not authorized |
| u101 | ERR_NOT_FOUND | Resource not found |
| u102 | ERR_ALREADY_EXISTS | Duplicate registration |
| u103 | ERR_INVALID_AMOUNT | Invalid amount value |
| u104 | ERR_INVALID_RATING | Rating out of bounds |
| u105 | ERR_INVALID_STATE | Invalid state transition |
| u106 | ERR_INSUFFICIENT_FUNDS | Insufficient balance |
| u107 | ERR_DISPUTE_EXISTS | Dispute already raised |
| u108 | ERR_NO_DISPUTE | No dispute found |
| u109 | ERR_SELF_HIRE | Cannot hire yourself |
| u110 | ERR_NOT_PARTY | Not a party to the job |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16 or higher (for testing)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/FreelanceScore.git
cd FreelanceScore
```

2. Install dependencies:
```bash
cd FreelanceScore_contract
npm install
```

3. Verify the setup:
```bash
clarinet check
```

4. Run tests:
```bash
npm test
```

### Project Structure

```
FreelanceScore/
├── FreelanceScore_contract/
│   ├── contracts/
│   │   └── FreelanceScore.clar    # Main contract
│   ├── tests/                      # Test files
│   ├── settings/                   # Network configurations
│   ├── Clarinet.toml              # Clarinet configuration
│   └── package.json               # Node.js dependencies
└── README.md
```

## Usage Examples

### Register as a Freelancer

```clarity
(contract-call? .FreelanceScore register-freelancer)
```

### Register as a Client

```clarity
(contract-call? .FreelanceScore register-client)
```

### Create a Job (Client)

```clarity
(contract-call? .FreelanceScore create-job
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; freelancer address
    "Build a DeFi Dashboard"                      ;; title
    "Create a responsive dashboard showing..."    ;; description
    u1000000                                      ;; budget in microSTX
    u150000                                       ;; deadline (block height)
)
```

### Start a Job (Freelancer)

```clarity
(contract-call? .FreelanceScore start-job u0)  ;; job-id
```

### Deliver a Job (Freelancer)

```clarity
(contract-call? .FreelanceScore deliver-job u0)  ;; job-id
```

### Complete a Job with Rating (Client)

```clarity
(contract-call? .FreelanceScore complete-job
    u0              ;; job-id
    u5              ;; quality-rating (1-5)
    u5              ;; satisfaction-rating (1-5)
    "Excellent work, delivered on time!"  ;; feedback
)
```

### Raise a Dispute

```clarity
(contract-call? .FreelanceScore raise-dispute
    u0                                            ;; job-id
    "Work not delivered as specified"             ;; reason
    0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef  ;; evidence-hash
)
```

### Resolve a Dispute (Arbitrator)

```clarity
(contract-call? .FreelanceScore resolve-dispute
    u0              ;; dispute-id
    u2              ;; resolution (0=client, 1=freelancer, 2=split)
    u50             ;; client-share (percentage)
    u50             ;; freelancer-share (percentage)
)
```

### Query Freelancer Reputation

```clarity
(contract-call? .FreelanceScore get-reputation-score 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## Contract Functions Documentation

### Registration Functions

#### `register-freelancer`
Registers the caller as a freelancer with an initial empty profile.

**Parameters**: None

**Returns**: `(response bool uint)` - Success or error code

---

#### `register-client`
Registers the caller as a client with an initial empty profile.

**Parameters**: None

**Returns**: `(response bool uint)` - Success or error code

---

### Job Management Functions

#### `create-job`
Creates a new job and transfers the budget to escrow.

**Parameters**:
- `freelancer`: `principal` - The freelancer's address
- `title`: `(string-ascii 100)` - Job title
- `description`: `(string-ascii 500)` - Job description
- `budget`: `uint` - Payment amount in microSTX
- `deadline`: `uint` - Deadline as block height

**Returns**: `(response uint uint)` - Job ID or error code

---

#### `start-job`
Freelancer accepts and starts working on a job.

**Parameters**:
- `job-id`: `uint` - The job identifier

**Returns**: `(response bool uint)` - Success or error code

---

#### `deliver-job`
Freelancer marks the job as delivered.

**Parameters**:
- `job-id`: `uint` - The job identifier

**Returns**: `(response bool uint)` - Success or error code

---

#### `complete-job`
Client approves the delivery, releases escrow, and provides ratings.

**Parameters**:
- `job-id`: `uint` - The job identifier
- `quality-rating`: `uint` - Quality rating (1-5)
- `satisfaction-rating`: `uint` - Satisfaction rating (1-5)
- `feedback`: `(string-ascii 200)` - Written feedback

**Returns**: `(response bool uint)` - Success or error code

---

#### `cancel-job`
Client cancels a job before the freelancer starts (refunds escrow).

**Parameters**:
- `job-id`: `uint` - The job identifier

**Returns**: `(response bool uint)` - Success or error code

---

### Dispute Functions

#### `raise-dispute`
Raises a dispute on an active job.

**Parameters**:
- `job-id`: `uint` - The job identifier
- `reason`: `(string-ascii 300)` - Dispute reason
- `evidence-hash`: `(buff 32)` - Hash of off-chain evidence

**Returns**: `(response uint uint)` - Dispute ID or error code

---

#### `resolve-dispute`
Arbitrator resolves a dispute with fund distribution.

**Parameters**:
- `dispute-id`: `uint` - The dispute identifier
- `resolution`: `uint` - Resolution outcome (0=client, 1=freelancer, 2=split)
- `client-share`: `uint` - Percentage to client (0-100)
- `freelancer-share`: `uint` - Percentage to freelancer (0-100)

**Returns**: `(response bool uint)` - Success or error code

---

### Admin Functions

#### `add-arbitrator`
Contract owner adds a new arbitrator.

**Parameters**:
- `arbitrator`: `principal` - The arbitrator's address

**Returns**: `(response bool uint)` - Success or error code

---

#### `remove-arbitrator`
Contract owner removes an arbitrator.

**Parameters**:
- `arbitrator`: `principal` - The arbitrator's address

**Returns**: `(response bool uint)` - Success or error code

---

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-freelancer-profile` | `principal` | Profile data or none | Get freelancer's complete profile |
| `get-client-profile` | `principal` | Profile data or none | Get client's complete profile |
| `get-job` | `uint` | Job data or none | Get job details |
| `get-job-rating` | `uint` | Rating data or none | Get job rating details |
| `get-dispute` | `uint` | Dispute data or none | Get dispute details |
| `get-job-dispute-id` | `uint` | Dispute ID or none | Get dispute ID for a job |
| `is-arbitrator-check` | `principal` | `bool` | Check if address is an arbitrator |
| `get-total-jobs` | None | `uint` | Get total job count |
| `get-total-disputes` | None | `uint` | Get total dispute count |
| `get-reputation-score` | `principal` | Score (0-100) or none | Calculate weighted reputation |
| `get-contract-balance` | None | `uint` | Get total escrow held |

## Deployment Guide

### Local Development (Devnet)

1. Start the Clarinet console:
```bash
cd FreelanceScore_contract
clarinet console
```

2. Deploy and interact with the contract in the REPL.

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Apply the deployment:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Ensure you have sufficient STX for deployment fees

3. Generate and review deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Apply the deployment:
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. Add initial arbitrators:
```clarity
(contract-call? .FreelanceScore add-arbitrator 'SP_ARBITRATOR_ADDRESS)
```

2. Verify contract state:
```clarity
(contract-call? .FreelanceScore get-total-jobs)
(contract-call? .FreelanceScore get-contract-balance)
```

## Security Notes

### Access Control
- Only the contract owner (deployer) can add or remove arbitrators
- Only designated arbitrators can resolve disputes
- Job actions are restricted to the relevant client or freelancer
- Self-hiring is explicitly prevented

### Escrow Security
- All job funds are held by the contract until completion or resolution
- Escrow can only be released through:
  - Client approval (complete-job)
  - Client cancellation before job starts (cancel-job)
  - Arbitrator resolution (resolve-dispute)
- Fund shares in dispute resolution must sum to exactly 100%

### State Machine Integrity
- Jobs follow a strict state progression
- State transitions are validated before any action
- Disputes can only be raised on IN_PROGRESS or DELIVERED jobs
- Cancellation is only allowed on FUNDED (not started) jobs

### Known Limitations
- **Off-chain Evidence**: Evidence is stored as a hash; actual evidence must be managed externally
- **Arbitrator Trust**: The system relies on trusted arbitrators; consider implementing multi-sig or DAO governance for production
- **No Partial Deliveries**: The contract does not support milestone-based payments
- **Rating Finality**: Ratings cannot be modified after submission

### Recommended Practices
- Verify freelancer reputation scores before creating jobs
- Store evidence hashes using IPFS or similar decentralized storage
- Set realistic deadlines accounting for Stacks block times (~10 minutes)
- Consider implementing additional arbitrator vetting for mainnet deployment

### Audit Status
This contract has not undergone a formal security audit. Use at your own risk in production environments.

## License

This project is open source. See the LICENSE file for details.
