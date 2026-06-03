#!/bin/bash

###########################
##### Grepping Secret #####
###########################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "Grepping Secret" | lolcat -p 1

# Display usage information
display_usage() {
    echo "Usage: grep-secret.sh [-i <input_file>] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing endpoints"
    echo "  -o <output_directory>  Specify the output directory (default is current directory)"
    echo "  -h                     Display this help message"
}

# Check if no arguments are provided
if [ $# -eq 0 ]; then
    display_usage
    exit 1
fi

# Parse command-line arguments
while getopts ":i:o:h" opt; do
    case ${opt} in
        i )
            input_file=$OPTARG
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

# Check if input_file is empty
if [ -z "$input_file" ]; then
    echo "Input file is empty. Exiting."
    display_usage
    exit 1
fi

# Check if input file exists
if [ ! -f "$input_file" ]; then
    echo "Input file not found. Exiting."
    exit 1
fi

# Set default output directory if not provided
output_directory=${output_directory:-"."}

# Create the output directory if it doesn't exist
mkdir -p "$output_directory" || { echo "Failed to create directory: $output_directory"; exit 1; }

# Define patterns by category
token_patterns=("jwt" "eyJ" "api-key" "key" "secretkey" "accesskey" "token" "auth" "config" "settings" "privatekey" "key.pm" "id_rsa" "license_token")
info_disclosure_patterns=("user" "username" "id" "uid" "mail" "@" "contact" "info" "name" "fullname" "lastname" "phone" "tel" "telephone" "cell" "mobile" "ssn" "social" "address" "city" "street" "code" "zipcode" "postcode" "zip" "credit" "passport" "dob" "birthdate" "session" "cookie" "password" "passwd" "api-key" "key" "secretkey" "accesskey" "token" "auth" "jwt" "eyJ" "config" "settings" "privatekey" "key.pm" "id_rsa" "db" "logs" "access.log" "error.log" "shell" "backdoor" "backup" "tar" "git" "php" "doc" "pdf" "xls" "ppt" "ini" "cfg" "conf" "yaml" "xml" "json" "gz" "7z" "admin" "login" "dashboard" "sign" "checkout" "invoice" "promo" "coupon")

# Filter data using grep with specified patterns
filter_by_pattern() {
    local category=$1
    shift
    local patterns=("$@")
    for pattern in "${patterns[@]}"
    do
        echo "Searching for pattern category: $category, pattern: $pattern"
        if result=$(grep -i "$pattern" "$input_file"); then
            echo "$result" > "$output_directory/grep-$pattern.txt"
        else
            echo "No results found for pattern: $pattern"
        fi
    done
}

# Perform searching for secrets
echo "Performing secret searching..."

# Filter data by category
filter_by_pattern "Token" "${token_patterns[@]}"
filter_by_pattern "Information Disclosure" "${info_disclosure_patterns[@]}"

# Pendo Track: secret_grep_completed
input_ep_count=$(wc -l < "$input_file" 2>/dev/null || echo "0")
total_matches=0
patterns_with_hits=0
for f in "$output_directory"/grep-*.txt; do
    if [ -f "$f" ] && [ -s "$f" ]; then
        total_matches=$((total_matches + $(wc -l < "$f")))
        patterns_with_hits=$((patterns_with_hits + 1))
    fi
done
pendo_track "secret_grep_completed" "{\"input_endpoints_count\":\"${input_ep_count}\",\"token_patterns_count\":\"${#token_patterns[@]}\",\"info_disclosure_patterns_count\":\"${#info_disclosure_patterns[@]}\",\"total_matches_found\":\"${total_matches}\",\"patterns_with_results\":\"${patterns_with_hits}\"}"

echo "Secret searching completed. Results saved in the specified output files."
