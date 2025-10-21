# BorderlessStack

A jurisdiction-agnostic invoicing protocol with localized tax calculations and regulatory compliance built on the Stacks blockchain using Clarity smart contracts.

## Overview

BorderlessStack enables businesses to create, manage, and pay invoices with automated tax calculations based on jurisdiction-specific rules, ensuring compliance across different regulatory frameworks. The protocol provides a decentralized, transparent, and immutable system for cross-border invoicing with built-in tax compliance.

## Features

- **Jurisdiction Management**: Create and manage multiple tax jurisdictions with customizable base and additional tax rates
- **Automated Tax Calculation**: Automatic tax computation based on jurisdiction-specific rules using basis points (1/100th of a percent)
- **Invoice Lifecycle Management**: Complete invoice workflow from creation through payment, cancellation, or dispute resolution
- **Multi-party Invoice Tracking**: Separate tracking for both invoice issuers and recipients
- **Payment Processing**: On-chain STX payments with automatic distribution to issuers
- **Audit Trail**: Comprehensive payment records for regulatory compliance and audit purposes
- **Dispute Resolution**: Built-in dispute mechanism with owner-mediated resolution
- **Tax Preview**: Pre-calculate taxes before invoice creation
- **Metadata Support**: Optional metadata URIs for attaching additional invoice documentation

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks
- **Language**: Clarity
- **Version**: 1.0.0
- **Clarity Version**: 3

### Tax Rate System
- Tax rates are stored in basis points (1 basis point = 0.01%)
- Maximum tax rate: 10,000 basis points (100%)
- Supports both base tax rates and additional local/regional rates
- Formula: `tax_amount = (amount * total_tax_rate) / 10000`

### Invoice Status States
- **Pending (1)**: Invoice created, awaiting payment
- **Paid (2)**: Payment successfully processed
- **Cancelled (3)**: Invoice cancelled by issuer
- **Disputed (4)**: Invoice disputed by recipient

### Error Codes
- `u100`: Owner-only operation
- `u101`: Resource not found
- `u102`: Unauthorized access
- `u103`: Invoice already paid
- `u104`: Resource already exists
- `u105`: Invalid amount
- `u106`: Invalid tax rate
- `u107`: Invoice cancelled
- `u108`: Invalid status

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- Node.js (v14 or higher)
- npm or yarn

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd BorderlessStack
```

2. Navigate to the contract directory:
```bash
cd BorderlessStack_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify contract syntax:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Creating a Jurisdiction

```clarity
;; Create a jurisdiction with 15% base tax and 2.5% additional tax
(contract-call? .BorderlessStack create-jurisdiction
    "United States - California"
    u1500  ;; 15% base tax
    u250   ;; 2.5% additional tax
    "tax-authority@example.com")
```

### Creating an Invoice

```clarity
;; Create an invoice for 1,000,000 microSTX (1 STX) in jurisdiction 1
(contract-call? .BorderlessStack create-invoice
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM  ;; recipient
    u1000000  ;; 1 STX base amount
    u1  ;; jurisdiction ID
    u"Professional consulting services for Q1 2024"  ;; description
    (some "ipfs://Qm..."))  ;; optional metadata URI
```

### Previewing Tax Calculation

```clarity
;; Preview tax for an amount in a specific jurisdiction
(contract-call? .BorderlessStack preview-tax
    u1000000  ;; 1 STX
    u1)  ;; jurisdiction ID

;; Returns: {
;;   base-amount: u1000000,
;;   tax-amount: u175000,  ;; 17.5% of 1 STX
;;   total-amount: u1175000,
;;   tax-rate: u1750
;; }
```

### Paying an Invoice

```clarity
;; Recipient pays the invoice
(contract-call? .BorderlessStack pay-invoice
    u1  ;; invoice ID
    "STX")  ;; payment method identifier
```

### Cancelling an Invoice

```clarity
;; Issuer cancels a pending invoice
(contract-call? .BorderlessStack cancel-invoice u1)
```

### Disputing an Invoice

```clarity
;; Recipient disputes an invoice
(contract-call? .BorderlessStack dispute-invoice u1)
```

### Querying Invoice Data

```clarity
;; Get invoice details
(contract-call? .BorderlessStack get-invoice u1)

;; Get issuer's invoice count
(contract-call? .BorderlessStack get-issuer-invoice-count tx-sender)

;; Get specific invoice by issuer index
(contract-call? .BorderlessStack get-issuer-invoice u0 'ST1...)

;; Get recipient's invoices
(contract-call? .BorderlessStack get-recipient-invoice-count 'ST1...)

;; Get payment record for audit
(contract-call? .BorderlessStack get-payment-record u1)
```

## Contract Functions Documentation

### Public Functions

#### Jurisdiction Management

**`create-jurisdiction`**
- **Parameters**: `name`, `base-tax-rate`, `additional-rate`, `regulatory-contact`
- **Access**: Contract owner only
- **Description**: Creates a new tax jurisdiction with specified rates
- **Returns**: Jurisdiction ID

**`update-jurisdiction-rates`**
- **Parameters**: `jurisdiction-id`, `base-tax-rate`, `additional-rate`
- **Access**: Contract owner only
- **Description**: Updates tax rates for an existing jurisdiction
- **Returns**: Boolean success

**`deactivate-jurisdiction`**
- **Parameters**: `jurisdiction-id`
- **Access**: Contract owner only
- **Description**: Deactivates a jurisdiction (prevents new invoices)
- **Returns**: Boolean success

#### Invoice Management

**`create-invoice`**
- **Parameters**: `recipient`, `amount`, `jurisdiction-id`, `description`, `metadata-uri`
- **Access**: Any principal
- **Description**: Creates a new invoice with automatic tax calculation
- **Returns**: Invoice ID

**`pay-invoice`**
- **Parameters**: `invoice-id`, `payment-method`
- **Access**: Invoice recipient only
- **Description**: Pays an invoice by transferring STX to the issuer
- **Returns**: Boolean success

**`cancel-invoice`**
- **Parameters**: `invoice-id`
- **Access**: Invoice issuer only
- **Description**: Cancels a pending invoice
- **Returns**: Boolean success

**`dispute-invoice`**
- **Parameters**: `invoice-id`
- **Access**: Invoice recipient only
- **Description**: Marks an invoice as disputed
- **Returns**: Boolean success

**`resolve-dispute`**
- **Parameters**: `invoice-id`, `new-status`
- **Access**: Contract owner only
- **Description**: Resolves a disputed invoice by setting new status
- **Returns**: Boolean success

### Read-Only Functions

**`get-invoice`**
- **Parameters**: `invoice-id`
- **Returns**: Invoice details or none

**`get-jurisdiction`**
- **Parameters**: `jurisdiction-id`
- **Returns**: Jurisdiction details or none

**`get-payment-record`**
- **Parameters**: `invoice-id`
- **Returns**: Payment record details or none

**`get-issuer-invoice`**
- **Parameters**: `issuer`, `index`
- **Returns**: Invoice ID at specified index

**`get-issuer-invoice-count`**
- **Parameters**: `issuer`
- **Returns**: Total invoice count for issuer

**`get-recipient-invoice`**
- **Parameters**: `recipient`, `index`
- **Returns**: Invoice ID at specified index

**`get-recipient-invoice-count`**
- **Parameters**: `recipient`
- **Returns**: Total invoice count for recipient

**`preview-tax`**
- **Parameters**: `amount`, `jurisdiction-id`
- **Returns**: Tax calculation breakdown

**`get-invoice-nonce`**
- **Returns**: Total number of invoices created

**`get-jurisdiction-nonce`**
- **Returns**: Total number of jurisdictions created

**`is-invoice-payable`**
- **Parameters**: `invoice-id`
- **Returns**: Boolean indicating if invoice can be paid

## Deployment Guide

### Development Environment (Devnet)

1. Update the Devnet configuration if needed:
```bash
nano settings/Devnet.toml
```

2. Deploy to local devnet:
```bash
clarinet integrate
```

### Testnet Deployment

1. Configure your testnet settings:
```bash
nano settings/Testnet.toml
```

2. Deploy to testnet:
```bash
clarinet deploy --testnet
```

3. Note the deployed contract address for interaction

### Mainnet Deployment

1. Review and configure mainnet settings:
```bash
nano settings/Mainnet.toml
```

2. Thoroughly test on testnet before mainnet deployment

3. Deploy to mainnet:
```bash
clarinet deploy --mainnet
```

4. Verify the contract deployment on a Stacks explorer

### Post-Deployment Steps

1. Initialize jurisdictions for your target markets:
```clarity
(contract-call? .BorderlessStack create-jurisdiction ...)
```

2. Document the contract address and share with users

3. Set up monitoring for contract events and transactions

4. Prepare frontend/backend integration using Stacks.js

## Security Considerations

### Access Control
- **Owner privileges**: Only the contract owner can create/update jurisdictions, deactivate jurisdictions, and resolve disputes
- **Issuer privileges**: Only invoice issuers can cancel their own invoices
- **Recipient privileges**: Only invoice recipients can pay or dispute invoices

### Payment Security
- Payments are processed atomically using `stx-transfer?`
- Failed transfers will revert the entire transaction
- Invoice status is updated only after successful payment

### Tax Rate Validation
- Tax rates are capped at 10,000 basis points (100%)
- Invalid tax rates are rejected at jurisdiction creation
- Jurisdictions must be active for invoice creation

### Best Practices
- Always validate jurisdiction existence before creating invoices
- Use `preview-tax` function to verify calculations before invoice creation
- Store critical invoice metadata on IPFS or similar decentralized storage
- Implement proper key management for contract owner privileges
- Monitor contract activity for suspicious patterns
- Consider implementing time-locks for high-value invoices
- Regular audits of jurisdiction tax rates for compliance

### Known Limitations
- Invoice amounts cannot be modified after creation
- Paid invoices cannot be refunded through the contract (requires off-chain coordination)
- Dispute resolution requires manual owner intervention
- No automatic tax rate updates based on jurisdiction changes
- Payment method is stored as a string identifier only (no on-chain validation)

### Audit Recommendations
- Conduct professional smart contract audit before mainnet deployment
- Test all edge cases, especially around tax calculations and payment flows
- Verify overflow protection in arithmetic operations
- Review access control patterns for all privileged functions
- Test dispute resolution workflow thoroughly

## License

This project's license should be specified by the repository owner.

## Contributing

Contributions are welcome. Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request with a clear description

## Support

For questions, issues, or feature requests, please open an issue on the project repository.

## Acknowledgments

Built on the Stacks blockchain using Clarity smart contracts for transparent, secure, and decentralized invoicing with jurisdiction-specific tax compliance.
