# Heatwave-Mortality-Relief-Index

## Overview

The Heatwave-Mortality-Relief-Index is a parametric insurance smart contract system designed to provide automated relief payments during extreme urban heat events. This system monitors wet-bulb globe temperature (WBGT) duration above critical thresholds and triggers payouts based on cumulative heat stress exposure.

## Purpose

Urban heat waves pose significant mortality risks, particularly in vulnerable populations. This parametric insurance solution provides rapid, transparent relief payments without requiring manual claims processing. By tracking heat stress duration and automatically executing payouts when thresholds are exceeded, the system ensures timely assistance during deadly heat events.

## System Architecture

The system consists of three interconnected smart contracts:

### 1. Met-Oracle Contract
**Purpose**: Weather data ingestion and quality control

This contract serves as the meteorological data oracle, ingesting wet-bulb globe temperature (WBGT) measurements from weather stations and ERA5 reanalysis data. It implements quality control mechanisms to ensure data accuracy and reliability.

**Key Features**:
- WBGT data submission and validation
- ERA5 reanalysis data integration
- Quality control flagging
- Timestamp and location tracking
- Data source verification

### 2. Duration-Exceedance Contract
**Purpose**: Heat threshold monitoring and tracking

This contract monitors WBGT readings against city-specific critical thresholds. It counts hourly exceedances and maintains cumulative heat stress hour totals for parametric trigger evaluation.

**Key Features**:
- City-specific threshold configuration
- Hourly exceedance counting
- Cumulative stress-hour tracking
- Period-based monitoring windows
- Threshold breach detection

### 3. Relief-Payouts Contract
**Purpose**: Automated payout calculation and distribution

This contract implements the payout curve logic, calculating relief amounts based on cumulative heat stress-hours. When thresholds are exceeded, it automatically processes and distributes relief payments to registered beneficiaries.

**Key Features**:
- Parametric payout curve implementation
- Automated trigger evaluation
- Beneficiary registration management
- Multi-tier payout scaling
- Payment distribution tracking

## How It Works

1. **Data Collection**: The met-oracle contract continuously receives WBGT measurements from authorized weather stations and reanalysis sources.

2. **Threshold Monitoring**: The duration-exceedance contract evaluates each reading against configured city-specific thresholds, accumulating heat stress-hours.

3. **Automatic Payouts**: When cumulative heat stress-hours cross parametric trigger thresholds, the relief-payouts contract automatically calculates and distributes payments according to the payout curve.

## Parametric Insurance Model

This system uses a parametric insurance approach where payouts are triggered by objective, verifiable weather data rather than individual damage assessments. Benefits include:

- **Speed**: Automatic payouts within hours of threshold breach
- **Transparency**: All calculations on-chain and auditable
- **Objectivity**: No disputes over damage assessments
- **Efficiency**: No manual claims processing required
- **Predictability**: Clear payout curves known in advance

## Technical Stack

- **Language**: Clarity smart contracts
- **Blockchain**: Stacks blockchain
- **Development**: Clarinet framework
- **Data Source**: Weather station networks + ERA5 reanalysis

## Use Cases

- Municipal heat emergency relief programs
- Community mutual aid organizations
- Vulnerable population protection schemes
- Heat-health preparedness initiatives
- Climate adaptation insurance products

## Getting Started

### Prerequisites
- Clarinet installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/yankolokogoma123-spec/Heatwave-Mortality-Relief-Index.git

# Navigate to project directory
cd Heatwave-Mortality-Relief-Index

# Install dependencies
npm install

# Check contracts
clarinet check
```

### Testing

```bash
# Run test suite
npm test

# Run specific contract tests
clarinet test
```

## Configuration

City-specific thresholds and payout curves can be configured in the contract deployment parameters. Key configuration values include:

- **Critical WBGT threshold**: Temperature threshold for exceedance counting
- **Monitoring period**: Duration window for accumulation
- **Payout tiers**: Multi-level payout amounts based on severity
- **Beneficiary caps**: Maximum payout limits per beneficiary

## Security Considerations

- Oracle data validation and quality control
- Access control for administrative functions
- Payout pool balance verification
- Reentrancy protection
- Threshold breach verification

## Contributing

Contributions are welcome! Please submit pull requests with clear descriptions of changes.

## License

MIT License

## Contact

For questions or collaboration opportunities, please open an issue in the repository.

## Acknowledgments

This project addresses critical climate adaptation needs, combining parametric insurance principles with blockchain transparency to protect vulnerable populations during extreme heat events.
