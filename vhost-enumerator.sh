#!/bin/bash

############################
##### VHost Enumerator #####
############################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet "VHost Enumerator" | lolcat -p 5

# Function to display usage information
display_usage() {
    echo "Usage: vhost-enumerator.sh [-d <target_domain>] [-i <target_ip>] [-o <output_directory>]"
    echo "Options:"
    echo "  -d  <target_domain>    Specify the target domain (e.g. example.com)"
    echo "  -ip <target_ip>        Specify the target IP address (e.g. 192.168.1.1)"
    echo "  -o <output_directory>  Specify the output directory (e.g. /path/to/output_directory or output_directory)"
    echo "                         If not specified, the results will be saved in the current directory"
    echo "  -h                     Display this help message"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check if required tools are installed
required_tools=("figlet" "lolcat" "anew" "mapfile" "ffuf" "jq" "wget")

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
while getopts ":d:i:o:h" opt; do
    case ${opt} in
        d )
            target_domain=$OPTARG
            ;;
        ip )
            target_ip=$OPTARG
            ;;
        o )
            output_directory=$OPTARG
            ;;
        h )
            display_usage
            exit 0
            ;;
        \? )
            echo "Invalid option: -$OPTARG" 1>&2
            display_usage
            exit 1
            ;;
        : )
            echo "Option -$OPTARG requires an argument." 1>&2
            display_usage
            exit 1
            ;;
    esac
done
shift $((OPTIND -1))

# Check if target_domain is provided
if [ -z "$target_domain" ]; then
    echo "Target domain not provided. Exiting."
    display_usage
    exit 1
fi

# Check if target_ip is provided
if [ -z "$target_ip" ]; then
    echo "Target IP not provided. Exiting."
    display_usage
    exit 1
fi

# Set default output directory if not provided
output_directory=${output_directory:-"."}

# Create the output directory if it doesn't exist
mkdir -p "$output_directory" || { echo "Failed to create directory: $output_directory"; exit 1; }

# Echo the starting message
echo "Starting VHost Enumeration for $target_domain with target IP $target_ip..."

# Read user agents from file into array
mapfile -t user_agents < /usr/share/seclists/Fuzzing/User-Agents/user-agents-whatismybrowserdotcom-small.txt

# Run first fuzzing to find default response size
echo "Running initial fuzzing to determine default response size..."
# Select a random user agent
random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
ffuf -w ~/Wordlists/Subdomain/subdomain_wordlist.txt -u "http://$target_ip" -H "Host: FUZZ.$target_domain" -H "User-Agent: $random_user_agent" -t 50 -timeout 10 -maxtime 30 -o "$output_directory/temp-fuzzing.json" -of json -or

# Extract default response size using jq
default_size=$(jq -r '.results[0].length' "$output_directory/temp-fuzzing.json")
if [ -z "$default_size" ]; then
    echo "Failed to determine default response size. Exiting."
    exit 1
fi
echo "Default response size determined: $default_size"

# Run second fuzzing with filter size
echo "Running second fuzzing with filter size $default_size..."
# Select a random user agent
random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
ffuf -w ~/Wordlists/Subdomain/subdomain_wordlist.txt -u "http://$target_ip" -H "Host: FUZZ.$target_domain" -H "User-Agent: $random_user_agent" -t 100 -timeout 30 -fs "$default_size" -r -o "$output_directory/vhost.json" -of json -or

# Clean up temporary file
rm "$output_directory/temp-fuzzing.json"

# Pendo Track: vhost_enumeration_completed
vhosts_found=$(jq '.results | length' "$output_directory/vhost.json" 2>/dev/null || echo "0")
pendo_track "vhost_enumeration_completed" "{\"target_domain\":\"${target_domain}\",\"target_ip\":\"${target_ip}\",\"default_response_size\":\"${default_size}\",\"vhosts_found_count\":\"${vhosts_found}\"}"

# Display end message
echo "VHost enumeration completed. Results saved in: $output_directory/vhost.json"

ffuf -w ~/Wordlists/Subdomain/subdomain_wordlist.txt -u "http://104.18.40.171" -H "Host: FUZZ.epam.com" -H "User-Agent: Mozilla/5.0 (Linux; Android 6.0.1; Redmi 4A Build/MMB29M; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/60.0.3112.116 Mobile Safari/537.36" -t 50 -timeout 10 -maxtime 30 -fs 167