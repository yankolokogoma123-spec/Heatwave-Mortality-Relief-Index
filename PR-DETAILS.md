## Overview

This PR implements a complete parametric insurance system for urban heat relief, consisting of three smart contracts that work together to monitor heat stress and automatically distribute relief payments during extreme heat events.

## System Components

### 1. Met-Oracle Contract (`met-oracle.clar`)
**265 lines** - Weather data ingestion and quality control

The meteorological oracle serves as the data foundation, ingesting wet-bulb globe temperature (WBGT) measurements from authorized weather stations and ERA5 reanalysis sources.

**Key Features:**
- Station registration and metadata management
- WBGT reading submission with timestamp indexing
- Multi-level quality control (pass/suspect/fail) flags
- Hourly data aggregation with statistics
- Temperature validation within physical bounds (-10°C to 60°C)
- Data source authorization and access control

**Core Functions:**
- `register-station`: Add weather stations with geolocation
- `submit-reading`: Submit temperature data with QC validation
- `authorize-source`: Manage authorized data providers
- `get-hourly-aggregate`: Retrieve aggregated hourly statistics

### 2. Duration-Exceedance Contract (`duration-exceedance.clar`)
**336 lines** - Heat threshold monitoring and tracking

This contract monitors temperature readings against city-specific critical thresholds and tracks cumulative heat stress-hours for parametric trigger evaluation.

**Key Features:**
- City-specific threshold configuration (critical + warning levels)
- Monitoring period management (seasonal tracking)
- Hourly exceedance detection and recording
- Cumulative stress-hour accumulation
- Daily and period-level summaries
- Breach detection and alerting

**Core Functions:**
- `register-city`: Configure city thresholds and metadata
- `create-monitoring-period`: Define monitoring windows
- `record-hourly-temperature`: Log temperatures and check exceedances
- `get-cumulative-stress`: Retrieve accumulated stress-hours
- `is-threshold-breached`: Check if payout triggers are met

### 3. Relief-Payouts Contract (`relief-payouts.clar`)
**344 lines** - Automated payout calculation and distribution

The payout engine implements a four-tier parametric curve that automatically calculates and distributes relief payments when cumulative heat stress-hours breach defined thresholds.

**Key Features:**
- Beneficiary registration and management
- Four-tier payout curve (24h/48h/72h/120h thresholds)
- Automated payout calculations (100/250/500/1000 STX)
- Payout pool funding and balance tracking
- Duplicate payment prevention
- Comprehensive payout history

**Core Functions:**
- `register-beneficiary`: Enroll relief recipients
- `fund-pool`: Add funds to period-specific pools
- `process-payout`: Execute automatic payments
- `calculate-payout-amount`: Determine payout from stress-hours

## Parametric Insurance Model

The system uses objective, verifiable weather data to trigger automatic payments:

**Payout Tiers:**
- **Tier 1**: 24+ stress-hours → 100 STX
- **Tier 2**: 48+ stress-hours → 250 STX
- **Tier 3**: 72+ stress-hours → 500 STX
- **Tier 4**: 120+ stress-hours → 1,000 STX

**Benefits:**
- Rapid payouts without claims processing
- Transparent on-chain calculations
- No disputes over damage assessments
- Predictable payout curves

## Data Flow

1. **Data Collection**: Authorized sources submit WBGT readings to met-oracle
2. **Quality Control**: Readings validated and aggregated hourly
3. **Threshold Monitoring**: Duration-exceedance compares readings to city thresholds
4. **Stress Accumulation**: Exceedance hours accumulated throughout monitoring period
5. **Automatic Payouts**: Relief-payouts calculates and distributes payments when thresholds breach

## Security Features

- Owner-only administrative functions
- Authorization controls for data sources and reporters
- Duplicate submission prevention
- Pool balance verification before payouts
- Active/inactive state management for all entities
- Comprehensive error handling

## Testing

All contracts pass `clarinet check` validation with proper Clarity syntax.

**Validation Results:**
- ✔ 3 contracts checked
- met-oracle.clar: 265 lines
- duration-exceedance.clar: 336 lines  
- relief-payouts.clar: 344 lines

## Use Cases

- Municipal heat emergency response programs
- Community-based mutual aid organizations
- Vulnerable population protection initiatives
- Climate adaptation insurance products
- Heat-health preparedness systems

## Technical Notes

- All temperature values stored as integers (Celsius × 10) for precision
- Timestamps use Unix epoch seconds
- STX amounts in microSTX (1 STX = 1,000,000 microSTX)
- No cross-contract calls - independent contracts for simplicity
- Map-based storage for efficient lookups
- Indexed queries for historical data retrieval

## Contract Statistics

**Total Lines of Code: 945**
- met-oracle: 265 lines
- duration-exceedance: 336 lines
- relief-payouts: 344 lines

**Public Functions: 33**
- Met-oracle: 6 public, 7 read-only
- Duration-exceedance: 6 public, 9 read-only
- Relief-payouts: 7 public, 8 read-only

## Deployment Considerations

1. Deploy met-oracle first for data foundation
2. Configure city thresholds in duration-exceedance
3. Register beneficiaries in relief-payouts
4. Fund payout pools before monitoring periods
5. Authorize data sources and reporters
6. Create monitoring periods aligned with heat seasons

## Future Enhancements

- Multi-city aggregation for regional statistics
- Historical trend analysis functions
- Adjustable payout curves per city
- Integration with external weather APIs
- Emergency override mechanisms
- Graduated payout scaling within tiers
