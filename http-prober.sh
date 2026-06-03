#!/bin/bash

#######################
##### HTTP Prober #####
#######################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet "HTTP Prober" | lolcat -p 5

# Function to display usage information
display_usage() {
    echo "Usage: http-prober.sh [-i <input_file>] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing subdomains/hosts (e.g. sub.example.com)"
    echo "  -o <output_directory>  Specify the output directory (e.g. /path/to/output_directory or output_directory)"
    echo "                         If not specified, the results will be saved in the current directory."
    echo "  -h                     Display this help message"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check if required tools are installed
required_tools=("figlet" "lolcat" "anew" "httpx")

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

# Check if input_file is provided
if [ -z "$input_file" ]; then
    echo "Input file not provided. Exiting."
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

# Function to run httpx with given status codes
probe_hosts() {
    local status_codes=$1
    local output_file=$2
    echo "Probing hosts with status codes $status_codes..."
    cat "$input_file" | httpx -mc "$status_codes" -p 80,8080,8000,8888,8081,443,4433,8443,8444 -t 10 -o "$output_file" -silent
}

# Prompt the user for the status codes to probe
echo "Which status codes would you like to probe?"
echo "1) 200 (Live hosts)"
echo "2) 3xx (Redirections)"
echo "3) 401, 403, 404 (Unauthorized, Forbidden, Not Found)"
echo "4) All of the above"
read -p "Enter your choice (1-4): " choice

case $choice in
    1)
        probe_hosts 200 "$output_directory/200-urls.txt"
        ;;
    2)
        probe_hosts "301,302,307,308" "$output_directory/3xx-urls.txt"
        ;;
    3)
        probe_hosts "401,403,404" "$output_directory/401-403-404-urls.txt"
        ;;
    4)
        echo "Probing hosts for all status codes..."
        cat "$input_file" | httpx -p 80,8080,8000,8888,8081,443,4433,8443,8444 -t 100 -o "$output_directory/urls.txt" -silent
        ;;
    *)
        echo "Invalid choice. Exiting."
        exit 1
        ;;
esac

# Pendo Track: http_probing_completed
input_hosts_count=$(wc -l < "$input_file" 2>/dev/null || echo "0")
live_count=0
for f in "$output_directory"/200-urls.txt "$output_directory"/3xx-urls.txt "$output_directory"/401-403-404-urls.txt "$output_directory"/urls.txt; do
    [ -f "$f" ] && live_count=$((live_count + $(wc -l < "$f" 2>/dev/null || echo "0")))
done
pendo_track "http_probing_completed" "{\"input_hosts_count\":\"${input_hosts_count}\",\"live_hosts_count\":\"${live_count}\",\"status_code_filter\":\"${choice}\",\"ports_scanned\":\"80,8080,8000,8888,8081,443,4433,8443,8444\"}"

# Display end message
echo "Probing completed. Results saved in:"
echo "$output_directory"