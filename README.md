A blockchain-based smart contract system that provides automated compensation for flight delays, cancellations, and overbooking situations using tokenized refunds on the Stacks blockchain.

## Overview

This system allows airlines to deposit compensation pools and automatically distribute refunds to passengers when flight disruptions occur. The contract handles multiple compensation scenarios including delays, cancellations, and overbooking with configurable compensation tiers.

## Core Features

### Flight Management
- Register flights with unique identifiers
- Set flight status (scheduled, delayed, cancelled, departed, arrived)
- Track departure and arrival times
- Manage passenger capacity and overbooking limits

### Compensation Pool
- Airlines deposit STX tokens into compensation pools
- Separate pools per flight for isolated fund management
- Withdraw unused funds after flight completion
- Transparent pool balance tracking

### Automated Refunds
- Delay compensation based on delay duration tiers
- Full refund for flight cancellations
- Overbooking compensation for denied boarding
- Instant token distribution to passenger wallets

### Passenger Claims
- Register passengers to specific flights
- Submit delay claims with verification
- Submit cancellation claims with proof
- Submit overbooking compensation requests
- Track claim status and history

## Compensation Tiers

### Delay Compensation
- 1-2 hours: 25% of ticket price
- 2-4 hours: 50% of ticket price
- 4-6 hours: 75% of ticket price
- 6+ hours: 100% of ticket price

### Cancellation
- Full 100% refund of ticket price

### Overbooking
- 150% of ticket price for denied boarding

## Contract Functions

### Administrative
- `register-flight`: Create new flight entry
- `update-flight-status`: Modify flight status
- `deposit-compensation-pool`: Add funds for compensation
- `withdraw-pool`: Remove unused funds

### Passenger Operations
- `register-passenger`: Add passenger to flight
- `claim-delay-refund`: Request delay compensation
- `claim-cancellation-refund`: Request cancellation refund
- `claim-overbooking-compensation`: Request overbooking payment

### Read-Only Functions
- `get-flight-details`: Retrieve flight information
- `get-passenger-info`: Check passenger registration
- `get-compensation-pool`: View available funds
- `get-claim-status`: Check claim processing status

## Technical Specifications

- **Language**: Clarity
- **Platform**: Stacks Blockchain
- **Token Standard**: STX (native)
- **Contract Size**: ~250 lines
- **Test Coverage**: Comprehensive unit tests

## Project Structure

```
airline-refund-system/
├── contracts/
│   └── airline-compensation.clar
├── tests/
├── settings/
│   ├── Devnet.toml
│   ├── Mainnet.toml
│   └── Testnet.toml
├── docs/
│   ├── pr-description.md
│   ├── pr-title.txt
│   └── commit-message.txt
├── Clarinet.toml
├── package.json
└── README.md
```

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Stacks wallet for testing

### Installation

1. Clone the repository
2. Navigate to project directory
3. Run `clarinet check` to verify contract syntax
4. Run `clarinet test` to execute test suite

### Usage Example

```clarity
;; Airline registers a flight
(contract-call? .airline-compensation register-flight 
  "FL123" 
  u1704067200 
  u1704078000 
  u180 
  u200)

;; Airline deposits compensation pool
(contract-call? .airline-compensation deposit-compensation-pool 
  "FL123" 
  u10000000)

;; Passenger registers for flight
(contract-call? .airline-compensation register-passenger 
  "FL123" 
  u500000)

;; Passenger claims delay refund (4 hour delay)
(contract-call? .airline-compensation claim-delay-refund 
  "FL123" 
  u240)
```

## Security Considerations

- Only flight operators can register flights and manage pools
- Passengers must be registered before claiming refunds
- Claims are validated against flight status
- Double-claiming prevention mechanisms
- Pool balance verification before payouts

## Development

Built with Clarinet development framework for Stacks blockchain. All contract logic is self-contained without external dependencies or cross-contract calls.

## License

MIT License
