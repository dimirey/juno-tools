#!/usr/bin/env python3
"""
cost-tracker.py - Track OpenClaw model API costs
Usage: ./cost-tracker.py [today|week|month|all]
"""

import json
import sys
from pathlib import Path
from datetime import datetime, timedelta
from collections import defaultdict

# Color codes
class Colors:
    RED = '\033[0;31m'
    GREEN = '\033[0;32m'
    YELLOW = '\033[1;33m'
    BLUE = '\033[0;34m'
    CYAN = '\033[0;36m'
    BOLD = '\033[1m'
    NC = '\033[0m'

# Pricing (per 1M tokens)
PRICING = {
    'claude-haiku-4-5': {'input': 0.25, 'output': 1.25},
    'claude-sonnet-4-5': {'input': 3.00, 'output': 15.00},
    'claude-opus-4-5': {'input': 15.00, 'output': 75.00},
    'gpt-4o': {'input': 2.50, 'output': 10.00},
    'gpt-4o-mini': {'input': 0.15, 'output': 0.60},
    'gemini-3-flash': {'input': 0.075, 'output': 0.30},
    'gemini-3-pro': {'input': 1.25, 'output': 5.00},
}

def calc_cost(input_tokens, output_tokens, model):
    """Calculate cost for a model invocation"""
    pricing = PRICING.get(model, {'input': 0, 'output': 0})
    return (input_tokens * pricing['input'] + output_tokens * pricing['output']) / 1_000_000

def get_start_date(period):
    """Get start date based on period"""
    if period == 'today':
        return datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    elif period == 'week':
        return datetime.now() - timedelta(days=7)
    elif period == 'month':
        return datetime.now() - timedelta(days=30)
    else:  # all
        return datetime(2000, 1, 1)

def main():
    period = sys.argv[1] if len(sys.argv) > 1 else 'today'
    
    if period not in ['today', 'week', 'month', 'all']:
        print("Usage: ./cost-tracker.py [today|week|month|all]")
        sys.exit(1)
    
    session_dir = Path.home() / '.openclaw' / 'agents' / 'main' / 'sessions'
    start_date = get_start_date(period)
    
    print(f"{Colors.BOLD}{Colors.CYAN}💰 OpenClaw Cost Tracker{Colors.NC}")
    print(f"{Colors.BLUE}{'━' * 50}{Colors.NC}\n")
    
    # Aggregate data
    model_stats = defaultdict(lambda: {'cost': 0, 'input_tokens': 0, 'output_tokens': 0})
    total_cost = 0
    session_count = 0
    
    # Process session files
    for session_file in session_dir.glob('*.jsonl'):
        # Check file date
        try:
            file_time = datetime.fromtimestamp(session_file.stat().st_mtime)
            if file_time < start_date:
                continue
        except:
            pass
        
        # Parse JSONL
        try:
            with open(session_file) as f:
                for line in f:
                    try:
                        data = json.loads(line)
                        # Check if this is a message with assistant role
                        message = data.get('message', {})
                        if message.get('role') == 'assistant':
                            model = message.get('model', 'unknown')
                            usage = message.get('usage', {})
                            input_tokens = usage.get('input', 0)
                            output_tokens = usage.get('output', 0)
                            
                            if model != 'unknown' and (input_tokens > 0 or output_tokens > 0):
                                # Extract model name (e.g., "claude-sonnet-4-5" from "anthropic/claude-sonnet-4-5")
                                model_short = model.split('/')[-1]
                                
                                cost = calc_cost(input_tokens, output_tokens, model_short)
                                
                                model_stats[model_short]['cost'] += cost
                                model_stats[model_short]['input_tokens'] += input_tokens
                                model_stats[model_short]['output_tokens'] += output_tokens
                                total_cost += cost
                                session_count += 1
                    except json.JSONDecodeError:
                        continue
        except Exception as e:
            continue
    
    # Display results
    print(f"{Colors.BOLD}Period:{Colors.NC} {period} (since {start_date.strftime('%Y-%m-%d')})")
    print(f"{Colors.BOLD}Sessions analyzed:{Colors.NC} {session_count}\n")
    
    if session_count == 0:
        print(f"{Colors.YELLOW}No sessions found in this period.{Colors.NC}\n")
        sys.exit(0)
    
    print(f"{Colors.BOLD}Breakdown by Model:{Colors.NC}\n")
    
    for model in sorted(model_stats.keys()):
        stats = model_stats[model]
        cost = stats['cost']
        
        # Color based on cost
        if cost > 1.0:
            color = Colors.RED
        elif cost > 0.1:
            color = Colors.YELLOW
        else:
            color = Colors.GREEN
        
        print(f"{color}{model:<20}{Colors.NC} ${cost:>8.4f}  "
              f"{stats['input_tokens']:>10,} in  {stats['output_tokens']:>10,} out")
    
    print(f"\n{Colors.BLUE}{'━' * 50}{Colors.NC}")
    print(f"{Colors.BOLD}Total Cost:{Colors.NC} {Colors.GREEN}${total_cost:.4f}{Colors.NC}\n")
    
    # Save to data file
    data_file = Path.home() / '.openclaw' / 'workspace' / 'juno-tools' / 'cost-data.json'
    data_file.parent.mkdir(parents=True, exist_ok=True)
    
    with open(data_file, 'w') as f:
        json.dump({
            'lastUpdate': datetime.utcnow().isoformat() + 'Z',
            'period': period,
            'totalCost': round(total_cost, 4),
            'sessionCount': session_count,
            'modelBreakdown': {
                model: {
                    'cost': round(stats['cost'], 4),
                    'inputTokens': stats['input_tokens'],
                    'outputTokens': stats['output_tokens']
                }
                for model, stats in model_stats.items()
            }
        }, f, indent=2)
    
    print(f"{Colors.CYAN}💾 Data saved to: {data_file}{Colors.NC}")

if __name__ == '__main__':
    main()
