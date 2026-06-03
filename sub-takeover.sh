#!/bin/bash

#################################################
#========== Subdomain Takeover Checker ==========#
#################################################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "Subdomain Takeover Checker" | lolcat -p 1

# Function to display usage information
display_usage() {
    echo "Usage: sub-takeover.sh [-i <input_file>] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing hosts/subdomains"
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
output_directory=${output_directory:-"outputdir"}

# Create the output directory if it doesn't exist
mkdir -p "$output_directory" || { echo "Failed to create directory: $output_directory"; exit 1; }

# Run nuclei for subdomain takeover
echo "Running nuclei for subdomain takeover..."
nuclei -l "$input_file" -t ~/cent-nuclei-templates -tags takeover -o "$output_directory/nuclei-takeover.txt" -ss host-spray -c 30 -bs 40 -rl 120 -silent

# Run subzy for subdomain takeover
echo "Running subzy for subdomain takeover..."
subzy run --targets "$input_file --concurrency 20 -hide_fails --https --verify_ssl --vuln --output $output_directory/subzy-takeover.txt"

# Pendo Track: subdomain_takeover_scan_completed
input_sub_count=$(wc -l < "$input_file" 2>/dev/null || echo "0")
nuclei_takeover=$(wc -l < "$output_directory/nuclei-takeover.txt" 2>/dev/null || echo "0")
subzy_findings=$(wc -l < "$output_directory/subzy-takeover.txt" 2>/dev/null || echo "0")
vuln_count=$((nuclei_takeover + subzy_findings))
pendo_track "subdomain_takeover_scan_completed" "{\"input_subdomains_count\":\"${input_sub_count}\",\"nuclei_takeover_findings\":\"${nuclei_takeover}\",\"subzy_findings\":\"${subzy_findings}\",\"vulnerable_subdomains_count\":\"${vuln_count}\"}"

# Output completion message
echo "Subdomain takeover scan completed. Results saved in:"
echo "$output_directory"

#####
#!/bin/bash

# File containing list of subdomains
input_file="subdomains.txt"

# File to store results
output_file="results.txt"

# Remove output file if it already exists
rm -f "$output_file"

# Loop through each subdomain from the input file
while IFS= read -r subdomain; do
    echo "Testing $subdomain ..."

    # Send HTTP GET request to the subdomain and store response in 'response' variable
    response=$(curl -s -L "http://$subdomain")

    # Use gf to filter response against desired patterns from takeovers.json
    matched_patterns=$(echo "$response" | gf takeovers)

    # Check if any matched patterns are found
    if [ ! -z "$matched_patterns" ]; then
        echo "Found patterns on $subdomain"
        echo "Matched patterns: $matched_patterns"
        echo "Response: $response"

        # Save results to output file with specific format
        echo "Subdomain: $subdomain" >> "$output_file"
        echo "Matched patterns: $matched_patterns" >> "$output_file"
        echo "Response: $response" >> "$output_file"
        echo "-------------------------------------------" >> "$output_file"
    fi

done < "$input_file"

echo "Results have been saved to $output_file"

#####