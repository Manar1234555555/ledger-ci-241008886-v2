#!/usr/bin/env bash

set -euo pipefail

failures=0

pass() {
    echo "PASS: $1"
}

fail() {
    echo "[FAIL] $1"
    failures=$((failures + 1))
}

echo "Starting Payment Ledger Checks..."

# 1. Structure checks
if [[ -d batches && -d scripts && -d tests ]]; then
    pass "Required directories exist"
else
    fail "Required directories are missing"
fi

if [[ -f tests/expected_output.txt && -f tests/sample_batches/sample.csv ]]; then
    pass "Test files exist"
else
    fail "Test files are missing"
fi

# 2. Script checks
for script in scripts/*.sh; do
    if [[ -f "$script" && -x "$script" ]] && bash -n "$script"; then
        pass "$script is executable and has valid syntax"
    else
        fail "$script is missing, not executable, or has syntax errors"
    fi
done

# 3. Secret scan
if grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/; then
    fail "Potential secrets found"
else
    pass "No hardcoded secrets found"
fi

# 4. CSV validation
shopt -s nullglob
csv_files=(batches/*.csv)

if [[ ${#csv_files[@]} -eq 0 ]]; then
    fail "No CSV batch files found"
else
    for file in "${csv_files[@]}"; do
        line_number=0
        valid_file=true

        while IFS=, read -r tx_id category status amount extra || [[ -n "${tx_id:-}" ]]; do
            line_number=$((line_number + 1))

            if [[ -z "${tx_id:-}" || -z "${category:-}" || -z "${status:-}" || -z "${amount:-}" || -n "${extra:-}" ]]; then
                valid_file=false
                break
            fi

            if [[ ! "$status" =~ ^(APPROVED|FLAGGED|DECLINED)$ ]]; then
                valid_file=false
                break
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                valid_file=false
                break
            fi
        done < "$file"

        if [[ "$valid_file" == true && "$line_number" -gt 0 ]]; then
            pass "$file has valid CSV rows"
        else
            fail "$file contains invalid CSV data"
        fi
    done
fi

# 5. Functional test
if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    pass "Generated report matches expected output"
else
    fail "Generated report does not match expected output"
fi

echo
if [[ "$failures" -eq 0 ]]; then
    echo "ALL CHECKS PASSED"
    exit 0
else
    echo "$failures CHECK(S) FAILED"
    exit 1
fi
