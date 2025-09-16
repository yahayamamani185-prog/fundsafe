# Fundsafe - Budget Escrow Smart Contract System 🗂️

## Overview

Fundsafe is a decentralized budget escrow system built on the Stacks blockchain using Clarity smart contracts. It enables secure fund management by releasing payments only when predefined milestones are verified and approved by designated parties.

## Key Features

- **Milestone-Based Fund Release**: Funds are held in escrow and released only upon milestone completion
- **Multi-Party Verification**: Supports client, contractor, and optional arbiter roles
- **Transparent Tracking**: All milestone progress and fund movements are recorded on-chain
- **Automated Dispute Resolution**: Built-in mechanisms for handling disputes
- **Flexible Budget Management**: Support for multiple budget categories and allocations

## System Architecture

The Fundsafe system consists of two main smart contracts:

1. **Budget Escrow Contract** (`budget-escrow.clar`)
   - Manages fund deposits and releases
   - Handles party registrations and permissions
   - Tracks budget allocations and spending

2. **Milestone Manager Contract** (`milestone-manager.clar`)
   - Defines and tracks project milestones
   - Manages milestone verification process
   - Handles approval workflows

## How It Works

1. **Project Setup**: Client creates a new escrow project and deposits funds
2. **Milestone Definition**: Milestones are defined with specific deliverables and payment amounts
3. **Contractor Registration**: Contractors register and accept project terms
4. **Work Progress**: Contractors submit milestone completion proofs
5. **Verification**: Client (and optional arbiter) verify milestone completion
6. **Fund Release**: Upon approval, funds are automatically released to the contractor

## Use Cases

- **Freelance Projects**: Secure payments for web development, design, and content creation
- **Construction Contracts**: Milestone-based payments for building projects
- **Software Development**: Release payments tied to feature delivery and testing
- **Consulting Services**: Payments linked to project deliverables and reports
- **Research Grants**: Funds released based on research milestone completion

## Security Features

- **Immutable Records**: All transactions and approvals are permanently recorded
- **Multi-Signature Support**: Critical actions require multiple party approvals
- **Timeout Mechanisms**: Automatic resolution for stalled milestones
- **Fund Safety**: Escrowed funds are protected until milestone completion

## Getting Started

### Prerequisites

- Node.js (v16 or higher)
- Clarinet CLI tool
- Stacks wallet for testing

### Installation

1. Clone the repository
2. Install dependencies: `npm install`
3. Run tests: `npm test`
4. Deploy locally: `clarinet console`

### Basic Usage

```clarity
;; Create a new escrow project
(contract-call? .budget-escrow create-project 
  u1000000  ;; 1 STX budget
  "Web Development Project"
  u30       ;; 30 block timeout
)

;; Define a milestone
(contract-call? .milestone-manager add-milestone
  u1        ;; project ID
  "Frontend Development"
  u500000   ;; 0.5 STX payment
  u10       ;; 10 block completion window
)
```

## Development

### Running Tests

```bash
npm test
```

### Checking Contract Syntax

```bash
clarinet check
```

### Local Development

```bash
clarinet console
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests to ensure everything works
5. Submit a pull request

## License

MIT License - see LICENSE file for details

## Support

For questions, issues, or feature requests, please open an issue on GitHub.

---

**Built with ❤️ on Stacks blockchain**
