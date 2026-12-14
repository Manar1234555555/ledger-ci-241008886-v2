#!/usr/bin/env bash

set -euo pipefail
CARD_NUMBER=4111-2222-3333-4444

target_dir="${1:-batches}"
maintainer_id="241008886"
high_value_limit=800

shopt -s nullglob
csv_files=("$target_dir"/*.csv)

if [ ${#csv_files[@]} -eq 0 ]; then
    echo "Error: No CSV files found in $target_dir" >&2
    exit 1
fi

total_transactions=0
approved_volume=0
flagged_or_declined=0
high_value_count=0

declare -A category_transactions
declare -A category_approved
declare -A category_issues

for file in "${csv_files[@]}"; do
    while IFS=, read -r tx_id category status amount; do
        [[ -z "${tx_id:-}" ]] && continue

        total_transactions=$((total_transactions + 1))

        category_transactions["$category"]=$(( ${category_transactions["$category"]:-0} + 1 ))

        if [[ "$status" == "APPROVED" ]]; then
            approved_volume=$((approved_volume + amount))
            category_approved["$category"]=$(( ${category_approved["$category"]:-0} + amount ))
        else
            flagged_or_declined=$((flagged_or_declined + 1))
            category_issues["$category"]=$(( ${category_issues["$category"]:-0} + 1 ))
        fi

        if (( amount > high_value_limit )); then
            high_value_count=$((high_value_count + 1))
        fi
    done < "$file"
done

echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_transactions"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $flagged_or_declined"
echo "-High-Value Transactions (>$high_value_limit): $high_value_count"
echo
echo "## Breakdown by Category"

for category in "${!category_transactions[@]}"; do
    transactions=${category_transactions["$category"]}
    approved=${category_approved["$category"]:-0}
    issues=${category_issues["$category"]:-0}

    if (( issues > 0 )); then
        status="REVIEW"
    else
        status="CLEAR"
    fi

    echo "-$category: $transactions transactions (\$$approved approved, $issues issues) [$status]"
done | sort
