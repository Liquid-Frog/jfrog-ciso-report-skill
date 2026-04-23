# Report HTML Template

Exact structure and styling for the CISO report HTML output. The agent must
produce a **single self-contained HTML file** matching this structure. Replace
all `{{PLACEHOLDER}}` values with collected data.

## External dependencies (CDN only)

```html
<script src="https://cdnjs.cloudflare.com/ajax/libs/Chart.js/4.4.4/chart.umd.min.js"></script>
<link href="https://fonts.googleapis.com/css2?family=Open+Sans:wght@400;500;600;700;800&family=IBM+Plex+Mono:wght@400;500;600&display=swap" rel="stylesheet">
```

## Layout structure

```
┌──────┬──────────────────────────────────────────────┐
│      │  Title + Subtitle                            │
│ Logo │  Info Strip (chips)                          │
│      │  ─────────────────────────────────────────── │
│      │  KPIs (5 across)                             │
│      │  ─────────────────────────────────────────── │
│      │  Risk Reduction (3 cards)                    │
│  56  │  Charts (2 across)                           │
│  px  │  ─────────────────────────────────────────── │
│      │  Compliance (3 cards)                        │
│      │  ─────────────────────────────────────────── │
│      │  Team Behavior (2 cards)                     │
│      │  Audit Trail + Repo Risk (2 cols)            │
│      │  ─────────────────────────────────────────── │
│      │  Footer                                      │
└──────┴──────────────────────────────────────────────┘
```

## Color tokens

```css
--bg: #f4f5f7;          /* Page background */
--surface: #fff;         /* Card background */
--surface-alt: #fafbfc;  /* Table header, alt rows */
--border: #e4e7ec;       /* Card borders */
--border-lt: #eef0f4;    /* Table row borders */
--bar: #283248;          /* Left brand bar */
--frog: #40be46;         /* JFrog green accent */
--frog-lt: #e8f8e9;      /* Green badge background */
--frog-dk: #2d8a32;      /* Green text */
--text: #1a2b4a;         /* Primary text */
--text2: #5a6a82;        /* Secondary text */
--muted: #8f9bb3;        /* Muted labels */
--crit: #e04040;         /* Critical severity */
--crit-bg: #fef2f2;
--high: #f09030;         /* High severity */
--high-bg: #fff7ed;
--med: #f0c030;          /* Medium severity */
--low: #7890a0;          /* Low severity */
--blue: #4a8af0;         /* Info/secrets */
--purple: #7c5cbf;       /* Blast prevention */
--teal: #20a0a0;         /* Operational */
```

## Left brand bar

Narrow (56px) vertical bar, background `var(--bar)`, sticky full height.
Contains only the JFrog frog logo SVG at the top. No text, no menus.

If the user has provided a JFrog logo SVG file, inline its `<path>` data.
Otherwise use the standard JFrog green frog logo path data.

## Header section

```html
<h1><span style="color: var(--frog)">CISO</span> Security & Curation Report</h1>
<div class="subtitle">
  Generated {{DATE}} · Powered by JFrog Skills
</div>
```

## Info strip

Row of pill-shaped chips. Include all of these:

| Chip | Content |
|------|---------|
| Instance | `{{JFROG_URL}}` |
| Window | `{{DAYS}} days` |
| Curation enabled for | Green dots + type names for each curated package type |
| Not curated | Red dots + type names for package types without curation |
| Repos missing Xray | `{{COUNT}} of {{TOTAL}}` — in red if > 0 |

## KPI cards (5 across)

Each KPI card has a 3px colored top border, a label, a large number, and a
delta indicator.

| KPI | Color | Value | Delta |
|-----|-------|-------|-------|
| Packages Blocked | red | `{{BLOCKED_COUNT}}` | vs previous period |
| Packages Approved | green | `{{APPROVED_COUNT}}` | adoption trend |
| Critical + High CVEs | orange | `{{CRIT_HIGH_COUNT}}` | applicable count |
| Secrets Exposed | blue | `{{SECRETS_COUNT}}` | new this period |
| Blast Prevention | purple | `{{BLOCKED_COUNT}}` | catch rate |

## Section: Risk Reduction & Posture

Three cards in a row:

### Card 1: CVE Severity
- Chart.js doughnut (cutout 70%) with Critical/High/Medium/Low
- Total in center of doughnut
- Legend rows to the right of the chart with colored dots and counts

### Card 2: Contextual Analysis
- Large `0` or count of applicable CVEs (this is the hero number)
- Sub-cards: "Not Applicable" count (green bg) and "Pending" count (gray bg)
- Coverage percentage badge

### Card 3: Critical CVE Aging
- Four pill boxes: `< 7d`, `7-30d`, `30-90d`, `> 90d`
- The `> 90d` pill gets red background if count > 0
- MTTR stat below

### Two charts row:
- **Blocked vs Approved** — grouped bar chart by week (Chart.js bar)
- **Critical CVE Trend** — line chart by week (Chart.js line, filled)

## Section: Compliance & Audit

Three cards in a row:

### Card 1: Policy Coverage
- Chart.js doughnut showing % repos with curation
- Sub-pills: "X protected" (green) and "Y unprotected" (red)

### Card 2: SBOM & Violations
- Large SBOM component count
- Sub-pills: violation count and license issue count

### Card 3: Policy Effectiveness
- Horizontal bar rows for each policy type (Security, CVSS Block, License, Operational)
- Fill width proportional to count

## Section: Team & Developer Behavior

Two cards:

### Card 1: Most Blocked Package Types
- Bar rows for each type (PyPI, npm, Maven, Gradle)
- Show `blocked / total` ratio
- Summary text below

### Card 2: Developer Response to Blocks
- Table: Package | Blocked Version | Upgraded To | Time | Status
- Populate from block-then-upgrade detection
- Summary stats below: Upgrade Rate %, MTTR, Repeat Offenders count

## Section: Audit Trail + Repo Risk

Two columns (wider left, narrower right):

### Left: Curation Audit Trail
- Table with Status badge, Package, Version, Type badge, Repo, Policy, Date
- Show all events sorted by date descending
- Status badges: red "Blocked" or green "Approved"

### Right: Repo Risk
- Table: Repository | Blocked | Approved | Rate
- Below table: Exposure Summary (Malicious Packages, Secrets, IaC, AppSec)

## Footer

Single line:

```
JFrog CISO Report · {{INSTANCE}} · Generated by JFrog Skills
```

## Chart.js configuration

All charts use:

```javascript
Chart.defaults.font.family = "'Open Sans', sans-serif";
Chart.defaults.font.size = 10;
```

Doughnut charts: `cutout: '70%'`, no legend, borderWidth 0.
Bar charts: `borderRadius: 3`, `barPercentage: 0.45`, grid only on Y axis.
Line charts: `tension: 0.3`, `pointRadius: 3`, filled with low opacity.

## File naming

Save as: `jfrog-ciso-report-{{YYYY-MM-DD}}.html`

Where `{{YYYY-MM-DD}}` is the generation date.
