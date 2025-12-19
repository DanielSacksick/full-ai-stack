#!/bin/bash
set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

DRY_RUN=false
INTERACTIVE=true

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --yes)
            INTERACTIVE=false
            shift
            ;;
        *)
            echo "Usage: $0 [--dry-run] [--yes]"
            echo "  --dry-run  Show what would be deleted without actually deleting"
            echo "  --yes      Skip confirmation prompts"
            exit 1
            ;;
    esac
done

echo -e "${BLUE}🧹 Cleanup for Public Release${NC}"
echo "========================================"
echo ""

if [ "$DRY_RUN" = true ]; then
    echo -e "${YELLOW}DRY RUN MODE - No files will be deleted${NC}"
    echo ""
fi

# Confirmation
if [ "$INTERACTIVE" = true ] && [ "$DRY_RUN" = false ]; then
    echo -e "${RED}⚠️  WARNING: This will delete files permanently!${NC}"
    read -p "Continue? (yes/no) " -r
    echo
    if [[ ! $REPLY =~ ^yes$ ]]; then
        echo "Aborted."
        exit 0
    fi
fi

# Function to delete or show
delete_file() {
    local file=$1
    if [ "$DRY_RUN" = true ]; then
        echo -e "${YELLOW}Would delete: $file${NC}"
    else
        rm -f "$file"
        echo -e "${GREEN}Deleted: $file${NC}"
    fi
}

delete_dir() {
    local dir=$1
    if [ "$DRY_RUN" = true ]; then
        echo -e "${YELLOW}Would delete directory: $dir${NC}"
    else
        rm -rf "$dir"
        echo -e "${GREEN}Deleted directory: $dir${NC}"
    fi
}

# 1. Delete backup files
echo -e "${BLUE}[1/8] Removing backup files...${NC}"
BACKUP_COUNT=0
while IFS= read -r -d '' file; do
    delete_file "$file"
    BACKUP_COUNT=$((BACKUP_COUNT + 1))
done < <(find . -type f \( -name "*.backup" -o -name "*.bak" -o -name "*~" \) ! -path "./.git/*" ! -path "*/uv-cache/*" ! -path "*/pip-cache/*" -print0 2>/dev/null || true)

if [ $BACKUP_COUNT -eq 0 ]; then
    echo "  No backup files found"
fi

# 2. Delete .DS_Store files
echo -e "\n${BLUE}[2/8] Removing .DS_Store files...${NC}"
DS_COUNT=0
while IFS= read -r -d '' file; do
    delete_file "$file"
    DS_COUNT=$((DS_COUNT + 1))
done < <(find . -name ".DS_Store" ! -path "./.git/*" -print0 2>/dev/null || true)

if [ $DS_COUNT -eq 0 ]; then
    echo "  No .DS_Store files found"
fi

# 3. Delete large archives
echo -e "\n${BLUE}[3/8] Checking for large archives...${NC}"
ARCHIVE_COUNT=0
while IFS= read -r file; do
    SIZE=$(du -h "$file" | cut -f1)
    echo -e "  Found: $file ($SIZE)"
    
    if [ "$INTERACTIVE" = true ] && [ "$DRY_RUN" = false ]; then
        read -p "  Delete this file? (y/N) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            delete_file "$file"
            ARCHIVE_COUNT=$((ARCHIVE_COUNT + 1))
        fi
    else
        delete_file "$file"
        ARCHIVE_COUNT=$((ARCHIVE_COUNT + 1))
    fi
done < <(find . -type f \( -name "*.tar.gz" -o -name "*.zip" -o -name "*.tar" \) -size +10M ! -path "./.git/*" ! -path "*/uv-cache/*" ! -path "*/pip-cache/*" 2>/dev/null || true)

if [ $ARCHIVE_COUNT -eq 0 ]; then
    echo "  No large archives found"
fi

# 4. Clean Python cache
echo -e "\n${BLUE}[4/8] Cleaning Python cache...${NC}"
PY_COUNT=0
while IFS= read -r -d '' dir; do
    delete_dir "$dir"
    PY_COUNT=$((PY_COUNT + 1))
done < <(find . -type d -name "__pycache__" ! -path "./.git/*" ! -path "*/uv-cache/*" ! -path "*/pip-cache/*" ! -path "*/services/odoo/*" -print0 2>/dev/null || true)

if [ $PY_COUNT -eq 0 ]; then
    echo "  No Python cache found"
fi

# 5. Clean Node modules (optional - be careful!)
echo -e "\n${BLUE}[5/8] Checking for node_modules...${NC}"
NODE_DIRS=$(find . -type d -name "node_modules" ! -path "./.git/*" ! -path "*/uv-cache/*" 2>/dev/null || true)
if [ -n "$NODE_DIRS" ]; then
    echo "$NODE_DIRS" | while read -r dir; do
        SIZE=$(du -sh "$dir" | cut -f1)
        echo "  Found: $dir ($SIZE)"
    done
    
    if [ "$INTERACTIVE" = true ]; then
        echo -e "${YELLOW}  Note: node_modules can be regenerated with npm install${NC}"
        read -p "  Delete all node_modules? (y/N) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            echo "$NODE_DIRS" | while read -r dir; do
                delete_dir "$dir"
            done
        fi
    fi
else
    echo "  No node_modules found"
fi

# 6. Clean build artifacts
echo -e "\n${BLUE}[6/8] Cleaning build artifacts...${NC}"
BUILD_COUNT=0
for pattern in "dist" "build" ".next" ".turbo"; do
    while IFS= read -r -d '' dir; do
        delete_dir "$dir"
        BUILD_COUNT=$((BUILD_COUNT + 1))
    done < <(find . -type d -name "$pattern" ! -path "./.git/*" ! -path "*/uv-cache/*" ! -path "*/node_modules/*" -print0 2>/dev/null || true)
done

if [ $BUILD_COUNT -eq 0 ]; then
    echo "  No build artifacts found"
fi

# 7. Clean log files
echo -e "\n${BLUE}[7/8] Cleaning log files...${NC}"
LOG_COUNT=0
while IFS= read -r -d '' file; do
    delete_file "$file"
    LOG_COUNT=$((LOG_COUNT + 1))
done < <(find . -type f -name "*.log" ! -path "./.git/*" ! -path "*/uv-cache/*" ! -path "*/services/odoo/*" -print0 2>/dev/null || true)

if [ $LOG_COUNT -eq 0 ]; then
    echo "  No log files found"
fi

# 8. Remove empty directories
echo -e "\n${BLUE}[8/8] Removing empty directories...${NC}"
EMPTY_COUNT=0
while IFS= read -r -d '' dir; do
    delete_dir "$dir"
    EMPTY_COUNT=$((EMPTY_COUNT + 1))
done < <(find . -type d -empty ! -path "./.git/*" ! -path "*/volumes/*" -print0 2>/dev/null || true)

if [ $EMPTY_COUNT -eq 0 ]; then
    echo "  No empty directories found"
fi

# Summary
echo ""
echo "========================================"
if [ "$DRY_RUN" = true ]; then
    echo -e "${YELLOW}DRY RUN COMPLETE${NC}"
    echo "Run without --dry-run to actually delete files"
else
    echo -e "${GREEN}✅ Cleanup complete!${NC}"
fi

echo ""
echo "Next steps:"
echo "1. Run security scan:    ./scripts/security-scan.sh"
echo "2. Generate .env.example: ./scripts/generate-env-example.sh"
echo "3. Review checklist:     cat PUBLIC_RELEASE_CHECKLIST.md"
