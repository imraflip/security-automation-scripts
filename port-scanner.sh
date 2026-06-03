#!/bin/bash

########################
##### Port Scanner #####
########################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet "Port Scanner" | lolcat -p 5

# Display usage information
display_usage() {
    echo "Usage: port-scanner.sh [-i <input_file>] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing target subdomains/hosts (e.g. sub.example.com)"
    echo "  -o <output_directory>  Specify the output directory (default is current directory)"
    echo "  -h                     Display this help message"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check if required tools are installed
required_tools=("figlet" "lolcat" "anew" "nmap" "xmllint" "curl" "sed" "awk")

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

# Run Nmap to scan ports
echo "Scanning ports..."
nmap -iL "$input_file" -Pn --min-rate 5000 --max-retries 1 --max-scan-delay 20ms -T4 --top-ports 1000 --exclude-ports 80,8080,8000,8888,8081,443,4433,8443,8444 --open -oX "$output_directory/nmap.xml"

# Run nmap-xml-to-httpx.sh to parse XML output into IP:PORT format
echo "Parsing XML output into IP:PORT format..."
curl -s 'https://gist.githubusercontent.com/ott3rly/7bd162b1f2de4dcf3d65de07a530a326/raw/83c68d246b857dcf04d88c2db9d54b4b8a4c885a/nmap-xml-to-httpx.sh' | bash -s - "$output_directory/nmap.xml" | anew -q "$output_directory/ip-ports.txt"

# Extract hostname and port from the nmap.xml file
echo "Extracting hostnames and ports..."
xmllint --xpath '//host[hostnames/hostname and ports/port]/hostnames/hostname/@name | //host[hostnames/hostname and ports/port]/ports/port/@portid' "$output_directory/nmap.xml" | \
awk '{if (NR%2) {printf $0 ":"} else {print $0"\n"}}' | \
sed 's/name=//g; s/portid=//g; s/"//g' > "$output_directory/hostname-ports.txt"

# Pendo Track: port_scan_completed
input_hosts=$(wc -l < "$input_file" 2>/dev/null || echo "0")
open_ports=$(wc -l < "$output_directory/ip-ports.txt" 2>/dev/null || echo "0")
unique_ips=$(cut -d: -f1 "$output_directory/ip-ports.txt" 2>/dev/null | sort -u | wc -l || echo "0")
unique_hosts=$(cut -d: -f1 "$output_directory/hostname-ports.txt" 2>/dev/null | sort -u | wc -l || echo "0")
pendo_track "port_scan_completed" "{\"input_hosts_count\":\"${input_hosts}\",\"open_ports_found\":\"${open_ports}\",\"unique_ips_count\":\"${unique_ips}\",\"unique_hostnames_count\":\"${unique_hosts}\",\"scan_rate\":\"5000\",\"excluded_ports\":\"80,8080,8000,8888,8081,443,4433,8443,8444\"}"

# Output completion message
echo "Port scanning completed. Results saved in:"
echo "$output_directory/nmap.xml"
echo "$output_directory/ip-ports.txt"
echo "$output_directory/hostname-ports.txt"
