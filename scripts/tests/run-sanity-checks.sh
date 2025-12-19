#!/bin/bash

# Run: "chmod +x ./tests/run-sanity-checks.sh"
# And: "./tests/run-sanity-checks.sh"

# --- Global Variables & Setup ---
GREEN="\033[0;32m"
RED="\033[0;31m"
YELLOW="\033[0;33m"
BLUE="\033[0;34m"
NC="\033[0m" # No Color

# Set default timeouts if not provided externally
: ${CONNECT_TIMEOUT:=10}
: ${MAX_TIME:=30}

# Array to store detailed results for JSON report. Format: "name|status|details"
declare -a DETAILED_RESULTS=()
# Array to track overall success/failure (0=Success, 1=Failure)
declare -a OVERALL_RESULTS=()
# Array to store names of running services, populated later
declare -a RUNNING_SERVICES=()

# --- Helper Functions Definition ---

# Helper function to check if a service name exists in the RUNNING_SERVICES array
# Usage: is_running "<service_name>"
# Returns 0 if running, 1 otherwise.
is_running() {
    local service_name="$1"
    # Use exact match for container name
    if docker ps --format '{{.Names}}' | grep -q "^${service_name}$"; then
        return 0 # Service is running
    fi
    return 1 # Not found, service is not running
}

# Function to check the status code of a URL
# Usage: check_url_status <service_name> <url> <expected_status_pattern> [container_name] [curl_options...]
check_url_status() {
    local service_name="$1"
    local url="$2"
    local expected_status_pattern="$3"
    local container_name="$4"
    shift 4 # Remove the first four arguments
    local curl_options=("$@") # Remaining arguments are curl options
    local status="error"
    local result_details=""
    local http_status
    local curl_cmd_display
    local cmd_inside_container

    # Build the base curl command array parts *with* timeout values substituted
    local base_curl_parts=("curl" "-s" "-L" "-o" "/dev/null" "-w" "%{http_code}" "--connect-timeout" "${CONNECT_TIMEOUT}" "--max-time" "${MAX_TIME}")
    # Combine base parts and options into a single command string for bash -c, quoting each part
    cmd_inside_container=$(printf "%q " "${base_curl_parts[@]}")
    for opt in "${curl_options[@]}"; do
        cmd_inside_container+=$(printf "%q " "$opt")
    done
    cmd_inside_container+=$(printf "%q" "$url") # Add URL at the end

    echo -e "${YELLOW}Checking ${service_name} status at ${url} (via ${container_name:-local}, attempt 1)...${NC}"

    if [[ -n "$container_name" ]]; then
        # Container execution logic
        if ! is_running "$container_name"; then
             echo -e "${YELLOW}⚠️ Skipping check for $service_name: Required container '$container_name' not running.${NC}"
             result_details="Skipped: Container '$container_name' not running."
             status="skipped"
             DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")
             return 1
        fi
        if ! docker exec "$container_name" which curl &> /dev/null; then
            echo -e "${RED}✗ Cannot run check for $service_name: 'curl' not found in container '$container_name'.${NC}"
            result_details="Skipped: 'curl' not found in container '$container_name'."
            status="skipped"
            DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")
            return 1
        fi
        curl_cmd_display="docker exec $container_name bash -c \"$cmd_inside_container\""
        # Execute command inside the container using bash -c
        http_status=$(docker exec "$container_name" bash -c "$cmd_inside_container" 2>&1)
        local exit_code=$?
    else
        # Local execution logic
        if ! command -v curl &> /dev/null; then
            echo -e "${RED}✗ Cannot run local check for $service_name: 'curl' command not found locally.${NC}"
            result_details="Skipped: 'curl' not found locally."
            status="skipped"
            DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")
            return 1
        fi
        curl_cmd_display="$cmd_inside_container"
        # Execute command locally using bash -c for consistency (though direct execution might also work)
        http_status=$(bash -c "$cmd_inside_container" 2>&1)
        local exit_code=$?
    fi

    # Process results (same as before)
    if [ $exit_code -ne 0 ]; then
        if [ $exit_code -eq 28 ]; then # Timeout
            status="error"
            result_details="Curl command timed out. Command: $curl_cmd_display"
        elif [ $exit_code -eq 126 ] || [ $exit_code -eq 127 ]; then # Command not executable or not found by bash -c
             status="error"
             result_details="Curl execution failed (bash -c exit code $exit_code). Command: $curl_cmd_display. Error: $http_status"
        else
            status="error"
            result_details="Curl command failed with exit code $exit_code. Command: $curl_cmd_display. Output: $http_status"
        fi
    elif [[ "$http_status" =~ $expected_status_pattern ]]; then
        status="success"
        result_details="Responded with expected status ${http_status}."
    else
        status="failed"
        result_details="Check failed. Expected pattern ${expected_status_pattern}, got ${http_status}."
    fi

    DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")

    if [ "$status" == "success" ]; then
        echo -e "${GREEN}✓ ${service_name} ${result_details}${NC}"
        return 0
    else
        echo -e "${RED}✗ ${service_name} ${result_details}${NC}"
        return 1
    fi
}

# Helper function to check if URL response contains specific text
# Usage: check_url_contains <service_name> <expected_text> <url> [container_name] [curl_options...]
check_url_contains() {
    local service_name="$1"
    local expected_text="$2"
    local url="$3"
    local container_name="$4"
    shift 4 # Remove the first four arguments
    local curl_options=("$@") # Remaining arguments are curl options
    local status="error"
    local result_details=""
    local response_content=""
    local curl_cmd_display
    local cmd_inside_container

    # Build the base curl command array parts *with* timeout values substituted
    local base_curl_parts=("curl" "-s" "-L" "--connect-timeout" "${CONNECT_TIMEOUT}" "--max-time" "${MAX_TIME}")
    # Combine base parts and options into a single command string for bash -c, quoting each part
    cmd_inside_container=$(printf "%q " "${base_curl_parts[@]}")
    for opt in "${curl_options[@]}"; do
        cmd_inside_container+=$(printf "%q " "$opt")
    done
    cmd_inside_container+=$(printf "%q" "$url") # Add URL at the end

    echo -e "${YELLOW}Checking ${service_name} response at ${url} (via ${container_name:-local}) for text '${expected_text}'...${NC}"

    if [[ -n "$container_name" ]]; then
        # Container execution logic
        if ! is_running "$container_name"; then
             echo -e "${YELLOW}⚠️ Skipping check for $service_name: Required container '$container_name' not running.${NC}"
             result_details="Skipped: Container '$container_name' not running."
             status="skipped"
             DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")
             return 1
        fi
        if ! docker exec "$container_name" which curl &> /dev/null; then
            echo -e "${RED}✗ Cannot run check for $service_name: 'curl' not found in container '$container_name'.${NC}"
            result_details="Skipped: 'curl' not found in container '$container_name'."
            status="skipped"
            DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")
            return 1
        fi
        curl_cmd_display="docker exec $container_name bash -c \"$cmd_inside_container\""
        # Execute command inside the container using bash -c
        response_content=$(docker exec "$container_name" bash -c "$cmd_inside_container" 2>&1)
        local exit_code=$?
    else
        # Local execution logic
        if ! command -v curl &> /dev/null; then
            echo -e "${RED}✗ Cannot run local check for $service_name: 'curl' command not found locally.${NC}"
            result_details="Skipped: 'curl' not found locally."
            status="skipped"
            DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")
            return 1
        fi
        curl_cmd_display="$cmd_inside_container"
        # Execute command locally using bash -c
        response_content=$(bash -c "$cmd_inside_container" 2>&1)
        local exit_code=$?
    fi

    # Process results (same as before)
    if [ $exit_code -ne 0 ]; then
        if [ $exit_code -eq 28 ]; then # Timeout
            status="error"
            result_details="Curl command timed out. Command: $curl_cmd_display"
        elif [ $exit_code -eq 126 ] || [ $exit_code -eq 127 ]; then # Command not executable or not found by bash -c
             status="error"
             result_details="Curl execution failed (bash -c exit code $exit_code). Command: $curl_cmd_display. Error: $response_content"
        else
            status="error"
            result_details="Curl command failed with exit code $exit_code. Command: $curl_cmd_display. Error: $(echo "$response_content" | head -n 1)"
        fi
    elif echo "$response_content" | grep -q -F "$expected_text"; then
        status="success"
        result_details="Response contained expected text '${expected_text}'."
    else
        status="failed"
        result_details="Response did not contain expected text '${expected_text}'. Response start: $(echo "$response_content" | head -c 200)"
    fi

    DETAILED_RESULTS+=("$(printf "%s|%s|%s" "${service_name}" "${status}" "${result_details}")")

    if [ "$status" == "success" ]; then
        echo -e "${GREEN}✓ ${service_name}: ${result_details}${NC}"
        return 0
    else
        echo -e "${RED}✗ ${service_name}: ${result_details}${NC}"
        return 1
    fi
}

# Helper function to add result code based on status
# Appends 0 for success/skipped, 1 for failed/error
append_overall_result() {
    local last_result_entry="${DETAILED_RESULTS[-1]}"
    local status_field=$(echo "$last_result_entry" | cut -d'|' -f2)
    if [[ "$status_field" == "failed" || "$status_field" == "error" ]]; then
        OVERALL_RESULTS+=(1)
    else
        OVERALL_RESULTS+=(0)
    fi
}

# --- Other Helper Functions (if any, define here) ---


# --- Service-Specific Check Functions ---
run_searxng_checks() {
    echo -e "\n${BLUE}--- SearXNG Checks ---${NC}"
    check_url_status "SearXNG HTTP" "http://${SEARXNG_HOSTNAME}" "200" "open-webui"
    append_overall_result $?
    check_url_contains "SearXNG Search Page" "search.html" "http://${SEARXNG_HOSTNAME}/search" "open-webui"
    append_overall_result $?
}

run_odoo_checks() {
    echo -e "\n${BLUE}--- Odoo Checks ---${NC}"
    # Check Odoo accessible via Caddy (HTTPS)
    # Target HTTPS directly to simplify diagnosis.
    # Add -k to allow insecure SSL connections.
    # Add --tlsv1.2 to specify TLS version, in case of negotiation issues.
    # Assumes ODOO_HOSTNAME is set in the environment.
    check_url_status "Odoo HTTPS" "https://${ODOO_HOSTNAME}" "200" "open-webui" "-k" "--tlsv1.2"
    append_overall_result $?
}

# --- Main Execution Logic ---
main() {
    echo -e "${YELLOW}=========================================${NC}"
    echo -e "${YELLOW}   Running Installation Sanity Checks   ${NC}"
    echo -e "${YELLOW}=========================================${NC}"
    echo

    # Check if Docker is running
    echo -e "${YELLOW}Checking if Docker is running...${NC}"
    if docker info > /dev/null 2>&1; then
        echo -e "${GREEN}✓ Docker is running${NC}"
    else
        echo -e "${RED}✗ Docker is not running. Please start Docker and try again.${NC}"
        exit 1
    fi

    # Check if Docker Compose is installed
    echo -e "\n${YELLOW}Checking if Docker Compose is installed...${NC}"
    if docker compose version > /dev/null 2>&1; then
        echo -e "${GREEN}✓ Docker Compose is installed${NC}"
    else
        echo -e "${RED}✗ Docker Compose is not installed. Please install Docker Compose and try again.${NC}"
        exit 1
    fi

    # Check if all required services are running and populate RUNNING_SERVICES
    echo -e "\n${YELLOW}Checking if all required services are running...${NC}"
    REQUIRED_SERVICES=("caddy" "postgres" "n8n" "redis" "qdrant" "neo4j" "searxng" "supabase-studio" "supabase-rest" "supabase-meta" "supabase-auth" "supabase-kong" "supabase-storage" "realtime-dev.supabase-realtime" "supabase-edge-functions" "ollama" "open-webui" "flowise" "keila" "superset_app" "call" "crawl4ai" "ollama-cloud-proxy" "pydantic-crawler" "odoo")
    MISSING_SERVICES=0
    RUNNING_SERVICES=() # Reset just in case

    for service in "${REQUIRED_SERVICES[@]}"; do
        if docker ps --format '{{.Names}}' | grep -q "^${service}$"; then
            echo -e "${GREEN}✓ $service is running${NC}"
            RUNNING_SERVICES+=("$service")
        else
            echo -e "${RED}✗ $service is not running${NC}"
            MISSING_SERVICES=$((MISSING_SERVICES+1))
        fi
    done

    if [ $MISSING_SERVICES -gt 0 ]; then
        echo -e "\n${RED}$MISSING_SERVICES required services are not running.${NC}"
        echo -e "${YELLOW}Try running: make up${NC}"
        # Optionally exit if core services are missing
        # exit 1 # Commented out for now to allow partial tests
    fi

    # Read variables from .env file safely
    ENV_FILE="$(dirname "$0")/../.env"
    if [ -f "$ENV_FILE" ]; then
        echo -e "\n${YELLOW}Sourcing environment variables from .env file...${NC}"
        set -a # Automatically export all variables subsequently defined
        # Source the .env file, ignoring errors from lines that aren't valid assignments
        # shellcheck disable=SC1090
        source "$ENV_FILE" > /dev/null 2>&1 || true
        set +a # Stop automatically exporting variables
        echo -e "${GREEN}✓ Environment variables sourced.${NC}"
        # Check for essential variables needed later
        if [ -z "${SUPABASE_HOSTNAME}" ] || [ -z "${ANON_KEY}" ]; then
            echo -e "${RED}✗ Essential variables (SUPABASE_HOSTNAME, ANON_KEY) missing in .env. Some tests may fail.${NC}"
        fi
    else
        echo -e "\n${RED}✗ .env file not found at $ENV_FILE. Cannot retrieve environment variables. Many tests will fail.${NC}"
        # Optionally exit if .env is critical
        # exit 1
    fi

    # --- Caddy Responsiveness Test --- #
    echo -e "\n${YELLOW}CATEGORY: REVERSE PROXY (Caddy)${NC}"
    if is_running "caddy" && is_running "open-webui"; then
        if [ -n "${SUPABASE_HOSTNAME}" ]; then
            # Use open-webui (as it has curl) to test Caddy routing
            # -k ignores self-signed cert issues
            echo -e "${YELLOW}Testing HTTPS reachability for https://${SUPABASE_HOSTNAME} via Caddy...${NC}"
            check_url_status "Caddy HTTPS Route (${SUPABASE_HOSTNAME})" "https://${SUPABASE_HOSTNAME}/" "^(200|307|404)$" "open-webui" -k
            append_overall_result # Append result based on status
        else
            echo -e "${YELLOW}⚠️ SUPABASE_HOSTNAME not set in .env, skipping Caddy responsiveness test.${NC}"
            DETAILED_RESULTS+=("Caddy HTTPS Route|skipped|SUPABASE_HOSTNAME not set")
            OVERALL_RESULTS+=(0) # Skipped is not a failure here
        fi
    else
         echo -e "${YELLOW}⚠️ Caddy or open-webui not running, skipping Caddy responsiveness test.${NC}"
         DETAILED_RESULTS+=("Caddy HTTPS Route|skipped|Required container not running")
         OVERALL_RESULTS+=(0) # Skipped is not a failure here
    fi
    # --- End Caddy Test --- #

    # --- New Service Health Checks --- #
    echo -e "\n${YELLOW}CATEGORY: CORE SERVICES HEALTH${NC}"

    # --- Ollama Health Check --- #
    echo -e "\n${BLUE}--- Testing Ollama ---${NC}"
    if is_running "ollama"; then
        OLLAMA_INTERNAL_URL="${OLLAMA_INTERNAL_URL:-http://ollama:11434}" # Default if not set
        check_url_status "Ollama API Reachable" "${OLLAMA_INTERNAL_URL}/api/tags" "^200$" "open-webui" # Try via open-webui
        append_overall_result

        # Optional: Check for specific model (requires ollama cli in container)
        echo -e "${YELLOW}Checking for 'tinyllama' model in Ollama (optional)...${NC}"
        if docker exec ollama ollama list > /dev/null 2>&1; then
            if docker exec ollama ollama list | grep -q "tinyllama"; then
                 echo -e "${GREEN}✓ Ollama has 'tinyllama' model listed.${NC}"
                 DETAILED_RESULTS+=("Ollama Model (tinyllama)|success|Model found")
                 OVERALL_RESULTS+=(0)
            else
                 echo -e "${YELLOW}ℹ️ Ollama service running, but 'tinyllama' model not found (this is optional).${NC}"
                 DETAILED_RESULTS+=("Ollama Model (tinyllama)|skipped|Model not found (optional)")
                 OVERALL_RESULTS+=(0) # Optional, so not a failure
            fi
        else
            echo -e "${YELLOW}ℹ️ Could not check Ollama models: 'ollama list' command failed or is not available in the container.${NC}"
            DETAILED_RESULTS+=("Ollama Model (tinyllama)|skipped|'ollama list' failed")
            OVERALL_RESULTS+=(0) # Optional check failed, not overall failure
        fi
    else
        echo -e "${YELLOW}ℹ️ ollama container is not running, skipping Ollama tests.${NC}"
        DETAILED_RESULTS+=("Ollama API Reachable|skipped|Container not running")
        DETAILED_RESULTS+=("Ollama Model (tinyllama)|skipped|Container not running")
        OVERALL_RESULTS+=(0) # Skipped is not a failure here
        OVERALL_RESULTS+=(0)
    fi

    # --- Qdrant Health Check --- #
    echo -e "\n${BLUE}--- Testing Qdrant ---${NC}"
    if is_running "qdrant"; then
        QDRANT_INTERNAL_URL="http://qdrant:6333"
        check_url_status "Qdrant Ready" "${QDRANT_INTERNAL_URL}/readyz" "^200$" "open-webui" # Try via open-webui
        append_overall_result
        check_url_status "Qdrant Cluster" "${QDRANT_INTERNAL_URL}/cluster" "^200$" "open-webui" # Try via open-webui
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ qdrant container is not running, skipping Qdrant tests.${NC}"
        DETAILED_RESULTS+=("Qdrant Ready|skipped|Container not running")
        DETAILED_RESULTS+=("Qdrant Cluster|skipped|Container not running")
        OVERALL_RESULTS+=(0) # Skipped is not a failure here
        OVERALL_RESULTS+=(0)
    fi
    # --- END New Service Health Checks --- #

    # --- Neo4j Health Check --- #
    echo -e "\n${BLUE}--- Testing Neo4j ---${NC}"
    if is_running "neo4j"; then
        NEO4J_INTERNAL_URL="http://neo4j:7474"
        check_url_status "Neo4j HTTP Interface" "${NEO4J_INTERNAL_URL}/" "^200$" "open-webui"
        append_overall_result
        check_url_status "Neo4j Browser" "${NEO4J_INTERNAL_URL}/browser/" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ neo4j container is not running, skipping Neo4j tests.${NC}"
        DETAILED_RESULTS+=("Neo4j HTTP Interface|skipped|Container not running")
        DETAILED_RESULTS+=("Neo4j Browser|skipped|Container not running")
        OVERALL_RESULTS+=(0)
        OVERALL_RESULTS+=(0)
    fi

    # --- Flowise Health Check --- #
    echo -e "\n${BLUE}--- Testing Flowise ---${NC}"
    if is_running "flowise"; then
        FLOWISE_INTERNAL_URL="http://flowise:3001"
        check_url_status "Flowise API" "${FLOWISE_INTERNAL_URL}/api/v1/ping" "^200$" "open-webui"
        append_overall_result
        check_url_status "Flowise UI" "${FLOWISE_INTERNAL_URL}/" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ flowise container is not running, skipping Flowise tests.${NC}"
        DETAILED_RESULTS+=("Flowise API|skipped|Container not running")
        DETAILED_RESULTS+=("Flowise UI|skipped|Container not running")
        OVERALL_RESULTS+=(0)
        OVERALL_RESULTS+=(0)
    fi

    # --- Keila Health Check --- #
    echo -e "\n${BLUE}--- Testing Keila ---${NC}"
    if is_running "keila"; then
        KEILA_INTERNAL_URL="http://keila:4000"
        check_url_status "Keila Health" "${KEILA_INTERNAL_URL}/health" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ keila container is not running, skipping Keila tests.${NC}"
        DETAILED_RESULTS+=("Keila Health|skipped|Container not running")
        OVERALL_RESULTS+=(0)
    fi

    # --- Superset Health Check --- #
    echo -e "\n${BLUE}--- Testing Superset ---${NC}"
    if is_running "superset_app"; then
        SUPERSET_INTERNAL_URL="http://superset:8088"
        check_url_status "Superset Health" "${SUPERSET_INTERNAL_URL}/health" "^200$" "open-webui"
        append_overall_result
        check_url_status "Superset Login" "${SUPERSET_INTERNAL_URL}/login/" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ superset_app container is not running, skipping Superset tests.${NC}"
        DETAILED_RESULTS+=("Superset Health|skipped|Container not running")
        DETAILED_RESULTS+=("Superset Login|skipped|Container not running")
        OVERALL_RESULTS+=(0)
        OVERALL_RESULTS+=(0)
    fi

    # --- Call (Next.js) Health Check --- #
    echo -e "\n${BLUE}--- Testing Call Application ---${NC}"
    if is_running "call"; then
        CALL_INTERNAL_URL="http://call:3000"
        check_url_status "Call App Health" "${CALL_INTERNAL_URL}/" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ call container is not running, skipping Call app tests.${NC}"
        DETAILED_RESULTS+=("Call App Health|skipped|Container not running")
        OVERALL_RESULTS+=(0)
    fi

    # --- Crawl4AI Health Check --- #
    echo -e "\n${BLUE}--- Testing Crawl4AI ---${NC}"
    if is_running "crawl4ai"; then
        CRAWL4AI_INTERNAL_URL="http://crawl4ai:11235"
        check_url_status "Crawl4AI Health" "${CRAWL4AI_INTERNAL_URL}/health" "^200$" "open-webui"
        append_overall_result
        check_url_status "Crawl4AI API" "${CRAWL4AI_INTERNAL_URL}/docs" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ crawl4ai container is not running, skipping Crawl4AI tests.${NC}"
        DETAILED_RESULTS+=("Crawl4AI Health|skipped|Container not running")
        DETAILED_RESULTS+=("Crawl4AI API|skipped|Container not running")
        OVERALL_RESULTS+=(0)
        OVERALL_RESULTS+=(0)
    fi

    # --- Ollama Cloud Proxy Health Check --- #
    echo -e "\n${BLUE}--- Testing Ollama Cloud Proxy ---${NC}"
    if is_running "ollama-cloud-proxy"; then
        PROXY_INTERNAL_URL="http://ollama-cloud-proxy:11435"
        check_url_status "Ollama Proxy Health" "${PROXY_INTERNAL_URL}/health" "^200$" "open-webui"
        append_overall_result
        check_url_status "Ollama Proxy Models" "${PROXY_INTERNAL_URL}/v1/models" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ ollama-cloud-proxy container is not running, skipping Proxy tests.${NC}"
        DETAILED_RESULTS+=("Ollama Proxy Health|skipped|Container not running")
        DETAILED_RESULTS+=("Ollama Proxy Models|skipped|Container not running")
        OVERALL_RESULTS+=(0)
        OVERALL_RESULTS+=(0)
    fi

    # --- Pydantic Crawler Agent Health Check --- #
    echo -e "\n${BLUE}--- Testing Pydantic Crawler Agent ---${NC}"
    if is_running "pydantic-crawler"; then
        CRAWLER_INTERNAL_URL="http://pydantic-crawler:8001"
        check_url_status "Pydantic Crawler Health" "${CRAWLER_INTERNAL_URL}/health" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ pydantic-crawler container is not running, skipping Crawler tests.${NC}"
        DETAILED_RESULTS+=("Pydantic Crawler Health|skipped|Container not running")
        OVERALL_RESULTS+=(0)
    fi

    # --- Additional Supabase Services Health Checks --- #
    echo -e "\n${BLUE}--- Testing Additional Supabase Services ---${NC}"
    
    # Supabase Auth Service
    if is_running "supabase-auth"; then
        check_url_status "Supabase Auth Service" "http://supabase-auth:9999/health" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ supabase-auth container is not running, skipping Auth service tests.${NC}"
        DETAILED_RESULTS+=("Supabase Auth Service|skipped|Container not running")
        OVERALL_RESULTS+=(0)
    fi

    # Supabase Storage Service
    if is_running "supabase-storage"; then
        check_url_status "Supabase Storage Service" "http://storage:5000/status" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ supabase-storage container is not running, skipping Storage service tests.${NC}"
        DETAILED_RESULTS+=("Supabase Storage Service|skipped|Container not running")
        OVERALL_RESULTS+=(0)
    fi

    # Supabase Realtime Service
    if is_running "realtime-dev.supabase-realtime"; then
        check_url_status "Supabase Realtime Service" "http://realtime-dev.supabase-realtime:4000/api/tenants/realtime-dev/health" "^200$" "open-webui" -H "Authorization: Bearer ${ANON_KEY}"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ realtime-dev.supabase-realtime container is not running, skipping Realtime service tests.${NC}"
        DETAILED_RESULTS+=("Supabase Realtime Service|skipped|Container not running")
        OVERALL_RESULTS+=(0)
    fi

    # Supabase Edge Functions
    if is_running "supabase-edge-functions"; then
        check_url_status "Supabase Edge Functions" "http://supabase-edge-functions:9000/health" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}ℹ️ supabase-edge-functions container is not running, skipping Edge Functions tests.${NC}"
        DETAILED_RESULTS+=("Supabase Edge Functions|skipped|Container not running")
        OVERALL_RESULTS+=(0)
    fi
    # --- END New Service Health Checks --- #

    # --- Node.js Connectivity Test (using n8n as the executor) --- #
    echo -e "\n${YELLOW}CATEGORY: INTER-SERVICE CONNECTIVITY (via Node.js in n8n)${NC}"
    N8N_CONNECTIVITY_RESULT=1 # Default to failure
    if command -v node > /dev/null 2>&1; then
        echo -e "${GREEN}✓ Local Node.js is installed, proceeding with connectivity tests...${NC}"
        if is_running "n8n"; then
            # Copy the test script to n8n container
            TEST_SCRIPT_LOCAL="$(dirname "$0")/test-db-connection.js"
            TEST_SCRIPT_REMOTE="/tmp/test-db-connection.js"
            if [ -f "$TEST_SCRIPT_LOCAL" ]; then
                echo -e "${YELLOW}Copying connectivity test script to n8n container...${NC}"
                if docker cp "$TEST_SCRIPT_LOCAL" "n8n:$TEST_SCRIPT_REMOTE"; then
                    echo -e "${GREEN}✓ Successfully copied script to n8n.${NC}"
                    echo -e "${YELLOW}Running connectivity tests from within n8n container...${NC}"
                    # Run the test script from n8n container, pass env vars
                    # Note: Passing SUPABASE_URL constructed from hostname
                    local DOCKER_EXEC_CMD=(
                        docker exec -e "NODE_TLS_REJECT_UNAUTHORIZED=0" \
                        -e "SUPABASE_URL=http://kong:8000" \
                        -e "SUPABASE_ANON_KEY=${ANON_KEY}" \
                        -e "SUPABASE_SERVICE_ROLE_KEY=${SERVICE_ROLE_KEY}" \
                        -e "POSTGRES_PASSWORD=${POSTGRES_PASSWORD}" \
                        n8n node "$TEST_SCRIPT_REMOTE"
                    )
                    if eval "${DOCKER_EXEC_CMD[@]}"; then
                       echo -e "${GREEN}✓ Node.js connectivity tests from n8n completed successfully.${NC}"
                       N8N_CONNECTIVITY_RESULT=0
                    else
                       echo -e "${RED}✗ Node.js connectivity tests from n8n failed (See output above).${NC}"
                       N8N_CONNECTIVITY_RESULT=1
                    fi
                    # Add detailed results from Node script if possible (future enhancement)
                    DETAILED_RESULTS+=("Node.js Connectivity (n8n)|$( [ $N8N_CONNECTIVITY_RESULT -eq 0 ] && echo success || echo failure )|Executed test-db-connection.js script")
                    OVERALL_RESULTS+=($N8N_CONNECTIVITY_RESULT)
                else
                    echo -e "${RED}✗ Failed to copy connectivity test script to n8n container.${NC}"
                    DETAILED_RESULTS+=("Node.js Connectivity (n8n)|failure|Failed to copy test script")
                    OVERALL_RESULTS+=(1)
                fi
            else
                 echo -e "${RED}✗ Connectivity test script not found at $TEST_SCRIPT_LOCAL.${NC}"
                 DETAILED_RESULTS+=("Node.js Connectivity (n8n)|skipped|Test script not found locally")
                 OVERALL_RESULTS+=(1)
            fi
        else
             echo -e "${YELLOW}⚠️ n8n container not running, skipping Node.js connectivity tests.${NC}"
             DETAILED_RESULTS+=("Node.js Connectivity (n8n)|skipped|n8n container not running")
             OVERALL_RESULTS+=(0) # Skipped is not a failure here
        fi
    else
        echo -e "${RED}✗ Local Node.js is not installed. Skipping connectivity tests.${NC}"
        DETAILED_RESULTS+=("Node.js Connectivity (n8n)|skipped|Local Node.js not installed")
        OVERALL_RESULTS+=(1) # Considered a setup failure
    fi
    # --- End Node.js Connectivity Test --- #

    # --- Supabase Specific Checks --- #
    echo -e "\n${YELLOW}CATEGORY: SUPABASE CHECKS${NC}"
    if is_running "supabase-rest" && is_running "open-webui" && [ -n "${ANON_KEY}" ]; then
        check_url_status "Supabase REST Root" "http://supabase-rest:3000/" "^200$" "open-webui" -H "apikey: ${ANON_KEY}"
        append_overall_result
        # Schema check might 404 if no tables, but should be reachable
        check_url_status "Supabase REST Schema" "http://supabase-rest:3000/rest/v1/?" "^(200|404)$" "open-webui" -H "apikey: ${ANON_KEY}"
        append_overall_result
    elif [ -z "${ANON_KEY}" ]; then
        echo -e "${YELLOW}⚠️ ANON_KEY not set, skipping Supabase REST checks.${NC}"
        DETAILED_RESULTS+=("Supabase REST Root|skipped|ANON_KEY not set")
        OVERALL_RESULTS+=(0)
        DETAILED_RESULTS+=("Supabase REST Schema|skipped|ANON_KEY not set")
        OVERALL_RESULTS+=(0)
    else
        echo -e "${YELLOW}⚠️ supabase-rest or open-webui not running, skipping Supabase REST checks.${NC}"
        DETAILED_RESULTS+=("Supabase REST Root|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
        DETAILED_RESULTS+=("Supabase REST Schema|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
    fi

    if is_running "supabase-kong" && is_running "open-webui"; then # Auth goes through Kong
        check_url_status "Supabase Auth Root" "http://supabase-kong:8000/auth/v1/" "^401$" "open-webui" -H "apikey: ${SERVICE_ROLE_KEY}"
        append_overall_result
        # Token endpoint needs POST, expect 400/405 without proper data/method
        check_url_status "Supabase Auth Token" "http://supabase-kong:8000/auth/v1/token?grant_type=password" "^(400|405)$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}⚠️ supabase-kong or open-webui not running, skipping Supabase Auth checks.${NC}"
        DETAILED_RESULTS+=("Supabase Auth Root|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
        DETAILED_RESULTS+=("Supabase Auth Token|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
    fi

    if is_running "supabase-meta" && is_running "open-webui"; then
        check_url_status "Supabase Meta Root" "http://meta:8080/" "^200$" "open-webui"
        append_overall_result
        check_url_status "Supabase Meta Schemas" "http://meta:8080/schemas" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}⚠️ supabase-meta or open-webui not running, skipping Supabase Meta checks.${NC}"
        DETAILED_RESULTS+=("Supabase Meta Root|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
        DETAILED_RESULTS+=("Supabase Meta Schemas|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
    fi
    # --- End Supabase Checks --- #

    # --- Application Service Checks ---
    echo -e "\n${YELLOW}CATEGORY: APPLICATION SERVICES${NC}"

    # SearXNG Search Check
    if is_running "searxng" && is_running "open-webui"; then
        # Test HTML response
        check_url_contains "SearXNG HTML Test" "SearXNG" "http://searxng:8080/?q=test" "open-webui"
        append_overall_result
        
        # Test JSON API response
        check_url_status "SearXNG API Test" "http://searxng:8080/search?q=test&format=json" "^200$" "open-webui"
        append_overall_result
    else
        echo -e "${YELLOW}⚠️ searxng or open-webui not running, skipping SearXNG search test.${NC}"
        DETAILED_RESULTS+=("SearXNG Search Test|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
    fi

    # Odoo Health Check
    if is_running "odoo" && is_running "open-webui"; then
        run_odoo_checks
    else
        echo -e "${YELLOW}⚠️ odoo or open-webui not running, skipping Odoo health check.${NC}"
        DETAILED_RESULTS+=("Odoo HTTPS|skipped|Required container not running")
        OVERALL_RESULTS+=(0)
    fi

    # --- Final Checks --- #
    echo -e "\nChecking essential .env file configuration...${NC}"
    ENV_CHECK_RESULT=0
    if [ -f "$ENV_FILE" ]; then
        echo -e "${GREEN}✓ .env file exists at $ENV_FILE${NC}"
        MISSING_VARS=()
        [ -z "${POSTGRES_PASSWORD}" ] && MISSING_VARS+=("POSTGRES_PASSWORD")
        [ -z "${JWT_SECRET}" ] && MISSING_VARS+=("JWT_SECRET")
        [ -z "${ANON_KEY}" ] && MISSING_VARS+=("ANON_KEY")
        [ -z "${SERVICE_ROLE_KEY}" ] && MISSING_VARS+=("SERVICE_ROLE_KEY")

        if [ ${#MISSING_VARS[@]} -eq 0 ]; then
            echo -e "${GREEN}✓ All essential keys (POSTGRES_PASSWORD, JWT_SECRET, ANON_KEY, SERVICE_ROLE_KEY) are present in .env${NC}"
            DETAILED_RESULTS+=(".env Check|success|All essential keys found")
        else
            echo -e "${RED}✗ Missing essential keys in .env: ${MISSING_VARS[*]}${NC}"
            DETAILED_RESULTS+=(".env Check|failure|Missing keys: ${MISSING_VARS[*]}")
            ENV_CHECK_RESULT=1
        fi
    else
        echo -e "${RED}✗ .env file not found at $ENV_FILE${NC}"
        DETAILED_RESULTS+=(".env Check|failure|.env file not found")
        ENV_CHECK_RESULT=1
    fi
    append_overall_result
    # --- End .env Check --- #

    # --- Final Summary --- #
    echo -e "\n${YELLOW}=========================================${NC}"
    echo -e "            Sanity Check Summary         "
    echo -e "${YELLOW}=========================================${NC}"

    generate_json_report # Generate the JSON report first
    print_summary_and_exit # Then print summary and determine exit code
}

# Generate JSON report
generate_json_report() {
    JSON_REPORT="{\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\", \"tests\":[\n"
    FIRST_TEST=true
    for result in "${DETAILED_RESULTS[@]}"; do
        IFS='|' read -r name status details <<< "$result"
        # Escape double quotes and backslashes in details for JSON
        details=$(echo "$details" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
        if [ "$FIRST_TEST" = false ]; then JSON_REPORT+=",\n"; fi
        JSON_REPORT+="    {\"name\":\"$name\", \"status\":\"$status\", \"details\":\"$details\"}"
        FIRST_TEST=false
    done
    JSON_REPORT+="\n  ]\n}"

    REPORT_FILE="$(dirname "$0")/sanity-check-report.json"
    echo -e "${YELLOW}Generating JSON report to: $REPORT_FILE${NC}"
    echo -e "$JSON_REPORT" > "$REPORT_FILE"
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ JSON report generated successfully.${NC}"
    else
        echo -e "${RED}✗ Failed to generate JSON report.${NC}"
    fi
}

# Print summary and exit with appropriate code
print_summary_and_exit() {
    echo -e "\n========================================="
    echo -e "            Sanity Check Summary         "
    echo -e "========================================="

    # Print console summary
    for result_entry in "${DETAILED_RESULTS[@]}"; do
        local service_name status_field details status_symbol
        # Use IFS to split reliably, handling potential spaces in details
        IFS='|' read -r service_name status_field details <<< "$result_entry"

        # Determine symbol based on status field
        case "$status_field" in
            success)
                status_symbol="✓"
                ;; 
            failed|error)
                status_symbol="✗"
                ;; 
            skipped)
                status_symbol="⚠️"
                ;; 
            *)
                status_symbol="?" # Unknown status
                ;; 
        esac

        # Print summary line - trying simpler echo first
        # echo "$status_symbol $service_name: $details"
        # If the above works, the issue might be with echo -e or color codes interacting badly
        # Let's try with colors again but ensure details are properly quoted:
        if [ "$status_symbol" == "✓" ]; then
            echo -e "${GREEN}${status_symbol} ${service_name}: ${details}${NC}"
        elif [ "$status_symbol" == "✗" ]; then
            echo -e "${RED}${status_symbol} ${service_name}: ${details}${NC}"
        else # Skipped or Unknown
            echo -e "${YELLOW}${status_symbol} ${service_name}: ${details}${NC}"
        fi
    done

    # Determine FINAL status
    local FINAL_EXIT_CODE=0
    for result_entry in "${DETAILED_RESULTS[@]}"; do
      local status_field=$(echo "$result_entry" | cut -d'|' -f2)
      if [[ "$status_field" == "failed" || "$status_field" == "error" ]]; then
        FINAL_EXIT_CODE=1
        break
      fi
    done

    if [ $FINAL_EXIT_CODE -eq 0 ]; then
        echo -e "\n${GREEN}=========================================${NC}"
        echo -e "     All Sanity Checks Passed ✅        "
        echo -e "${GREEN}=========================================${NC}"
        exit 0
    else
        echo -e "\n${RED}=========================================${NC}"
        echo -e "     Some Sanity Checks Failed ❌       "
        echo -e "${RED}=========================================${NC}"
        echo -e "${YELLOW}Please review the output above and the report file ($REPORT_FILE) for details.${NC}"
        exit 1
    fi
}

# --- Script Entry Point ---
echo "🚀 Running script with bash..."
main
