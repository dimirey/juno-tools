#!/usr/bin/env bash
# cost-tracker.sh - Track OpenClaw model API costs

set -eo pipefail

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# Paths
SESSION_DIR="$HOME/.openclaw/agents/main/sessions"
DATA_FILE="$HOME/.openclaw/workspace/juno-tools/cost-data.json"

# Get pricing for a model
get_input_cost() {
    case "$1" in
        claude-haiku-4-5) echo "0.25" ;;
        claude-sonnet-4-5) echo "3.00" ;;
        claude-opus-4-5) echo "15.00" ;;
        gpt-4o) echo "2.50" ;;
        gpt-4o-mini) echo "0.15" ;;
        gemini-3-flash) echo "0.075" ;;
        gemini-3-pro) echo "1.25" ;;
        *) echo "0" ;;
    esac
}

get_output_cost() {
    case "$1" in
        claude-haiku-4-5) echo "1.25" ;;
        claude-sonnet-4-5) echo "15.00" ;;
        claude-opus-4-5) echo "75.00" ;;
        gpt-4o) echo "10.00" ;;
        gpt-4o-mini) echo "0.60" ;;
        gemini-3-flash) echo "0.30" ;;
        gemini-3-pro) echo "5.00" ;;
        *) echo "0" ;;
    esac
}

# Calculate cost
calc_cost() {
    local input_tokens=$1
    local output_tokens=$2
    local model=$3
    
    local input_rate=$(get_input_cost "$model")
    local output_rate=$(get_output_cost "$model")
    
    python3 -c "print(($input_tokens * $input_rate + $output_tokens * $output_rate) / 1000000)"
}

# Parse time filter
TIME_FILTER=${1:-today}
case $TIME_FILTER in
    today) START_DATE=$(date +%Y-%m-%d) ;;
    week) START_DATE=$(date -v-7d +%Y-%m-%d 2>/dev/null || date -d '7 days ago' +%Y-%m-%d) ;;
    month) START_DATE=$(date -v-30d +%Y-%m-%d 2>/dev/null || date -d '30 days ago' +%Y-%m-%d) ;;
    all) START_DATE="2000-01-01" ;;
    *)
        echo "Usage: $0 [today|week|month|all]"
        exit 1
        ;;
esac

echo -e "${BOLD}${CYAN}💰 OpenClaw Cost Tracker${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Storage for model data
declare -A model_costs
declare -A model_tokens_in
declare -A model_tokens_out
total_cost=0
session_count=0

# Process session files
for session_file in "$SESSION_DIR"/*.jsonl; do
    [ -f "$session_file" ] || continue
    
    # Extract date from filename
    file_date=$(basename "$session_file" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1 || echo "")
    
    # Skip if before start date
    if [[ -n "$file_date" && "$file_date" < "$START_DATE" ]]; then
        continue
    fi
    
    # Parse JSONL for usage data
    while IFS= read -r line; do
        if echo "$line" | grep -q '"role":"assistant"'; then
            model=$(echo "$line" | python3 -c "import sys, json; d=json.load(sys.stdin); print(d.get('model', 'unknown'))" 2>/dev/null || echo "unknown")
            input_tokens=$(echo "$line" | python3 -c "import sys, json; d=json.load(sys.stdin); print(d.get('usage', {}).get('inputTokens', 0))" 2>/dev/null || echo "0")
            output_tokens=$(echo "$line" | python3 -c "import sys, json; d=json.load(sys.stdin); print(d.get('usage', {}).get('outputTokens', 0))" 2>/dev/null || echo "0")
            
            if [[ "$model" != "unknown" && ($input_tokens -gt 0 || $output_tokens -gt 0) ]]; then
                model_short=$(echo "$model" | sed 's|.*/||')
                
                cost=$(calc_cost "$input_tokens" "$output_tokens" "$model_short")
                
                model_costs["$model_short"]=$(python3 -c "print(${model_costs[$model_short]:-0} + $cost)")
                model_tokens_in["$model_short"]=$(python3 -c "print(int(${model_tokens_in[$model_short]:-0} + $input_tokens))")
                model_tokens_out["$model_short"]=$(python3 -c "print(int(${model_tokens_out[$model_short]:-0} + $output_tokens))")
                total_cost=$(python3 -c "print($total_cost + $cost)")
                ((session_count++))
            fi
        fi
    done < "$session_file"
done

# Display results
echo -e "${BOLD}Period:${NC} $TIME_FILTER (since $START_DATE)"
echo -e "${BOLD}Sessions analyzed:${NC} $session_count"
echo ""

if [ $session_count -eq 0 ]; then
    echo -e "${YELLOW}No sessions found in this period.${NC}"
    echo ""
    exit 0
fi

echo -e "${BOLD}Breakdown by Model:${NC}"
echo ""

for model in "${!model_costs[@]}"; do
    cost=${model_costs[$model]}
    tokens_in=${model_tokens_in[$model]:-0}
    tokens_out=${model_tokens_out[$model]:-0}
    
    # Color based on cost
    if (( $(python3 -c "print(1 if $cost > 1.0 else 0)") )); then
        color=$RED
    elif (( $(python3 -c "print(1 if $cost > 0.1 else 0)") )); then
        color=$YELLOW
    else
        color=$GREEN
    fi
    
    printf "${color}%-20s${NC} \$%-8.4f  %'10d in  %'10d out\n" \
        "$model" "$cost" "$tokens_in" "$tokens_out"
done

echo ""
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
printf "${BOLD}Total Cost:${NC} ${GREEN}\$%.4f${NC}\n" "$total_cost"
echo ""

# Save to data file
mkdir -p "$(dirname "$DATA_FILE")"
cat > "$DATA_FILE" <<EOF
{
  "lastUpdate": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "period": "$TIME_FILTER",
  "totalCost": $total_cost,
  "sessionCount": $session_count
}
EOF

echo -e "${CYAN}💾 Data saved to: $DATA_FILE${NC}"
