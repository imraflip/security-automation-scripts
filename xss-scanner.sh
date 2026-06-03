#!/bin/bash

#######################
##### XSS Scanner #####
#######################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "XSS Scanner" | lolcat -p 1

# Display usage information
display_usage() {
    echo "Usage: xss-scanner.sh [-i <input_file>] [--cookie <cookie>] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing endpoints"
    echo "  --cookie <cookie>      Specify the cookie for authenticated scans"
    echo "  -o <output_directory>  Specify the output directory (default is current directory)"
    echo "  -h                     Display this help message"
}

# Parse command-line arguments
while getopts ":i:-:o:h" opt; do
    case ${opt} in
        i )
            input_file=$OPTARG
            ;;
        - )
            case ${OPTARG} in
                cookie)
                    cookie="${!OPTIND}"; OPTIND=$(( $OPTIND + 1 ))
                    ;;
                *)
                    echo "Invalid option: --$OPTARG" >&2
                    display_usage
                    exit 1
                    ;;
            esac
            ;;
        o )
            output_directory=$OPTARG
            ;;
        h )
            display_usage
            exit 0
            ;;
        \? )
            echo "Invalid option: -$OPTARG" >&2
            display_usage
            exit 1
            ;;
        : )
            echo "Option -$OPTARG requires an argument." >&2
            display_usage
            exit 1
            ;;
    esac
done
shift $((OPTIND -1))

# Check if the input file is provided
if [ -z "$input_file" ]; then
    echo "Error: Input file not provided. Exiting script."
    exit 1
fi

# Check if the input file exists before proceeding
if [ ! -f "$input_file" ]; then
    echo "Error: Input file not found. Exiting script."
    exit 1
fi

# Set default output directory if not provided
output_directory=${output_directory:-"."}

# Create the output directory if it doesn't exist
mkdir -p "$output_directory" || { echo "Failed to create directory: $output_directory"; exit 1; }

# Define the temporary file for fuzzable endpoints
tmp_file="$output_directory/tmp-xss.txt"
fuzzable_file="$output_directory/fuzzable.txt"

# Generate fuzzable endpoints
cat "$input_file" | uro | grep -aiE '?' | qsreplace FUZZ > "$tmp_file"
cat "$input_file" | uro | gf xss | qsreplace FUZZ >> "$tmp_file"
cat "$tmp_file" | sort -u | anew "$fuzzable_file"

# Unauthenticated XSS Scanning
echo "Running unauthenticated XSS scanning..."

# Reflected XSS
cat "$fuzzable_file" | Gxss -p FUZZ -c 100 | dalfox pipe --skip-mining-dom --follow-redirects --ignore-return 403,404 --no-color --skip-bav --waf-evasion -o "$output_directory/unauth-rxss-results.txt" --silence
cat gf-xss.txt | qsreplace $payloadsreflect | freq | grep -iv "Not Vulnerable" | anew -q freq-rxss.txt

# DOM XSS
cat "$fuzzable_file" | Gxss -p FUZZ -c 100 | dalfox pipe --deep-domxss --follow-redirects --ignore-return 403,404 --no-color --skip-bav --waf-evasion -o "$output_directory/unauth-dxss-results.txt" --silence

# Blind XSS
payloads_file=~/Wordlists/Blind-XSS/payloads.txt
headers_file=~/Wordlists/Blind-XSS/headers.txt

# Check if both payloads and headers files exist before proceeding
if [ ! -f "$payloads_file" ] && [ ! -f "$headers_file" ]; then
    echo "Error: Payloads and headers files not found. Exiting script."
    exit 1
elif [ ! -f "$payloads_file" ]; then
    echo "Error: Payloads file not found. Exiting script."
    exit 1
elif [ ! -f "$headers_file" ]; then
    echo "Error: Headers file not found. Exiting script."
    exit 1
fi

cat "$input_file" | uro | dalfox pipe --follow-redirects --ignore-return 403,404 --no-color --skip-bav --skip-mining-all --skip-headless --skip-grepping --waf-evasion -b sh1.icu --silence

# Loop through payloads and headers and run bxss
while IFS= read -r payload; do
    payload="'$payload'"  # Add single quotes around payload
    while IFS= read -r header; do
        header="\"$header\""  # Add double quotes around header
        cat "$fuzzable_file" | bxss -appendMode -payload "$payload" -parameters -concurrency 100
        cat endpoints.txt | uro | bxss -payload "$payload" -header "$header" -concurrency 100
    done < "$headers_file"
done < "$payloads_file"

# Authenticated XSS Scanning (if cookie is provided)
if [ -n "$cookie" ]; then
    echo "Running authenticated XSS scanning..."
    
    # Reflected XSS
    cat "$fuzzable_file" | Gxss -p FUZZ -c 100 | dalfox pipe --cookie "$cookie" --skip-mining-dom --follow-redirects --ignore-return 403,404 --no-color --skip-bav --waf-evasion -o "$output_directory/auth-rxss-results.txt" --silence
    
    # DOM XSS
    cat "$fuzzable_file" | Gxss -p FUZZ -c 100 | dalfox pipe --cookie "$cookie" --deep-domxss --follow-redirects --ignore-return 403,404 --no-color --skip-bav --waf-evasion -o "$output_directory/auth-dxss-results.txt" --silence

    # Blind XSS
    cat "$input_file" | uro | dalfox pipe --cookie "$cookie" --follow-redirects --ignore-return 403,404 --no-color --skip-bav --skip-mining-all --skip-headless --skip-grepping --waf-evasion -b sh1.icu --silence
fi

# Pendo Track: xss_vulnerability_found (for each results file with findings)
for xss_result_file in "$output_directory"/unauth-rxss-results.txt "$output_directory"/unauth-dxss-results.txt "$output_directory"/auth-rxss-results.txt "$output_directory"/auth-dxss-results.txt; do
    if [ -f "$xss_result_file" ] && [ -s "$xss_result_file" ]; then
        xss_type="reflected"
        echo "$xss_result_file" | grep -q "dxss" && xss_type="dom"
        xss_auth="false"
        echo "$xss_result_file" | grep -q "auth-" && xss_auth="true"
        xss_vuln_count=$(wc -l < "$xss_result_file" 2>/dev/null || echo "0")
        pendo_track "xss_vulnerability_found" "{\"vulnerability_type\":\"xss\",\"xss_subtype\":\"${xss_type}\",\"authenticated\":\"${xss_auth}\",\"findings_count\":\"${xss_vuln_count}\"}"
    fi
done

# Pendo Track: xss_scan_completed
target_ep_count=$(wc -l < "$fuzzable_file" 2>/dev/null || echo "0")
reflected_found=$(wc -l < "$output_directory/unauth-rxss-results.txt" 2>/dev/null || echo "0")
dom_found=$(wc -l < "$output_directory/unauth-dxss-results.txt" 2>/dev/null || echo "0")
is_auth="false"
[ -n "$cookie" ] && is_auth="true"
pendo_track "xss_scan_completed" "{\"target_endpoints_count\":\"${target_ep_count}\",\"reflected_xss_found\":\"${reflected_found}\",\"dom_xss_found\":\"${dom_found}\",\"authenticated\":\"${is_auth}\"}"

echo "XSS scanning completed. Results saved in $output_directory."
