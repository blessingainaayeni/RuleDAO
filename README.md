# RuleDAO

A decentralized organizational policy voting platform built on the Stacks blockchain that enables transparent rule adoption and decision implementation through stakeholder participation and escrow mechanics.

## Overview

RuleDAO is a Clarity smart contract that provides a comprehensive governance framework for organizations to manage policy proposals, conduct stakeholder voting, and implement decisions in a transparent and secure manner. The platform incorporates escrow mechanics to ensure proposer commitment and features configurable voting parameters for flexible governance models.

## Features

- **Stakeholder-Based Voting**: Weighted voting system where stakeholders have voting power assigned by the contract owner
- **Proposal Management**: Create, vote on, and execute organizational policy proposals
- **Escrow Mechanism**: Proposers can attach STX tokens as escrow to demonstrate commitment
- **Configurable Governance**: Adjustable quorum and approval thresholds for decision-making
- **Transparent Results**: Real-time vote tracking and comprehensive result calculations
- **Time-Bound Voting**: Fixed voting periods with clear start and end blocks
- **Automatic Execution**: Proposals are finalized based on voting outcomes after the voting period
- **Failed Proposal Handling**: Contract owner can redistribute escrow from failed proposals

## Technical Specifications

### Blockchain Platform
- **Blockchain**: Stacks
- **Language**: Clarity
- **Contract Version**: 1.0.0
- **Clarity Version**: 3
- **Epoch**: Latest

### Voting Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Voting Period | 1440 blocks | Approximately 10 days (assuming 10-minute blocks) |
| Quorum Percentage | 20% | Minimum participation required |
| Approval Threshold | 51% | Minimum approval percentage for passage |

### Data Structures

**Proposals**
- Proposer address
- Title (up to 100 ASCII characters)
- Description (up to 500 UTF-8 characters)
- Rule hash (32-byte buffer for off-chain rule verification)
- Escrow amount in microSTX
- Vote counts (for/against)
- Start and end block heights
- Execution and passage status

**Stakeholders**
- Principal address mapped to voting power (uint)

**Votes**
- Tracked per proposal per voter
- Includes vote direction (boolean) and weight (uint)

**Escrow**
- Amount locked per proposal
- Release status tracking

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- Node.js and npm (for testing utilities)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd RuleDAO
```

2. Navigate to the contract directory:
```bash
cd RuleDAO_contract
```

3. Install dependencies:
```bash
npm install
```

4. Run Clarinet check to verify the contract:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Initialize Stakeholder Voting Power

Only the contract owner can set voting power for stakeholders:

```clarity
;; Set voting power for a stakeholder
(contract-call? .RuleDAO set-voting-power 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 u100)
```

### Create a Proposal

Any stakeholder with voting power can create a proposal:

```clarity
;; Create a proposal with 1000 microSTX escrow
(contract-call? .RuleDAO create-proposal
    "Update Treasury Rules"
    u"Proposal to modify the treasury allocation rules to improve efficiency and transparency"
    0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef
    u1000)
```

### Vote on a Proposal

Stakeholders can vote once per proposal during the voting period:

```clarity
;; Vote in favor of proposal 1
(contract-call? .RuleDAO vote u1 true)

;; Vote against proposal 1
(contract-call? .RuleDAO vote u1 false)
```

### Execute a Proposal

After the voting period ends, anyone can execute the proposal:

```clarity
;; Execute proposal 1
(contract-call? .RuleDAO execute-proposal u1)
```

### Query Proposal Information

```clarity
;; Get proposal details
(contract-call? .RuleDAO get-proposal u1)

;; Get proposal results
(contract-call? .RuleDAO get-proposal-results u1)

;; Check if proposal is active
(contract-call? .RuleDAO is-proposal-active u1)

;; Get a voter's vote
(contract-call? .RuleDAO get-vote u1 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Query Stakeholder Information

```clarity
;; Get voting power for a stakeholder
(contract-call? .RuleDAO get-voting-power 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Get total voting power in the system
(contract-call? .RuleDAO get-total-voting-power)

;; Get total proposal count
(contract-call? .RuleDAO get-proposal-count)
```

## Contract Functions Documentation

### Public Functions

#### `set-voting-power`
```clarity
(define-public (set-voting-power (stakeholder principal) (power uint)))
```
Sets or updates the voting power for a stakeholder. Only callable by contract owner.

**Parameters:**
- `stakeholder`: Principal address of the stakeholder
- `power`: Voting power weight (uint)

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-NOT-AUTHORIZED` (u100): Caller is not the contract owner

---

#### `create-proposal`
```clarity
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-utf8 500))
    (rule-hash (buff 32))
    (escrow-amount uint)))
```
Creates a new governance proposal with optional escrow.

**Parameters:**
- `title`: Proposal title (max 100 ASCII characters)
- `description`: Detailed description (max 500 UTF-8 characters)
- `rule-hash`: 32-byte hash of the rule for verification
- `escrow-amount`: STX amount in microSTX to lock as escrow

**Returns:** `(ok proposal-id)` with the new proposal ID

**Errors:**
- `ERR-NOT-AUTHORIZED` (u100): Caller has no voting power

---

#### `vote`
```clarity
(define-public (vote (proposal-id uint) (vote-for bool)))
```
Casts a vote on an active proposal.

**Parameters:**
- `proposal-id`: ID of the proposal to vote on
- `vote-for`: true for approval, false for rejection

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-PROPOSAL-NOT-FOUND` (u101): Proposal does not exist
- `ERR-PROPOSAL-EXPIRED` (u102): Voting period has ended
- `ERR-NOT-AUTHORIZED` (u100): Caller has no voting power
- `ERR-ALREADY-VOTED` (u104): Caller has already voted on this proposal

---

#### `execute-proposal`
```clarity
(define-public (execute-proposal (proposal-id uint)))
```
Finalizes a proposal after the voting period, checking quorum and approval thresholds.

**Parameters:**
- `proposal-id`: ID of the proposal to execute

**Returns:** `(ok passed)` where passed is boolean indicating if proposal passed

**Errors:**
- `ERR-PROPOSAL-NOT-FOUND` (u101): Proposal does not exist
- `ERR-PROPOSAL-NOT-ACTIVE` (u103): Voting period has not ended
- `ERR-PROPOSAL-ALREADY-EXECUTED` (u107): Proposal already executed
- `ERR-PROPOSAL-NOT-PASSED` (u106): Quorum not met

---

#### `withdraw-failed-escrow`
```clarity
(define-public (withdraw-failed-escrow (proposal-id uint) (recipient principal)))
```
Allows contract owner to withdraw escrow from failed proposals.

**Parameters:**
- `proposal-id`: ID of the failed proposal
- `recipient`: Principal to receive the escrow funds

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-NOT-AUTHORIZED` (u100): Caller is not the contract owner
- `ERR-PROPOSAL-NOT-FOUND` (u101): Proposal does not exist
- `ERR-PROPOSAL-NOT-ACTIVE` (u103): Proposal not yet executed
- `ERR-PROPOSAL-NOT-PASSED` (u106): Proposal passed (escrow already released)
- `ERR-ESCROW-NOT-RELEASED` (u109): Escrow already released
- `ERR-INSUFFICIENT-ESCROW` (u105): No escrow to withdraw

### Read-Only Functions

#### `get-proposal`
```clarity
(define-read-only (get-proposal (proposal-id uint)))
```
Returns complete proposal details.

#### `get-vote`
```clarity
(define-read-only (get-vote (proposal-id uint) (voter principal)))
```
Returns a voter's vote on a specific proposal.

#### `get-voting-power`
```clarity
(define-read-only (get-voting-power (stakeholder principal)))
```
Returns the voting power of a stakeholder.

#### `get-proposal-count`
```clarity
(define-read-only (get-proposal-count))
```
Returns the total number of proposals created.

#### `get-total-voting-power`
```clarity
(define-read-only (get-total-voting-power))
```
Returns the total voting power in the system.

#### `is-proposal-active`
```clarity
(define-read-only (is-proposal-active (proposal-id uint)))
```
Checks if a proposal is currently accepting votes.

#### `get-proposal-results`
```clarity
(define-read-only (get-proposal-results (proposal-id uint)))
```
Returns comprehensive voting results including vote counts, quorum status, approval percentage, and execution status.

#### `get-proposal-escrow`
```clarity
(define-read-only (get-proposal-escrow (proposal-id uint)))
```
Returns escrow amount and release status for a proposal.

## Deployment Guide

### Devnet Deployment

1. Start a local Clarinet console:
```bash
clarinet console
```

2. Deploy the contract in the console environment for testing.

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure your mainnet settings in `settings/Mainnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

3. After deployment, the contract owner should:
   - Set voting power for initial stakeholders
   - Verify contract parameters match governance requirements
   - Test with a small proposal before full production use

## Security Considerations

### Access Control
- **Contract Owner Privileges**: The contract owner can set voting power and withdraw failed proposal escrow. Ensure the deploying address is secured with multi-sig or hardware wallet.
- **Stakeholder Requirements**: Only addresses with assigned voting power can create proposals or vote.

### Voting Integrity
- **One Vote Per Proposal**: The contract prevents double voting by checking for existing votes.
- **Immutable Votes**: Once cast, votes cannot be changed or withdrawn.
- **Time-Locked Voting**: Proposals have fixed voting periods that cannot be extended.

### Escrow Safety
- **Automatic Release**: Escrow is automatically released to proposers when proposals pass.
- **Failed Proposal Handling**: Escrow from failed proposals remains in the contract until the owner redistributes it.
- **No Partial Withdrawals**: Escrow is either fully released or fully retained.

### Known Limitations
- **Fixed Voting Parameters**: Quorum and approval thresholds are constants and cannot be changed without redeployment.
- **No Vote Delegation**: Stakeholders must vote directly; there is no delegation mechanism.
- **No Proposal Cancellation**: Once created, proposals cannot be cancelled and must complete their voting period.
- **Single Owner Model**: Contract uses a single owner rather than multi-sig governance for administrative functions.

### Best Practices
1. **Test Thoroughly**: Deploy to devnet and testnet before mainnet deployment.
2. **Verify Rule Hashes**: Always verify the rule-hash matches off-chain documentation.
3. **Monitor Proposals**: Track active proposals and voting participation.
4. **Secure Owner Account**: Use hardware wallet or multi-sig for the contract owner account.
5. **Document Decisions**: Maintain off-chain records of proposal details and outcomes.
6. **Regular Audits**: Periodically review stakeholder voting power and proposal history.

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required authorization |
| u101 | ERR-PROPOSAL-NOT-FOUND | Proposal ID does not exist |
| u102 | ERR-PROPOSAL-EXPIRED | Voting period has ended |
| u103 | ERR-PROPOSAL-NOT-ACTIVE | Proposal voting period still active |
| u104 | ERR-ALREADY-VOTED | Voter has already voted on proposal |
| u105 | ERR-INSUFFICIENT-ESCROW | Escrow amount insufficient or zero |
| u106 | ERR-PROPOSAL-NOT-PASSED | Proposal failed or quorum not met |
| u107 | ERR-PROPOSAL-ALREADY-EXECUTED | Proposal already finalized |
| u108 | ERR-INVALID-PROPOSAL | Proposal parameters invalid |
| u109 | ERR-ESCROW-NOT-RELEASED | Escrow already withdrawn |

## License

This project is provided as-is for organizational governance purposes. Review and audit the code before production use.

## Support

For issues, questions, or contributions, please refer to the project repository or contact the development team.
