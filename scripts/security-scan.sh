#!/bin/bash
set -euo pipefail

# Colors for output
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

PARANOID_MODE=false
ISSUES_FOUND=0

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --paranoid)
            PARANOID_MODE=true
            shift
            ;;
        *)
            echo "Usage: $0 [--paranoid]"
            exit 1
            ;;
    esac
done

echo -e "${BLUE}🔒 Security Scan for Public Release${NC}"
echo "========================================"
echo ""

# Function to report issue
report_issue() {
    local severity=$1
    local message=$2
    ISSUES_FOUND=$((ISSUES_FOUND + 1))
    
    if [ "$severity" = "CRITICAL" ]; then
        echo -e "${RED}❌ CRITICAL: $message${NC}"
    elif [ "$severity" = "WARNING" ]; then
        echo -e "${YELLOW}⚠️  WARNING: $message${NC}"
    else
        echo -e "${BLUE}ℹ️  INFO: $message${NC}"
    fi
}

report_ok() {
    echo -e "${GREEN}✅ $1${NC}"
}

# 1. Check for .env file
echo -e "${BLUE}[1/10] Checking for .env file...${NC}"
if [ -f ".env" ]; then
    report_issue "CRITICAL" ".env file exists! This should NOT be committed."
    echo "         Action: Delete .env or ensure it's in .gitignore"
else
    report_ok ".env file not found (good)"
fi

# 2. Check for .env.example
echo -e "\n${BLUE}[2/10] Checking for .env.example...${NC}"
if [ -f ".env.example" ]; then
    report_ok ".env.example exists"
    
    # Check if it contains real secrets
    if grep -qE "sk-[a-zA-Z0-9]{32,}|xoxb-|ghp_|gho_|AKIA[0-9A-Z]{16}" .env.example 2>/dev/null; then
        report_issue "CRITICAL" ".env.example contains what looks like real secrets!"
    fi
else
    report_issue "WARNING" ".env.example not found. Create one with: ./scripts/generate-env-example.sh"
fi

# 3. Check for backup files
echo -e "\n${BLUE}[3/10] Checking for backup files...${NC}"
BACKUP_FILES=$(find . -type f \( -name "*.backup" -o -name "*.bak" -o -name "*~" \) ! -path "./.git/*" ! -path "*/uv-cache/*" ! -path "*/pip-cache/*" 2>/dev/null || true)
if [ -n "$BACKUP_FILES" ]; then
    report_issue "WARNING" "Backup files found:"
    echo "$BACKUP_FILES" | while read -r file; do
        echo "         - $file"
    done
else
    report_ok "No backup files found"
fi

# 4. Check for large archives
echo -e "\n${BLUE}[4/10] Checking for large archives...${NC}"
LARGE_ARCHIVES=$(find . -type f \( -name "*.tar.gz" -o -name "*.zip" -o -name "*.tar" \) -size +10M ! -path "./.git/*" ! -path "*/uv-cache/*" ! -path "*/pip-cache/*" 2>/dev/null || true)
if [ -n "$LARGE_ARCHIVES" ]; then
    report_issue "WARNING" "Large archive files found:"
    echo "$LARGE_ARCHIVES" | while read -r file; do
        SIZE=$(du -h "$file" | cut -f1)
        echo "         - $file ($SIZE)"
    done
else
    report_ok "No large archives found"
fi

# 5. Check for common secret patterns in tracked files
echo -e "\n${BLUE}[5/10] Scanning for secret patterns...${NC}"
SECRET_PATTERNS=(
    "AKIA[0-9A-Z]{16}"                    # AWS Access Key
    "sk-[a-zA-Z0-9]{32,}"                 # OpenAI API Key
    "xoxb-[0-9]{10,13}-[0-9]{10,13}-[a-zA-Z0-9]{24,}" # Slack Bot Token
    "ghp_[a-zA-Z0-9]{36}"                 # GitHub Personal Access Token
    "gho_[a-zA-Z0-9]{36}"                 # GitHub OAuth Token
    "github_pat_[a-zA-Z0-9]{22}_[a-zA-Z0-9]{59}" # GitHub Fine-grained PAT
    "glpat-[a-zA-Z0-9\-]{20}"            # GitLab Personal Access Token
    "AIza[0-9A-Za-z\-_]{35}"             # Google API Key
    "ya29\.[0-9A-Za-z\-_]+"              # Google OAuth Access Token
    "-----BEGIN PRIVATE KEY-----"         # Private Key
    "-----BEGIN RSA PRIVATE KEY-----"     # RSA Private Key
)

SECRETS_FOUND=false
for pattern in "${SECRET_PATTERNS[@]}"; do
    # Search in git-tracked files only, exclude common false positive locations
    MATCHES=$(git ls-files | grep -v "uv-cache\|pip-cache\|node_modules\|\.lock" | xargs grep -l "$pattern" 2>/dev/null || true)
    if [ -n "$MATCHES" ]; then
        SECRETS_FOUND=true
        report_issue "CRITICAL" "Potential secret pattern found: $pattern"
        echo "$MATCHES" | while read -r file; do
            echo "         - $file"
        done
    fi
done

if [ "$SECRETS_FOUND" = false ]; then
    report_ok "No obvious secret patterns found"
fi

# 6. Check for hardcoded passwords in docker-compose files
echo -e "\n${BLUE}[6/10] Checking Docker Compose files for hardcoded secrets...${NC}"
COMPOSE_FILES=$(find . -name "docker-compose*.yml" ! -path "./.git/*" 2>/dev/null || true)
HARDCODED_FOUND=false

for file in $COMPOSE_FILES; do
    # Look for password/secret values that don't use ${VAR} syntax
    if grep -E "PASSWORD|SECRET|KEY|TOKEN" "$file" | grep -v "^\s*#" | grep -vE '\$\{[A-Z_]+\}' | grep -E ':\s*[^$]' >/dev/null 2>&1; then
        HARDCODED_FOUND=true
        report_issue "WARNING" "Possible hardcoded secrets in $file"
        grep -n -E "PASSWORD|SECRET|KEY|TOKEN" "$file" | grep -v "^\s*#" | grep -vE '\$\{[A-Z_]+\}' | grep -E ':\s*[^$]' | head -5
    fi
done

if [ "$HARDCODED_FOUND" = false ]; then
    report_ok "No hardcoded secrets in Docker Compose files"
fi

# 7. Check for .DS_Store files
echo -e "\n${BLUE}[7/10] Checking for .DS_Store files...${NC}"
DS_STORE=$(find . -name ".DS_Store" ! -path "./.git/*" 2>/dev/null || true)
if [ -n "$DS_STORE" ]; then
    report_issue "INFO" ".DS_Store files found (macOS artifacts)"
    echo "         Run: find . -name '.DS_Store' -delete"
else
    report_ok "No .DS_Store files found"
fi

# 8. Check .gitignore completeness
echo -e "\n${BLUE}[8/10] Checking .gitignore...${NC}"
if [ -f ".gitignore" ]; then
    MISSING_PATTERNS=()
    
    grep -q "\.env" .gitignore || MISSING_PATTERNS+=(".env")
    grep -q "volumes/" .gitignore || MISSING_PATTERNS+=("volumes/")
    grep -q "backups/" .gitignore || MISSING_PATTERNS+=("backups/")
    grep -q "\.pem" .gitignore || MISSING_PATTERNS+=("*.pem")
    grep -q "\.key" .gitignore || MISSING_PATTERNS+=("*.key")
    
    if [ ${#MISSING_PATTERNS[@]} -gt 0 ]; then
        report_issue "WARNING" ".gitignore missing important patterns:"
        for pattern in "${MISSING_PATTERNS[@]}"; do
            echo "         - $pattern"
        done
    else
        report_ok ".gitignore looks comprehensive"
    fi
else
    report_issue "CRITICAL" ".gitignore file not found!"
fi

# 9. Check for .dockerignore
echo -e "\n${BLUE}[9/10] Checking for .dockerignore...${NC}"
if [ -f ".dockerignore" ]; then
    report_ok ".dockerignore exists"
else
    report_issue "WARNING" ".dockerignore not found. Docker builds may leak secrets!"
fi

# 10. Check repository size
echo -e "\n${BLUE}[10/10] Checking repository size...${NC}"
if [ -d ".git" ]; then
    REPO_SIZE=$(du -sh .git | cut -f1)
    REPO_SIZE_BYTES=$(du -s .git | cut -f1)
    
    echo "         Repository size: $REPO_SIZE"
    
    # Warn if > 100MB
    if [ "$REPO_SIZE_BYTES" -gt 102400 ]; then
        report_issue "WARNING" "Repository is large (${REPO_SIZE}). Consider cleaning git history."
    else
        report_ok "Repository size is reasonable"
    fi
fi

# PARANOID MODE: Additional checks
if [ "$PARANOID_MODE" = true ]; then
    echo -e "\n${BLUE}[PARANOID] Additional security checks...${NC}"
    
    # Check for email addresses
    echo -e "\n${BLUE}Checking for email addresses...${NC}"
    EMAILS=$(git ls-files | xargs grep -hoE '\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b' 2>/dev/null | sort -u || true)
    if [ -n "$EMAILS" ]; then
        report_issue "INFO" "Email addresses found in code:"
        echo "$EMAILS" | head -10
    fi
    
    # Check for IP addresses
    echo -e "\n${BLUE}Checking for IP addresses...${NC}"
    IPS=$(git ls-files -z | xargs -0 grep -hoE '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' 2>/dev/null | grep -v "127.0.0.1\|0.0.0.0" | sort -u || true)
    if [ -n "$IPS" ]; then
        report_issue "INFO" "IP addresses found:"
        echo "$IPS" | head -10
    fi
    
    # Check for URLs with credentials
    echo -e "\n${BLUE}Checking for URLs with credentials...${NC}"
    CRED_URLS=$(git ls-files | xargs grep -E '://[^:]+:[^@]+@' 2>/dev/null || true)
    if [ -n "$CRED_URLS" ]; then
        report_issue "CRITICAL" "URLs with credentials found!"
        echo "$CRED_URLS"
    fi
fi

# Summary
echo ""
echo "========================================"
if [ $ISSUES_FOUND -eq 0 ]; then
    echo -e "${GREEN}✅ Security scan complete: No critical issues found!${NC}"
    exit 0
else
    echo -e "${RED}⚠️  Security scan complete: $ISSUES_FOUND issue(s) found${NC}"
    echo ""
    echo "Review the issues above before publishing."
    echo "Run with --paranoid for additional checks."
    exit 1
fi
