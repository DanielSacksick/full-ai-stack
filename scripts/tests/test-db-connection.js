/**
 * Comprehensive connectivity test script for Docker services
 * 
 * This script tests connectivity between n8n and other services in the Docker network.
 * It performs ping, TCP, and HTTP connectivity tests for each service.
 * It also tests bidirectional connectivity between specific service pairs:
 * - flowise <-> n8n
 * - qdrant <-> n8n
 * - searxng <-> n8n
 * 
 * Usage: Run this script from within the n8n container:
 * docker exec n8n node /tmp/test-db-connection.js
 */

const { exec } = require('child_process');
const net = require('net');
const os = require('os');

// Terminal colors for better output
const colors = {
  reset: '\x1b[0m',
  red: '\x1b[31m',
  green: '\x1b[32m',
  yellow: '\x1b[33m',
  blue: '\x1b[34m',
  magenta: '\x1b[35m',
  cyan: '\x1b[36m',
  white: '\x1b[37m'
};

// Service definitions with their hostnames, ports, and expected responses
const services = [
  { 
    name: 'postgres (Supabase)', 
    host: 'postgres', 
    port: 5432,
    description: 'PostgreSQL database for Supabase',
    category: 'database'
  },
  { 
    name: 'flowise', 
    host: 'flowise', 
    port: 3001,
    description: 'Flowise AI workflow automation',
    category: 'ai',
    httpPath: '/',
    expectedStatus: [200]
  },
  { 
    name: 'open-webui', 
    host: 'open-webui', 
    port: 8080,
    description: 'Web UI for Ollama models',
    category: 'ai',
    httpPath: '/',
    expectedStatus: [200]
  },
  { 
    name: 'searxng', 
    host: 'searxng', 
    port: 8080,
    description: 'Privacy-respecting metasearch engine',
    category: 'search',
    httpPath: '/',
    expectedStatus: [200]
  },
  { 
    name: 'redis', 
    host: 'redis', 
    port: 6379,
    description: 'In-memory data structure store',
    category: 'database'
  },
  { 
    name: 'qdrant', 
    host: 'qdrant', 
    port: 6333,
    description: 'Vector similarity search engine',
    category: 'database',
    httpPath: '/',
    expectedStatus: [200]
  },
  { 
    name: 'supabase-rest', 
    host: 'supabase-rest', 
    port: 3000,
    description: 'Supabase REST API',
    category: 'supabase',
    httpPath: '/',
    expectedStatus: [200] // PostgREST now returns 200 for root path
  },
  { 
    name: 'supabase-meta', 
    host: 'meta', 
    port: 8080,
    description: 'Supabase metadata service',
    category: 'supabase',
    httpPath: '/',
    expectedStatus: [200]
  },
  { 
    name: 'supabase-studio', 
    host: 'supabase-studio', 
    port: 3000,
    description: 'Supabase Studio UI',
    category: 'supabase',
    httpPath: '/',
    expectedStatus: [200, 307] // 307 is a redirect
  }
];

// Function to test TCP connection to a host:port
function testTcpConnection(host, port) {
  return new Promise((resolve, reject) => {
    const socket = new net.Socket();
    const timeout = 2000; // 2 seconds timeout
    
    // Set timeout handler
    socket.setTimeout(timeout);
    socket.on('timeout', () => {
      socket.destroy();
      reject(new Error(`Connection to ${host}:${port} timed out after ${timeout}ms`));
    });
    
    // Handle connection
    socket.connect(port, host, () => {
      resolve(true);
      socket.end();
    });
    
    // Handle errors
    socket.on('error', (err) => {
      reject(err);
    });
  });
}

// Function to ping a host
function pingHost(host) {
  return new Promise((resolve, reject) => {
    exec(`ping -c 1 -W 2 ${host}`, (error, stdout, stderr) => {
      if (error) {
        reject(new Error(`Ping to ${host} failed: ${stderr || error.message}`));
        return;
      }
      resolve(stdout);
    });
  });
}

// Function to test HTTP connection using Node.js http/https modules
function testHttpConnection(host, port, path = '/') {
  return new Promise((resolve, reject) => {
    const protocol = port === 443 ? 'https' : 'http';
    const http = require(protocol);
    
    const options = {
      hostname: host,
      port: port,
      path: path,
      method: 'GET',
      timeout: 2000, // 2 seconds timeout
      headers: {
        'User-Agent': 'n8n-connectivity-test'
      }
    };
    
    const req = http.request(options, (res) => {
      resolve(res.statusCode);
    });
    
    req.on('error', (err) => {
      reject(new Error(`HTTP request to ${protocol}://${host}:${port}${path} failed: ${err.message}`));
    });
    
    req.on('timeout', () => {
      req.destroy();
      reject(new Error(`HTTP request to ${protocol}://${host}:${port}${path} timed out after 2000ms`));
    });
    
    req.end();
  });
}

// Function to test bidirectional connectivity between two services
async function testBidirectionalConnectivity(service1, service2) {
  console.log(`\n${colors.cyan}=== Testing bidirectional connectivity between ${service1.name} and ${service2.name} ===${colors.reset}`);
  
  const results = {
    forward: { success: true, errors: [] },
    reverse: { success: true, errors: [] }
  };
  
  // Test forward direction (service1 -> service2)
  console.log(`${colors.yellow}Testing ${service1.name} -> ${service2.name}:${colors.reset}`);
  
  // Ping test
  try {
    await pingHost(service2.host);
    console.log(formatTestResult(true, `Ping from ${service1.host} to ${service2.host} successful`));
  } catch (err) {
    console.error(formatTestResult(false, `Ping from ${service1.host} to ${service2.host} failed: ${err.message}`));
    results.forward.success = false;
    results.forward.errors.push(`Ping failed: ${err.message}`);
  }
  
  // TCP test
  try {
    await testTcpConnection(service2.host, service2.port);
    console.log(formatTestResult(true, `TCP connection from ${service1.host} to ${service2.host}:${service2.port} successful`));
  } catch (err) {
    console.error(formatTestResult(false, `TCP connection from ${service1.host} to ${service2.host}:${service2.port} failed: ${err.message}`));
    results.forward.success = false;
    results.forward.errors.push(`TCP connection failed: ${err.message}`);
  }
  
  // HTTP test if applicable
  if (service2.httpPath) {
    try {
      const statusCode = await testHttpConnection(service2.host, service2.port, service2.httpPath);
      const isExpectedStatus = service2.expectedStatus ? service2.expectedStatus.includes(statusCode) : statusCode < 500;
      
      if (isExpectedStatus) {
        console.log(formatTestResult(true, `HTTP connection from ${service1.host} to ${service2.host}:${service2.port} returned status code: ${statusCode}`));
      } else {
        console.log(formatTestResult(false, `HTTP connection from ${service1.host} to ${service2.host}:${service2.port} returned unexpected status code: ${statusCode}`));
        results.forward.success = false;
        results.forward.errors.push(`HTTP connection returned unexpected status code: ${statusCode}`);
      }
    } catch (err) {
      console.error(formatTestResult(false, `HTTP connection from ${service1.host} to ${service2.host}:${service2.port} failed: ${err.message}`));
      results.forward.success = false;
      results.forward.errors.push(`HTTP connection failed: ${err.message}`);
    }
  }
  
  // Test reverse direction (service2 -> service1)
  console.log(`\n${colors.yellow}Testing ${service2.name} -> ${service1.name}:${colors.reset}`);
  
  // Ping test
  try {
    await pingHost(service1.host);
    console.log(formatTestResult(true, `Ping from ${service2.host} to ${service1.host} successful`));
  } catch (err) {
    console.error(formatTestResult(false, `Ping from ${service2.host} to ${service1.host} failed: ${err.message}`));
    results.reverse.success = false;
    results.reverse.errors.push(`Ping failed: ${err.message}`);
  }
  
  // TCP test
  try {
    await testTcpConnection(service1.host, service1.port);
    console.log(formatTestResult(true, `TCP connection from ${service2.host} to ${service1.host}:${service1.port} successful`));
  } catch (err) {
    console.error(formatTestResult(false, `TCP connection from ${service2.host} to ${service1.host}:${service1.port} failed: ${err.message}`));
    results.reverse.success = false;
    results.reverse.errors.push(`TCP connection failed: ${err.message}`);
  }
  
  // HTTP test if applicable
  if (service1.httpPath) {
    try {
      const statusCode = await testHttpConnection(service1.host, service1.port, service1.httpPath);
      const isExpectedStatus = service1.expectedStatus ? service1.expectedStatus.includes(statusCode) : statusCode < 500;
      
      if (isExpectedStatus) {
        console.log(formatTestResult(true, `HTTP connection from ${service2.host} to ${service1.host}:${service1.port} returned status code: ${statusCode}`));
      } else {
        console.log(formatTestResult(false, `HTTP connection from ${service2.host} to ${service1.host}:${service1.port} returned unexpected status code: ${statusCode}`));
        results.reverse.success = false;
        results.reverse.errors.push(`HTTP connection returned unexpected status code: ${statusCode}`);
      }
    } catch (err) {
      console.error(formatTestResult(false, `HTTP connection from ${service2.host} to ${service1.host}:${service1.port} failed: ${err.message}`));
      results.reverse.success = false;
      results.reverse.errors.push(`HTTP connection failed: ${err.message}`);
    }
  }
  
  // Return overall results
  return {
    success: results.forward.success && results.reverse.success,
    forward: results.forward,
    reverse: results.reverse
  };
}

// Function to test Redis connection
function testRedisConnection() {
  return new Promise((resolve, reject) => {
    try {
      // Simple command-based check for Redis
      exec('echo PING | nc redis 6379', (error, stdout, stderr) => {
        if (error) {
          reject(new Error(`Redis command test failed: ${stderr || error.message}`));
          return;
        }
        if (stdout.includes('+PONG')) {
          resolve(true);
        } else {
          reject(new Error(`Redis did not respond with PONG: ${stdout}`));
        }
      });
    } catch (err) {
      reject(err);
    }
  });
}

// Function to format test results
function formatTestResult(success, message) {
  return success ? 
    `${colors.green}✓${colors.reset} ${message}` : 
    `${colors.red}✗${colors.reset} ${message}`;
}

// Main function to run all tests
async function runConnectivityTests() {
  // Get container hostname
  const hostname = os.hostname();
  
  console.log(`${colors.cyan}=== Docker Services Connectivity Test ===${colors.reset}`);
  console.log(`${colors.cyan}Test started at: ${new Date().toISOString()}${colors.reset}`);
  console.log(`${colors.cyan}Running from container: ${hostname}${colors.reset}`);
  console.log(`${colors.cyan}Testing connectivity to other services...\n${colors.reset}`);
  
  // Results tracking
  const results = {
    total: 0,
    success: 0,
    failed: 0,
    byCategory: {}
  };
  
  // Test PostgreSQL connection if pg module is available
  try {
    const { Client } = require('pg');
    console.log(`${colors.yellow}PostgreSQL module is available, testing database connection...${colors.reset}`);
    
    const client = new Client({
      host: process.env.DB_POSTGRESDB_HOST || 'postgres',
      port: 5432,
      database: process.env.DB_POSTGRESDB_DATABASE || 'postgres',
      user: process.env.DB_POSTGRESDB_USER || 'postgres',
      password: process.env.DB_POSTGRESDB_PASSWORD,
      connectionTimeoutMillis: 5000
    });
    
    await client.connect();
    console.log(formatTestResult(true, 'Successfully connected to PostgreSQL database!'));
    results.success++;
    results.total++;
    
    // Test a simple query
    const result = await client.query('SELECT current_database() as db_name, current_user as user_name, version();');
    console.log(`${colors.cyan}Database information:${colors.reset}`);
    console.log(result.rows[0]);
    
    await client.end();
  } catch (err) {
    if (err.code === 'MODULE_NOT_FOUND') {
      console.log(`${colors.yellow}PostgreSQL module not available, skipping database connection test.${colors.reset}`);
    } else {
      console.error(formatTestResult(false, `Error connecting to PostgreSQL database: ${err.message}`));
      results.failed++;
      results.total++;
    }
  }
  
  console.log(`
${colors.cyan}=== Testing network connectivity to all services ===${colors.reset}`);
  
  // Group services by category for better reporting
  const servicesByCategory = {};
  services.forEach(service => {
    if (!servicesByCategory[service.category]) {
      servicesByCategory[service.category] = [];
    }
    servicesByCategory[service.category].push(service);
  });
  
  // Test each category of services
  for (const [category, categoryServices] of Object.entries(servicesByCategory)) {
    console.log(`
${colors.magenta}Category: ${category.toUpperCase()}${colors.reset}`);
    
    // Initialize category results
    results.byCategory[category] = { total: 0, success: 0, failed: 0 };
    
    // Test each service in this category
    for (const service of categoryServices) {
      console.log(`
${colors.yellow}Testing ${service.name} (${service.host}:${service.port})${colors.reset}`);
      console.log(`${colors.cyan}Description: ${service.description}${colors.reset}`);
      
      let serviceSuccess = true;
      
      // Test ping
      try {
        await pingHost(service.host);
        console.log(formatTestResult(true, `Ping to ${service.host} successful`));
      } catch (err) {
        console.error(formatTestResult(false, `Ping to ${service.host} failed: ${err.message}`));
        serviceSuccess = false;
      }
      
      // Test TCP connection
      try {
        await testTcpConnection(service.host, service.port);
        console.log(formatTestResult(true, `TCP connection to ${service.host}:${service.port} successful`));
      } catch (err) {
        console.error(formatTestResult(false, `TCP connection to ${service.host}:${service.port} failed: ${err.message}`));
        serviceSuccess = false;
      }
      
      // Special test for Redis
      if (service.host === 'redis') {
        try {
          await testRedisConnection();
          console.log(formatTestResult(true, `Redis PING command successful`));
        } catch (err) {
          console.error(formatTestResult(false, `Redis PING command failed: ${err.message}`));
          serviceSuccess = false;
        }
      }
      
      // For HTTP services, test HTTP connection
      if (service.httpPath) {
        try {
          const statusCode = await testHttpConnection(service.host, service.port, service.httpPath);
          const isExpectedStatus = service.expectedStatus ? service.expectedStatus.includes(statusCode) : statusCode < 500;
          
          if (isExpectedStatus) {
            console.log(formatTestResult(true, `HTTP connection to ${service.host}:${service.port} returned status code: ${statusCode}`));
          } else {
            console.log(formatTestResult(false, `HTTP connection to ${service.host}:${service.port} returned unexpected status code: ${statusCode}`));
            serviceSuccess = false;
          }
        } catch (err) {
          console.error(formatTestResult(false, `HTTP connection to ${service.host}:${service.port} failed: ${err.message}`));
          serviceSuccess = false;
        }
      }
      
      // Update results
      results.total++;
      results.byCategory[category].total++;
      
      if (serviceSuccess) {
        results.success++;
        results.byCategory[category].success++;
      } else {
        results.failed++;
        results.byCategory[category].failed++;
      }
    }
  }
  
  // Test bidirectional connectivity between specific service pairs
  console.log(`
${colors.cyan}=== Testing bidirectional connectivity between services ===${colors.reset}`);
  
  // Find services by name
  const n8nService = { name: 'n8n', host: 'n8n', port: 5678, httpPath: '/', expectedStatus: [200, 302] };
  const flowiseService = services.find(s => s.name === 'flowise');
  const qdrantService = services.find(s => s.name === 'qdrant');
  const searxngService = services.find(s => s.name === 'searxng');
  
  // Track bidirectional test results
  const bidirectionalResults = {
    total: 0,
    success: 0,
    failed: 0
  };
  
  // Test flowise <-> n8n
  if (flowiseService) {
    const flowiseN8nResult = await testBidirectionalConnectivity(flowiseService, n8nService);
    bidirectionalResults.total++;
    if (flowiseN8nResult.success) {
      bidirectionalResults.success++;
    } else {
      bidirectionalResults.failed++;
    }
  } else {
    console.log(`${colors.yellow}Flowise service not found in service list, skipping bidirectional test with n8n${colors.reset}`);
  }
  
  // Test qdrant <-> n8n
  if (qdrantService) {
    const qdrantN8nResult = await testBidirectionalConnectivity(qdrantService, n8nService);
    bidirectionalResults.total++;
    if (qdrantN8nResult.success) {
      bidirectionalResults.success++;
    } else {
      bidirectionalResults.failed++;
    }
  } else {
    console.log(`${colors.yellow}Qdrant service not found in service list, skipping bidirectional test with n8n${colors.reset}`);
  }
  
  // Test searxng <-> n8n
  if (searxngService) {
    const searxngN8nResult = await testBidirectionalConnectivity(searxngService, n8nService);
    bidirectionalResults.total++;
    if (searxngN8nResult.success) {
      bidirectionalResults.success++;
    } else {
      bidirectionalResults.failed++;
    }
  } else {
    console.log(`${colors.yellow}Searxng service not found in service list, skipping bidirectional test with n8n${colors.reset}`);
  }

  // Print summary
  console.log(`
${colors.cyan}=== Connectivity Test Summary ===${colors.reset}`);
  console.log(`${colors.cyan}Test completed at: ${new Date().toISOString()}${colors.reset}`);
  console.log(`${colors.cyan}Total services tested: ${results.total}${colors.reset}`);
  console.log(`${colors.green}Successful connections: ${results.success}${colors.reset}`);
  console.log(`${colors.red}Failed connections: ${results.failed}${colors.reset}`);
  
  // Bidirectional test summary
  console.log(`
${colors.cyan}Bidirectional connectivity test results:${colors.reset}`);
  console.log(`${colors.cyan}Total bidirectional tests: ${bidirectionalResults.total}${colors.reset}`);
  console.log(`${colors.green}Successful bidirectional tests: ${bidirectionalResults.success}${colors.reset}`);
  console.log(`${colors.red}Failed bidirectional tests: ${bidirectionalResults.failed}${colors.reset}`);
  
  // Category summary
  console.log(`
${colors.cyan}Results by category:${colors.reset}`);
  for (const [category, categoryResults] of Object.entries(results.byCategory)) {
    const successRate = (categoryResults.success / categoryResults.total * 100).toFixed(1);
    console.log(`${colors.magenta}${category.toUpperCase()}:${colors.reset} ${successRate}% success (${categoryResults.success}/${categoryResults.total})`);
  }
  
  console.log(`
${colors.yellow}If all services show successful connections, your Docker network is properly configured.${colors.reset}`);
  console.log(`${colors.yellow}For failed connections, check that the service is running and properly configured in the Docker network.${colors.reset}`);
  
  // Return exit code based on success rate
  process.exitCode = results.failed > 0 ? 1 : 0;
}

// Run the tests
runConnectivityTests();
