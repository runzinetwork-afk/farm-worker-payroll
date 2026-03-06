
## Overview

This smart contract system manages daily wage payments for farm workers. Farm owners can register workers, log their daily attendance and work hours, calculate wages based on configurable rates, and process payments directly on the blockchain. Workers can view their payment history and verify wage calculations.

## Features

- **Worker Registration**: Farm owners register workers with their wallet addresses and wage rates
- **Daily Attendance Tracking**: Record worker check-ins with date, hours worked, and work type
- **Automated Wage Calculation**: Calculate wages based on hours worked and assigned rates
- **Payment Processing**: Process verified payments to workers with full transaction history
- **Payment Verification**: Workers and auditors can verify all payment records
- **Work Period Management**: Track payment cycles and outstanding balances
- **Multiple Work Types**: Support different wage rates for various agricultural tasks

## Contract Functions

### Administrative Functions
- `register-worker`: Add new workers to the payroll system
- `update-worker-rate`: Modify worker wage rates
- `set-farm-owner`: Transfer farm ownership
- `pause-contract`: Emergency pause functionality
- `deactivate-worker`: Remove workers from active payroll

### Operational Functions
- `log-work-day`: Record daily attendance and hours
- `process-payment`: Execute wage payment to worker
- `process-bulk-payment`: Pay multiple workers in one transaction
- `add-bonus`: Add bonus payments for exceptional work

### Query Functions
- `get-worker-info`: Retrieve worker details
- `get-work-record`: View specific work day records
- `get-payment-history`: Access payment transaction history
- `calculate-pending-wages`: Check unpaid earnings
- `get-total-paid`: View total payments to a worker

## Data Structures

- **Workers**: Wallet address, hourly rate, total hours, payments received, active status
- **Work Records**: Date, worker, hours worked, work type, payment status
- **Payment Records**: Transaction ID, worker, amount, timestamp, work period
- **Work Types**: Task categories with specific wage multipliers

## Security Features

- Owner-only administrative functions
- Payment verification requirements
- Double-payment prevention
- Worker deactivation controls
- Contract pause mechanism

## Usage

Farm owners interact with the contract to manage their workforce payroll. Workers receive transparent, verifiable payments for their agricultural labor. All transactions are recorded on-chain for complete audit trails.

## Development

Built with Clarity for Stacks blockchain. Tested using Clarinet development environment.
