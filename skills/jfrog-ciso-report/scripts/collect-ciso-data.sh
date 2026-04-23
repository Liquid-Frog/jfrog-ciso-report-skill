#!/bin/bash
set -uo pipefail
# ═══════════════════════════════════════════════════════════════
#  JFrog CISO Report — Data Collector
#  Runs all API calls in parallel, outputs one consolidated JSON.
#
#  Usage: bash collect-ciso-data.sh [DAYS]
#  Default: 30 days
#  Output: prints JSON to stdout
#
#  Author: Avinash G
# ═══════════════════════════════════════════════════════════════

DAYS="${1:-30}"
TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

# ─── Date range (macOS + Linux compatible) ───
if date -v-1d +%Y 2>/dev/null 1>/dev/null; then
  DATE_FROM=$(date -v-${DAYS}d +%Y-%m-%dT00:00:00.000Z)
else
  DATE_FROM=$(date -d "${DAYS} days ago" +%Y-%m-%dT00:00:00.000Z)
fi
DATE_TO=$(date +%Y-%m-%dT23:59:59.999Z)
GEN_DATE=$(date +%Y-%m-%d)

# ─── Verify jf is working ───
if ! jf rt ping &>/dev/null; then
  echo '{"error":"JFrog CLI not configured or instance unreachable. Run: jf config add"}' >&2
  exit 1
fi

# ─── Get the DEFAULT server (not just the first one) ───
SERVER_ID=$(jf config show 2>/dev/null | awk '/^  Default:.*true/{found=1} found && /Server ID:/{print $NF; exit}')
JFROG_URL=$(jf config show "$SERVER_ID" 2>/dev/null | grep "Url:" | head -1 | awk '{print $NF}')

# ═══════════════════════════════════════════════════════════════
#  Parallel data collection — each writes to a temp file
# ═══════════════════════════════════════════════════════════════

collect_repos() {
  jf rt curl -s -XGET /api/repositories 2>/dev/null | jq '[.[] | {key, type, packageType}]' > "$TMPDIR/repos.json" 2>/dev/null || echo '[]' > "$TMPDIR/repos.json"
}

collect_curation() {
  local RAW="$TMPDIR/curation_raw.json"
  jf xr curl -s "/api/v1/curation/audit?from=${DATE_FROM}&to=${DATE_TO}&num_of_rows=1000" > "$RAW" 2>/dev/null || echo '{"packages_audit":[]}' > "$RAW"
  jq '{
    total: (.packages_audit // [] | length),
    blocked: [(.packages_audit // [])[] | select(.action == "blocked")] | length,
    approved: [(.packages_audit // [])[] | select(.action != "blocked")] | length,
    blocked_packages: [(.packages_audit // [])[] | select(.action == "blocked") | {
      package: .package_name, version: .package_version, type: .package_type,
      repo: .repo, policy: .policy_name, reason: .blocked_reason,
      user: .user, timestamp: .event_timestamp
    }],
    approved_packages: [(.packages_audit // [])[] | select(.action != "blocked") | {
      package: .package_name, version: .package_version, type: .package_type,
      repo: .repo, policy: .policy_name, timestamp: .event_timestamp
    }],
    blocked_reasons: [(.packages_audit // [])[] | select(.action == "blocked") | .blocked_reason // "Unknown"]
      | group_by(.) | map({reason: .[0], count: length}) | sort_by(-.count),
    by_package_type: [(.packages_audit // [])[] | .package_type // "unknown"]
      | group_by(.) | map({type: .[0], count: length}) | sort_by(-.count),
    blocked_by_type: [(.packages_audit // [])[] | select(.action == "blocked") | .package_type // "unknown"]
      | group_by(.) | map({type: .[0], count: length}) | sort_by(-.count),
    by_repo: [(.packages_audit // [])[] | {repo: (.repo // "unknown"), action}]
      | group_by(.repo) | map({
          repo: .[0].repo, total: length,
          blocked: [.[] | select(.action == "blocked")] | length,
          approved: [.[] | select(.action != "blocked")] | length
        }) | sort_by(-.blocked),
    curated_types: [(.packages_audit // [])[] | .package_type // empty] | unique
  }' "$RAW" > "$TMPDIR/curation.json" 2>/dev/null || echo '{"total":0,"blocked":0,"approved":0,"curated_types":[]}' > "$TMPDIR/curation.json"
}

collect_violations() {
  local RAW="$TMPDIR/violations_raw.json"
  jf xr curl -s "/api/v1/violations?from=${DATE_FROM}&to=${DATE_TO}&num_of_rows=500&order_by=severity&direction=desc" > "$RAW" 2>/dev/null || echo '{"violations":[]}' > "$RAW"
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
    top_cves: [(.violations // [])[] | select(.cve != null and .cve != "")]
      | sort_by(if .severity == "Critical" then 0 elif .severity == "High" then 1 elif .severity == "Medium" then 2 else 3 end)
      | .[0:10] | map({cve: .cve, severity: .severity, cvss: (.cvss_v3 // .cvss_v2 // "N/A"), component: .component}),
    unique_components: [(.violations // [])[] | .component // empty] | unique | length
  }' "$RAW" > "$TMPDIR/violations.json" 2>/dev/null || echo '{"total":0,"by_severity":{"critical":0,"high":0,"medium":0,"low":0},"by_type":[],"top_cves":[],"unique_components":0}' > "$TMPDIR/violations.json"
}

collect_storage() {
  jf rt curl -s "/api/storageinfo" 2>/dev/null | jq '{
    total_space: .binariesSummary.binariesSize,
    artifacts_count: .binariesSummary.artifactsCount,
    items_count: .binariesSummary.itemsCount,
    repos: [(.repositoriesSummaryList // [])[] | {
      key: .repoKey, type: .repoType, packageType: .packageType,
      usedSpace: .usedSpace, filesCount: .filesCount
    }] | sort_by(.filesCount) | reverse | .[0:15]
  }' > "$TMPDIR/storage.json" 2>/dev/null || echo '{}' > "$TMPDIR/storage.json"
}

collect_builds() {
  jf rt curl -s "/api/build" 2>/dev/null | jq '{
    total: (.builds // [] | length),
    recent: [(.builds // [])[] | {name: .uri, last: .lastStarted}] | sort_by(.last) | reverse | .[0:10]
  }' > "$TMPDIR/builds.json" 2>/dev/null || echo '{"total":0}' > "$TMPDIR/builds.json"
}

collect_entitlement() {
  local CURATION
  CURATION=$(jf rt curl -s -XGET /api/system/version 2>/dev/null | jq -r 'if .addons and (.addons | index("curation")) then "true" else "false" end' 2>/dev/null || echo "false")
  echo "{\"curation_entitled\": $CURATION}" > "$TMPDIR/entitlement.json"
}

collect_indexed() {
  jf xr curl -s "/api/v1/binMgr/default/repos" 2>/dev/null | jq '{
    indexed: [(.indexed_repos // [])[] | .name]
  }' > "$TMPDIR/indexed.json" 2>/dev/null || echo '{"indexed":[]}' > "$TMPDIR/indexed.json"
}

# ═══ Run all in parallel ═══
collect_repos &
collect_curation &
collect_violations &
collect_storage &
collect_builds &
collect_entitlement &
collect_indexed &
wait

# ═══════════════════════════════════════════════════════════════
#  Merge everything into one JSON
# ═══════════════════════════════════════════════════════════════

jq -n \
  --arg instance "$JFROG_URL" \
  --arg server_id "$SERVER_ID" \
  --arg gen_date "$GEN_DATE" \
  --arg date_from "$DATE_FROM" \
  --arg date_to "$DATE_TO" \
  --arg days "$DAYS" \
  --slurpfile repos "$TMPDIR/repos.json" \
  --slurpfile curation "$TMPDIR/curation.json" \
  --slurpfile violations "$TMPDIR/violations.json" \
  --slurpfile storage "$TMPDIR/storage.json" \
  --slurpfile builds "$TMPDIR/builds.json" \
  --slurpfile entitlement "$TMPDIR/entitlement.json" \
  --slurpfile indexed "$TMPDIR/indexed.json" \
'{
  meta: {
    instance: $instance,
    server_id: $server_id,
    generated: $gen_date,
    date_from: $date_from,
    date_to: $date_to,
    window_days: ($days | tonumber),
    window_label: "\($days) days"
  },
  platform: {
    repos: $repos[0],
    repo_count: ($repos[0] | length),
    curation_entitled: $entitlement[0].curation_entitled,
    curated_types: ($curation[0].curated_types // []),
    all_package_types: ([$repos[0][]?.packageType // empty] | unique),
    uncurated_types: (([$repos[0][]?.packageType // empty] | unique) - ($curation[0].curated_types // [])),
    indexed_repos: ($indexed[0].indexed // []),
    unindexed_repos: ([$repos[0][].key] - ($indexed[0].indexed // [])),
    unindexed_count: (([$repos[0][].key] - ($indexed[0].indexed // [])) | length)
  },
  curation: $curation[0],
  violations: $violations[0],
  storage: $storage[0],
  builds: $builds[0]
}'