#!/bin/bash

############################################
#========== Pendo Track Event Utility =====#
############################################

# TODO: Set PENDO_TRACK_EVENT_SECRET to your Pendo Track Event integration key.
# This is required for server-side track events to reach Pendo.
# Export it as an environment variable or set it here:
# PENDO_TRACK_EVENT_SECRET="your-integration-key-here"

PENDO_DATA_HOST="${PENDO_DATA_HOST:-https://data.pendo.io}"

# pendo_track sends a server-side track event to the Pendo Track API.
# Usage: pendo_track "event_name" '{"property1":"value1","property2":"value2"}'
# The function is non-blocking and will not cause script failures if tracking fails.
pendo_track() {
    local event_name="$1"
    local properties="${2:-{\}}"
    local visitor_id="${PENDO_VISITOR_ID:-system}"
    local account_id="${PENDO_ACCOUNT_ID:-system}"
    local timestamp
    timestamp=$(date +%s%3N 2>/dev/null || echo "$(date +%s)000")

    # Skip if integration key is not configured
    if [ -z "$PENDO_TRACK_EVENT_SECRET" ]; then
        return 0
    fi

    # Fire-and-forget: send in background so it doesn't block the script
    (curl -s -o /dev/null -w "" -X POST "${PENDO_DATA_HOST}/data/track" \
        -H "Content-Type: application/json" \
        -H "x-pendo-integration-key: ${PENDO_TRACK_EVENT_SECRET}" \
        -d "{
            \"type\": \"track\",
            \"event\": \"${event_name}\",
            \"visitorId\": \"${visitor_id}\",
            \"accountId\": \"${account_id}\",
            \"timestamp\": ${timestamp},
            \"properties\": ${properties}
        }" 2>/dev/null) &
}
