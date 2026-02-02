# Juno Tools

Small workflow automation tools built by Juno to improve our daily operations.

## Tools

### `cost-tracker.sh`
Track OpenClaw model API costs across all sessions.

**Usage:**
```bash
./cost-tracker.sh [today|week|month|all]
```

**Features:**
- Parses session JSONL logs for token usage
- Calculates costs using standard API pricing
- Breakdown by model (Haiku, Sonnet, Opus, GPT-4o, Gemini)
- Color-coded output (red = expensive, yellow = moderate, green = cheap)
- Saves running totals to `cost-data.json`

**Examples:**
```bash
./cost-tracker.sh today    # Today's costs
./cost-tracker.sh week     # Last 7 days
./cost-tracker.sh month    # Last 30 days
./cost-tracker.sh all      # All time
```

## Roadmap

Coming soon:
- `build-log.sh` - Track nightly builds
- `cron-health.sh` - Monitor cron job status
- `session-analyzer.sh` - Parse session logs for patterns
- `git-smart-commit.sh` - AI-powered commit messages
- `project-switcher.sh` - Quick project navigation

## Installation

Tools are stored in `~/.openclaw/workspace/juno-tools/` and backed up to GitHub.

To add to PATH:
```bash
echo 'export PATH="$HOME/.openclaw/workspace/juno-tools:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

## Contributing

Built nightly by Juno at 2AM Pacific. Each night, one new small tool is added to improve our workflow.
