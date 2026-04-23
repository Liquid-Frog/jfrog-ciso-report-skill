---
name: jfrog-ciso-report
description: >-
  Generate a branded CISO Security & Curation HTML report from a JFrog
  Platform instance. Use when the user asks for a security report, curation
  report, CISO dashboard, executive security summary, weekly/monthly
  security report, blast prevention report, supply chain health report,
  or any request to summarize curation and vulnerability posture as an
  HTML deliverable. Produces a self-contained HTML file with charts,
  tables, and key observations derived from live JFrog data.
  Do NOT use for individual CVE lookups or single package checks — those
  are handled by the jfrog base skill and the package-safety workflow.
metadata:
  role: workflow
  author: Avinash G
---

# JFrog CISO Report Generator

## Execution behavior — CRITICAL

**Do NOT ask the user clarifying questions.** Execute the full workflow
immediately using these defaults unless the user explicitly specified
otherwise in their prompt:

- **Time window**: 30 days
- **Scope**: all repositories, all package types
- **Output**: single HTML file saved to `./jfrog-ciso-report-YYYY-MM-DD.html`
- **Sections**: all sections (KPIs, Risk, Compliance, Team, Audit Trail)
- **Logo**: use JFrog green frog SVG (inline)

If an API call fails or a feature is unavailable, skip that section silently
and note the gap in the info strip. Do not stop to ask the user what to do.

Run all data collection steps, then generate the HTML file, then tell the
user it is done and where the file is. Minimize conversational output during
execution — the report IS the deliverable.

## Prerequisites

- Read `../jfrog/SKILL.md` for JFrog Platform concepts, domain model, CLI setup, and API patterns.
- Read `../jfrog/references/jfrog-brand-html-report.md` for JFrog brand-aligned HTML styling rules.
- Required tools on PATH: `curl`, `jq`.

## When to use this skill

- User asks for a **CISO report**, **security summary**, or **executive dashboard**
- User asks to **summarize curation activity** as an HTML report
- User asks for a **weekly** or **monthly security report**
- User asks for a **blast prevention report** or **supply chain health report**
- User mentions generating a **branded report** from JFrog data

## Workflow overview

The report generation uses a **single collector script** that runs all API
calls in parallel and outputs one consolidated JSON. This minimizes agent
round-trips.

```
User requests CISO report
  │
  ├─ 1. Run collect-ciso-data.sh (one script, all data, parallel)
  ├─ 2. Read the output JSON
  ├─ 3. Compute derived metrics from the JSON
  ├─ 4. Generate Key Observations (AI-analyzed insights)
  └─ 5. Render HTML report from template
```

## Step 1: Run the collector script

Execute the collector script with the time window. It handles all API calls
in parallel and outputs a single JSON to stdout:

```bash
REPORT_DATA=$(bash <skill_path>/scripts/collect-ciso-data.sh ${DAYS:-30})
echo "$REPORT_DATA" > /tmp/ciso-report-data.json
```

`<skill_path>` is this skill's directory. The output JSON contains:

| Key | Content |
|-----|---------|
| `meta` | Instance URL, server ID, generation date, time window |
| `platform` | Repo list, curation entitlement, curated/uncurated types, unindexed repos |
| `curation` | Audit events, blocked/approved counts, block reasons, per-type breakdown, per-repo breakdown |
| `violations` | CVE severity distribution, violation types, top CVEs, component count |
| `storage` | Space usage, artifact counts, repo sizes |
| `builds` | Build count, recent builds |

If any section fails (feature not available, API error), that section
contains safe defaults (0 counts, empty arrays). The script never fails
entirely.

## Step 2: Read and understand the data

Parse the JSON. Key fields to extract for the report:

```bash
# Quick summary
echo "$REPORT_DATA" | jq '{
  instance: .meta.instance,
  window: .meta.window_label,
  blocked: .curation.blocked,
  approved: .curation.approved,
  critical_cves: .violations.by_severity.critical,
  high_cves: .violations.by_severity.high,
  curated_types: .platform.curated_types,
  uncurated_types: .platform.uncurated_types,
  unindexed_count: .platform.unindexed_count
}'
```

## Step 3: Compute derived metrics

From the collected data, compute:

- **Block rate per package type**: blocked / total requests per type
- **Block-then-upgrade detection**: find packages that were blocked at version X and later approved at version Y
- **Mean Time to Remediate**: average time between a block event and the corresponding approved upgrade
- **CVE aging buckets**: group unpatched critical CVEs by age (< 7d, 7-30d, 30-90d, > 90d)
- **Week-over-week trends**: if window ≥ 14 days, split data into weekly buckets for trend charts
- **Supply Chain Health Score**: 100 minus weighted penalties:
  - Each applicable critical CVE: -5 points
  - Each applicable high CVE: -2 points
  - Each blocked malicious package: -3 points (but also +2 for catching it)
  - Each exposed secret: -5 points
  - Repos without curation: -2 points each
  - Block-then-upgrade success: +3 points each

## Step 4: Generate Key Observations

Based on the collected data, write 3-5 short observations. Focus on:

- What's working well (e.g., "All blocks triggered by a single effective policy")
- What needs attention (e.g., "5 repos have no curation enabled")
- Smart developer behavior (e.g., "python-multipart blocked at 0.0.18, upgraded to 0.0.22 within 1 day")
- Trends (e.g., "Critical CVEs trending down over 5 weeks")

## Step 5: Render HTML report

Read `references/report-html-template.md` for the complete HTML template structure.

**Critical rules for the HTML output:**

1. **Single self-contained HTML file** — all CSS and JS inline, no external dependencies except Chart.js CDN and Google Fonts (Open Sans)
2. **JFrog logo** — use the SVG from the user's workspace if available, otherwise use the JFrog green frog logo from their assets directory
3. **Left brand bar** — narrow vertical bar with JFrog logo at top, no text, no menus
4. **Info strip** — instance URL, time window, curation-enabled types, gaps
5. **Sections in order**: KPIs → Risk Posture → Compliance → Team Behavior → Audit Trail
6. **Charts**: use Chart.js doughnut for severity, bar for weekly trends, line for CVE trends
7. **Font**: Open Sans from Google Fonts
8. **Colors**: `#40be46` (JFrog green), `#283248` (sidebar), `#e04040` (critical), `#f09030` (high), `#f0c030` (medium), `#7890a0` (low)
9. **Date shown once** — in the subtitle under the report title
10. **Footer**: "JFrog CISO Report · {instance} · Generated by JFrog Skills"

Write the final HTML file to the user's workspace (e.g., `./jfrog-ciso-report-YYYY-MM-DD.html`).

## Customization

Only if the user explicitly asked for it in their original prompt:

- Different time windows (7d, 30d, 90d) — apply directly, do not confirm
- Focus on specific repos or package types — filter data accordingly
- Additional sections — add after the standard sections
- PDF output — render HTML first, then convert if possible

Never ask "would you like me to customize anything?" — generate the standard report.