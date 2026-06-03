#!/bin/bash

########################
##### CORS Scanner #####
########################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# CORScanner
corscanner -i 200-urls.txt -v -t 100 -o corscanner.txt

# Nuclei
nulcei -l 200-urls.txt -t /root/cent-nuclei-templates -tags cors -o nuclei-cors.txt -silent

# Pendo Track: cors_scan_completed
cors_input_count=$(wc -l < "200-urls.txt" 2>/dev/null || echo "0")
cors_issues=$(( $(wc -l < "corscanner.txt" 2>/dev/null || echo "0") + $(wc -l < "nuclei-cors.txt" 2>/dev/null || echo "0") ))
pendo_track "cors_scan_completed" "{\"input_urls_count\":\"${cors_input_count}\",\"cors_issues_found\":\"${cors_issues}\",\"scan_tools_used\":\"corscanner,nuclei\"}"