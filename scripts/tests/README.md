# Installation Sanity Checks

This directory contains tools to verify that your installation is working correctly. These tests help ensure that all services are properly configured and can communicate with each other.

## Available Tests

### Connectivity Tests

- `test-db-connection.js`: Tests network connectivity between n8n and other services in the Docker network
  - Tests ping, TCP, and HTTP connectivity
  - Performs specific tests for database services
  - Provides a detailed report grouped by service category

### Installation Verification

- `run-sanity-checks.sh`: A comprehensive script that verifies your entire installation
  - Checks if Docker and Docker Compose are installed
  - Verifies that the internal Docker network exists
  - Confirms all required services are running
  - Runs connectivity tests between services
  - Validates environment configuration

## Running the Tests

### Full Installation Verification

To run a complete verification of your installation:

```bash
./tests/run-sanity-checks.sh
```

This will check all aspects of your installation and provide a detailed report.

### Connectivity Tests Only

To run only the connectivity tests between services:

```bash
docker cp tests/test-db-connection.js n8n:/tmp/test-db-connection.js
docker exec n8n node /tmp/test-db-connection.js
```

## Interpreting Results

The tests will provide color-coded output:

- ✅ Green: Test passed successfully
- ❌ Red: Test failed

If any tests fail, the script will provide guidance on how to resolve the issues.

## Adding New Tests

When adding new services to your stack, consider updating the test scripts to include them:

1. Add the new service to the `services` array in `test-db-connection.js`
2. Add the service name to the `REQUIRED_SERVICES` array in `run-sanity-checks.sh`

## Troubleshooting

If services can't connect to each other, check:

1. All services are running (`docker ps`)
2. All services are on the same Docker network (`docker network inspect internal`)
3. Environment variables are correctly set
4. No firewall rules are blocking connections
