#!/bin/bash
# cost-tracker.sh - Track OpenClaw model API costs

set -euo pipefail

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Paths
SESSION_DIR="$HOME/.openclaw/agents/main/sessions"
DATA_FILE="$HOME/.openclaw/workspace/juno-tools/cost-data.json"

# Pricing (per 1M tokens)
declare -A INPUT_COST=(
    ["claude-haiku-4-5"]=0.25
    ["claude-sonnet-4-5"]=3.00
    ["claude-opus-4-5"]=15.00
    ["gpt-4o"]=2.50
    ["gpt-4o-mini"]=0.15
    ["gemini-3-flash"]=0.075
    ["gemini-3-pro"]=1.25
)

declare -A OUTPUT_COST=(
    ["claude-haiku-4-5"]=1.25
    ["claude-sonnet-4-5"]=15.00
    ["claude-opus-4-5"]=75.00
    ["gpt-4o"]=10.00
    ["gpt-4o-mini"]=0.60
    ["gemini-3-flash"]=0.30
    ["gemini-3-pro"]=5.00
)

# Helper: Calculate cost
calc_cost() {
    local input_tokens=$1
    local output_tokens=$2
    local model=$3
    
    local input_rate=${INPUT_COST[$model]:-0}
    local output_rate=${OUTPUT_COST[$model]:-0}
    
    local input_cost=$(echo "scale=4; $input_tokens * $input_rate / 1000000" | bc)
    local output_cost=$(echo "scale=4; $output_tokens * $output_rate / 1000000" | bc)
    
    echo "scale=4; $input_cost + $output_cost" | bc
}

# Parse time filter
TIME_FILTER=${1:-today}
case $TIME_FILTER in
    today)
        START_DATE=$(date +%Y-%m-%d)
        ;;
    week)
        START_DATE=$(date -v-7d +%Y-%m-%d)
        ;;
    month)
        START_DATE=$(date -v-30d +%Y-%m-%d)
        ;;
    all)
        START_DATE="2000-01-01"
        ;;
    *)
        echo "Usage: $0 [today|week|month|all]"
        exit 1
        ;;
esac

echo -e "${BOLD}${CYAN}💰 OpenClaw Cost Tracker${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Process session files
declare -A model_costs
declare -A model_tokens_in
declare -A model_tokens_out
total_cost=0
session_count=0

for session_file in "$SESSION_DIR"/*.jsonl; do
    [ -f "$session_file" ] || continue
    
    # Extract date from filename or first line
    file_date=$(basename "$session_file" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1 || echo "")
    
    # Skip if before start date
    if [[ -n "$file_date" && "$file_date" < "$START_DATE" ]]; then
        continue
    fi
    
    # Parse JSONL for usage data
    while IFS= read -r line; do
        # Extract model and tokens from assistant messages
        if echo "$line" | grep -q '"role":"assistant"'; then
            model=$(echo "$line" | grep -oP '"model":"\K[^"]+' | tail -1 || echo "unknown")
            input_tokens=$(echo "$line" | grep -oP '"inputTokens":\K[0-9]+' || echo "0")
            output_tokens=$(echo "$line" | grep -oP '"outputTokens":\K[0-9]+' || echo "0")
            
            if [[ "$model" != "unknown" && ($input_tokens -gt 0 || $output_tokens -gt 0) ]]; then
                # Extract just the model name (e.g., "claude-sonnet-4-5" from "anthropic/claude-sonnet-4-5")
                model_short=$(echo "$model" | sed 's|.*/||')
                
                cost=$(calc_cost "$input_tokens" "$output_tokens" "$model_short")
                
                model_costs["$model_short"]=$(echo "${model_costs[$model_short]:-0} + $cost" | bc)
                model_tokens_in["$model_short"]=$(echo "${model_tokens_in[$model_short]:-0} + $input_tokens" | bc)
                model_tokens_out["$model_short"]=$(echo "${model_tokens_out[$model_short]:-0} + $output_tokens" | bc)
                total_cost=$(echo "$total_cost + $cost" | bc)
                ((session_count++))
            fi
        fi
    done < "$session_file"
done

# Display results
echo -e "${BOLD}Period:${NC} $TIME_FILTER (since $START_DATE)"
echo -e "${BOLD}Sessions analyzed:${NC} $session_count"
echo ""
echo -e "${BOLD}Breakdown by Model:${NC}"
echo ""

for model in "${!model_costs[@]}"; do
    cost=${model_costs[$model]}
    tokens_in=${model_tokens_in[$model]:-0}
    tokens_out=${model_tokens_out[$model]:-0}
    
    # Format with color based on cost
    if (( $(echo "$cost > 1.0" | bc -l) )); then
        color=$RED
    elif (( $(echo "$cost > 0.1" | bc -l) )); then
        color=$YELLOW
    else
        color=$GREEN
    fi
    
    printf "${color}%-20s${NC} \$%-8.4f  %'10d in  %'10d out\n" \
        "$model" "$cost" "$tokens_in" "$tokens_out"
done

echo ""
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BOLD}Total Cost:${NC} ${GREEN}\$$total_cost${NC}"
echo ""

# Save to data file
mkdir -p "$(dirname "$DATA_FILE")"
cat > "$DATA_FILE" <<EOF
{
  "lastUpdate": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "period": "$TIME_FILTER",
  "totalCost": $total_cost,
  "sessionCount": $session_count,
  "modelBreakdown": {
$(for model in "${!model_costs[@]}"; do
    cost=${model_costs[$model]}
    tokens_in=${model_tokens_in[$model]:-0}
    tokens_out=${model_tokens_out[$model]:-0}
    echo "    \"$model\": {\"cost\": $cost, \"inputTokens\": $tokens_in, \"outputTokens\": $tokens_out}"
    [[ "$model" == "${!model_costs[@]:(-1)}" ]] || echo ","
done)
  }
}
EOF

echo -e "${CYAN}💾 Data saved to: $DATA_FILE${NC}"
