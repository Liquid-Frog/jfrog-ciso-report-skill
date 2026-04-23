# JFrog CISO Report Skill

A custom JFrog Skill that generates branded CISO Security & Curation reports from your JFrog Platform instance.

## What it does

When you say:

```
Generate my CISO report for the last 30 days
```

The AI agent:
1. Reads the skill instructions
2. Pulls live data from your JFrog instance (curation, Xray, repos, builds)
3. Computes derived metrics (block rates, MTTR, health score, trends)
4. Writes key observations analyzing the data
5. Produces a single self-contained HTML file with charts and tables

The output is identical in structure every time — same layout, same sections, same branding. Only the data and observations change.

## Installation

### If you already have JFrog Skills installed

```bash
# From this repo (local)
npx skills add . --skill jfrog-ciso-report

# Or manually — copy the skill folder
cp -r skills/jfrog-ciso-report ~/.agents/skills/
```

### Manual installation

```bash
# Copy to wherever your agent reads skills from
cp -r skills/jfrog-ciso-report ~/.agents/skills/

# For Antigravity
ln -s ~/.agents/skills/jfrog-ciso-report ~/.antigravity/skills/jfrog-ciso-report

# For Claude Code (auto-detected from ~/.agents/skills/ or .skills/ in workspace)
```

## Prerequisites

- JFrog CLI (`jf`) configured and authenticated
- `curl` and `jq` on PATH
- The base `jfrog` skill installed (it's a dependency)

## Usage

### Basic usage

```
Generate a CISO security report
```

### With time window

```
Generate a CISO report for the last 7 days
```

```
Create a monthly security report for March 2026
```

### Focused reports

```
Generate a curation-focused CISO report for liquid-pypi-remote
```

```
Create a blast prevention report showing what was blocked this month
```

### Example prompts that trigger this skill

- "Generate my CISO report"
- "Create a weekly security summary as HTML"
- "Show me a curation dashboard report"
- "Produce an executive security report for the last 30 days"
- "Generate a supply chain health report"
- "Build a blast prevention report"

## Output

A single HTML file: `jfrog-ciso-report-YYYY-MM-DD.html`

### Sections included

1. **Info Strip** — instance, time window, curation coverage, gaps
2. **KPIs** — blocked, approved, critical CVEs, secrets, blast prevention
3. **Risk Reduction** — CVE severity doughnut, contextual analysis, CVE aging, trends
4. **Compliance** — policy coverage, SBOM, policy effectiveness
5. **Team Behavior** — blocked package types, developer upgrade response
6. **Audit Trail** — full curation event table, repo risk summary

## Ensuring consistent reports

The skill produces the same report structure every time because:

- The SKILL.md defines the exact workflow (steps 1-8)
- `references/report-data-collection.md` specifies the exact API calls and jq parsing
- `references/report-html-template.md` defines the exact HTML layout, colors, fonts, and chart config
- The agent follows these files deterministically — no improvisation on structure

What changes between runs: the data, the derived metrics, and the Key Observations (which the AI writes based on what it sees in the data).

## Customization

To modify the report for your organization:

1. **Add your logo**: place your SVG logo file in the workspace and tell the agent to use it
2. **Change sections**: edit `SKILL.md` to add/remove sections from the workflow
3. **Modify styling**: edit `references/report-html-template.md` color tokens
4. **Add new data sources**: extend `references/report-data-collection.md` with new API calls

## File structure

```
skills/jfrog-ciso-report/
├── SKILL.md                              # Agent entry point (workflow definition)
└── references/
    ├── report-data-collection.md         # Exact API calls and parsing
    └── report-html-template.md           # HTML layout, colors, chart config
```
