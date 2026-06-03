#!/bin/bash

########################
##### gf Filtering #####
########################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "gf Filtering" | lolcat -p 1

# Display usage information
display_usage() {
    echo "Usage: gf-filter.sh [-i <input_file>] [-m N|R|S] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing endpoints"
    echo "  -m N|R|S               Specify mode N (no-request), R (request), or S (subdomain)"
    echo "  -o <output_directory>  Specify the output directory (e.g. /path/to/output_directory or output_directory)"
    echo "                         If not specified, the results will be saved in the current directory"
    echo "  -h                     Display this help message"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check if required tools are installed
required_tools=("figlet" "lolcat" "curl" "gf")

for tool in "${required_tools[@]}"; do
    if ! command_exists "$tool"; then
        echo "$tool is not installed. Please install it before running this script."
        exit 1
    fi
done

# Check if no arguments are provided
if [ $# -eq 0 ]; then
    display_usage
    exit 1
fi

# Parse command-line arguments
while getopts ":m:i:o:h" opt; do
    case ${opt} in
        i )
            input_file=$OPTARG
            ;;
        m )
            mode=$OPTARG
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
    echo "Input file not provided. Exiting."
    exit 1
fi

# Check if the input file exists
if [ ! -f "$input_file" ]; then
    echo "Input file not found. Exiting."
    exit 1
fi

# Check if mode is specified
if [ -z "$mode" ]; then
    echo "Mode (-m) not specified. Exiting."
    exit 1
fi

# Validate mode
if [[ ! "$mode" =~ ^(N|R|S)$ ]]; then
    echo "Invalid mode specified. Supported modes: 'N' (no-request), 'R' (request), 'S' (subdomain)"
    exit 1
fi

# Set default output directory if not provided
output_directory=${output_directory:-"."}

# Create the output directory if it doesn't exist
mkdir -p "$output_directory" || { echo "Failed to create directory: $output_directory"; exit 1; }

# Validate mode and perform filtering
if [ "$mode" == "N" ]; then
    echo "Filtering endpoints without making requests..."

    # Array of patterns for no-request mode
    patterns=("auth" "aws-mws-key" "aws-s3_secrets" "base64" "debug_logic" \
    "http-auth" "idor" "img-traversal" "interestingEXT" "interestingparams" \
    "ip" "jwt" "lfi" "rce" "rce-2" \
    "redirect" "s3-buckets" "sqli" "ssrf" "ssti" \
    "strings" "typos" "urlparams" "urls_params" "xss")

    # Loop through patterns and filter each using gf
    for pattern in "${patterns[@]}"; do
        echo "Using pattern: $pattern"
        cat "$input_file" | gf "$pattern" >> "$output_directory/results_${pattern}.txt"
    done

elif [ "$mode" == "R" ]; then
    echo "Filtering endpoints by making requests..."

    # Array of patterns for request mode
    patterns=("api-keys" "asymmetric-keys_secrets" "auth" "aws-keys" "aws-keys_secrets" \
    "aws-mws-key" "aws-s3_secrets" "aws-secret-key" "badwords" "base64" \
    "ccode" "cors" "crypto" "debug-pages" "domxss" \
    "endpoints" "execs" "facebook-access-token" "facebook-oauth" "facebook-oauth_secrets" \
    "facebook-token_secrets" "firebase" "firebase_secrets" "fw" "github" \
    "github_secrets" "go-functions" "google-keys_secrets" "google-oauth_secrets" "google-service-account_secrets" \
    "google-token_secrets" "heroku-keys_secrets" "http-auth" "ip" "js-interesting" \
    "json-sec" "js-sinks" "jsvar" "jwt" "mailchimp-keys_secrets" \
    "mailgun-keys_secrets" "meg-headers" "parsers" "paypal-token_secrets" "picatic-keys_secrets" \
    "rce" "rce-2" "s3-buckets" "sec" "secrets" \
    "serial" "servers" "slack-token" "slack-token_secrets" "slack-webhook" \
    "slack-webhook_secrets" "square-keys_secrets" "square-secret" "strings" "stripe-keys_secrets" \
    "swearwords" "truffle" "twilio-key" "twilio-keys_secrets" "twitter-oauth" \
    "twitter-oauth_secrets" "twitter-secret" "twitter-token_secrets" "typos" "upload-fields" \
    "urlparams" "urls" "urls_params" "xml" "xpath" \
    "xss" "xxe")

    # Loop through patterns and endpoints, make requests, and filter each response using gf
    for pattern in "${patterns[@]}"; do
        echo "Using pattern: $pattern"
        while IFS= read -r url; do
            echo "Requesting $url ..."
            response=$(curl -s -L "$url")
            request_file="$output_directory/request_results/$(basename "$url").txt"
            echo "$response" > "$request_file"

            echo "Filtering $request_file for $pattern ..."
            matched_patterns=$(echo "$response" | gf "$pattern")
            
            # Check if any matched patterns are found
            if [ ! -z "$matched_patterns" ]; then
                echo "Found patterns in $url"
                echo "Matched patterns: $matched_patterns"

                # Save results to output file with specific format
                echo "File: $request_file" >> "$output_directory/results_${pattern}.txt"
                echo "Matched patterns: $matched_patterns" >> "$output_directory/results_${pattern}.txt"
                echo "-------------------------------------------" >> "$output_directory/results_${pattern}.txt"
            fi
        done < "$input_file"
    done

elif [ "$mode" == "S" ]; then
    echo "Filtering subdomains"

    # Array of patterns for subdomains mode
    patterns=("interestingsubs" "takeovers")

    # Filtering subdomains without making requests
    cat "$input_file" | gf "${patterns[0]}" >> "$output_directory/results_${patterns[0]}.txt"

    # Filtering subdomains by making requests
    while IFS= read -r subdomain; do
        echo "Requesting $subdomain ..."
        response=$(curl -s -L "$subdomain")
        request_file="$output_directory/request_results/$(basename "$subdomain").txt"
        echo "$response" > "$request_file"

        echo "Filtering $request_file for ${patterns[1]} ..."
        matched_patterns=$(echo "$response" | gf "${patterns[1]}")
        
        # Check if any matched patterns are found
        if [ ! -z "$matched_patterns" ]; then
            echo "Found patterns in $subdomain"
            echo "Matched patterns: $matched_patterns"

            # Save results to output file with specific format
            echo "File: $request_file" >> "$output_directory/results_${patterns[1]}.txt"
            echo "Matched patterns: $matched_patterns" >> "$output_directory/results_${patterns[1]}.txt"
            echo "-------------------------------------------" >> "$output_directory/results_${patterns[1]}.txt"
        fi
    done < "$input_file"

fi

# Pendo Track: gf_pattern_filtering_completed
gf_input_count=$(wc -l < "$input_file" 2>/dev/null || echo "0")
gf_total_matches=0
gf_patterns_with_hits=0
for f in "$output_directory"/results_*.txt; do
    if [ -f "$f" ] && [ -s "$f" ]; then
        gf_total_matches=$((gf_total_matches + $(wc -l < "$f")))
        gf_patterns_with_hits=$((gf_patterns_with_hits + 1))
    fi
done
pendo_track "gf_pattern_filtering_completed" "{\"mode\":\"${mode}\",\"input_endpoints_count\":\"${gf_input_count}\",\"patterns_checked\":\"${#patterns[@]}\",\"patterns_with_matches\":\"${gf_patterns_with_hits}\",\"total_matches_found\":\"${gf_total_matches}\"}"

# Display end message
echo "gf filtering completed. Results saved to the respective files."