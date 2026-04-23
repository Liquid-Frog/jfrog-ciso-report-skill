# Report Data Collection

Exact API calls and parsing logic for each data category. All calls use the
`jf` CLI tiered approach from the base `jfrog` skill.

## Platform Metadata

### Instance URL

```bash
JFROG_URL=$(jf config show 2>/dev/null | grep "Url:" | head -1 | awk '{print $NF}')
SERVER_ID=$(jf config show 2>/dev/null | grep "Server ID:" | head -1 | awk '{print $NF}')
```

### Curation entitlement

```bash
CURATION_ENTITLED=$(jf rt curl -s -XGET /api/system/version | jq -r '.addons | if index("curation") then "true" else "false" end')
```

### Repository list with types

```bash
REPOS_JSON=$(jf rt curl -s -XGET /api/repositories)
REPO_COUNT=$(echo "$REPOS_JSON" | jq 'length')
REPO_TYPES=$(echo "$REPOS_JSON" | jq -r '[.[] | {key, type, packageType}]')
```

### Curation-enabled package types

Curation applies to remote repositories. Query which remote repos have
curation policies by checking the curation audit — package types that
appear in audit events are curated:

```bash
CURATED_TYPES=$(jf xr curl -s "/api/v1/curation/audit?from=${DATE_FROM}&to=${DATE_TO}&num_of_rows=1000" \
  | jq -r '[.packages_audit[]?.package_type // empty] | unique | .[]')
```

### Repos missing Xray indexing

```bash
INDEXED_REPOS=$(jf xr curl -s "/api/v1/binMgr/default/repos" \
  | jq -r '[.indexed_repos[]?.name // empty]')
ALL_REPOS=$(echo "$REPOS_JSON" | jq -r '[.[].key]')
# Compare to find unindexed repos
```

## Curation Data

### Audit events

```bash
OUT="/tmp/curation-audit-$$.json"
jf xr curl -s "/api/v1/curation/audit?from=${DATE_FROM}&to=${DATE_TO}&num_of_rows=1000" \
  -o "$OUT"
```

### Parse into summary

```bash
jq '{
  total: (.packages_audit // [] | length),
  blocked: [(.packages_audit // [])[] | select(.action == "blocked")] | length,
  approved: [(.packages_audit // [])[] | select(.action != "blocked")] | length,
  
  blocked_packages: [(.packages_audit // [])[] | select(.action == "blocked") | {
    package: .package_name,
    version: .package_version,
    type: .package_type,
    repo: .repo,
    policy: .policy_name,
    reason: .blocked_reason,
    user: .user,
    timestamp: .event_timestamp
  }],
  
  approved_packages: [(.packages_audit // [])[] | select(.action != "blocked") | {
    package: .package_name,
    version: .package_version,
    type: .package_type,
    repo: .repo,
    policy: .policy_name,
    timestamp: .event_timestamp
  }],
  
  blocked_reasons: [(.packages_audit // [])[] | select(.action == "blocked") | .blocked_reason // "Unknown"]
    | group_by(.) | map({reason: .[0], count: length}) | sort_by(-.count),
  
  by_package_type: [(.packages_audit // [])[] | .package_type // "unknown"]
    | group_by(.) | map({type: .[0], count: length}) | sort_by(-.count),
  
  blocked_by_type: [(.packages_audit // [])[] | select(.action == "blocked") | .package_type // "unknown"]
    | group_by(.) | map({type: .[0], count: length}) | sort_by(-.count),
    
  by_repo: [(.packages_audit // [])[] | {repo: .repo, action: .action}]
    | group_by(.repo) | map({
        repo: .[0].repo,
        total: length,
        blocked: [.[] | select(.action == "blocked")] | length,
        approved: [.[] | select(.action != "blocked")] | length
      }) | sort_by(-.blocked)
}' "$OUT"
```

## Security Data

### Violations (Xray)

```bash
OUT="/tmp/violations-$$.json"
jf xr curl -s "/api/v1/violations?from=${DATE_FROM}&to=${DATE_TO}&num_of_rows=500&order_by=severity&direction=desc" \
  -o "$OUT"
```

### Parse violations

```bash
jq '{
  total: (.violations // [] | length),
  by_severity: {
    critical: [(.violations // [])[] | select(.severity == "Critical")] | length,
    high: [(.violations // [])[] | select(.severity == "High")] | length,
    medium: [(.violations // [])[] | select(.severity == "Medium")] | length,
    low: [(.violations // [])[] | select(.severity == "Low")] | length
  },
  by_type: [(.violations // [])[] | .type // "unknown"]
    | group_by(.) | map({type: .[0], count: length}),
  top_cves: [(.violations // [])[] | select(.cve != null)] | sort_by(.severity) | .[0:10]
    | map({cve: .cve, severity: .severity, cvss: (.cvss_v3 // .cvss_v2 // "N/A"), component: .component})
}' "$OUT"
```

### Xray scan summary for specific repos

For repos with Docker or significant content, get artifact-level summary:

```bash
# For each key repo:
jf xr curl -s -XPOST "/api/v1/summary/artifact" \
  -H "Content-Type: application/json" \
  -d '{"paths":["<repo-key>/"]}' 
```

### Exposure findings (Advanced Security)

If Xray Advanced Security is available:

```bash
# Secrets
jf xr curl -s "/api/v1/exposures?category=secrets&num_of_rows=100" 2>/dev/null

# IaC
jf xr curl -s "/api/v1/exposures?category=iac&num_of_rows=100" 2>/dev/null

# Application security
jf xr curl -s "/api/v1/exposures?category=applications&num_of_rows=100" 2>/dev/null
```

If the endpoint returns 404 or error, the instance doesn't have Advanced Security — record 0 for each category.

## Storage & Build Data

### Storage summary

```bash
jf rt curl -s "/api/storageinfo" | jq '{
  total_space: .binariesSummary.binariesSize,
  artifacts_count: .binariesSummary.artifactsCount,
  repos: [(.repositoriesSummaryList // [])[] | {
    key: .repoKey, type: .repoType, packageType: .packageType,
    usedSpace: .usedSpace, filesCount: .filesCount
  }] | sort_by(.usedSpace) | reverse | .[0:15]
}'
```

### Build count

```bash
jf rt curl -s "/api/build" | jq '{
  total: (.builds // [] | length),
  recent: [(.builds // [])[] | {name: .uri, last: .lastStarted}] | sort_by(.last) | reverse | .[0:10]
}'
```

### SBOM component count (from Xray scan)

Derive from the scan summary or violations data — count unique components across all violations:

```bash
# From violations data already collected:
jq '[(.violations // [])[] | .component] | unique | length' "$VIOLATIONS_OUT"
```

## Parallelization

Steps 2-5 are independent reads. Run them in parallel using background subshells:

```bash
# Collect all data in parallel
collect_platform_meta &
collect_curation_data &
collect_security_data &
collect_storage_build &
wait
```

Each function should write its JSON output to a temp file. After `wait`, read all files and compute derived metrics.

## Error handling

- If an API returns 404 or 403, the feature is not available — record 0 or "N/A" and note it in the info strip as a gap.
- If `jf` CLI is not configured, stop and instruct the user to run `jf config add`.
- If curation is not entitled, skip curation sections and note it in the info strip.
- Always produce a report even with partial data — missing sections are better than no report.
