#!/bin/bash

###############################
##### JS Files Enumerator #####
###############################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "JS Files Enumerator" | lolcat -p 1

# Display usage information
display_usage() {
    echo "Usage: js-enumerator.sh [-i <input_file>] [-m <mode>] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing target URLs or target endpoints"
    echo "  -m <mode>              Specify mode: U for URLs, E for endpoints"
    echo "  -o <output_directory>  Specify the output directory (default is current directory)"
    echo "  -h                     Display this help message"
}

# Check if no arguments are provided
if [ $# -eq 0 ]; then
    display_usage
    exit 1
fi

# Initialize variables
input_file=""
mode=""
output_directory="."

# Parse command-line arguments
while getopts ":i:m:o:h" opt; do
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

# Check if input file is provided
if [ -z "$input_file" ]; then
    echo "Error: Input file not provided. Exiting script."
    exit 1
fi

# Check if mode is provided
if [ -z "$mode" ]; then
    echo "Error: Mode not provided. Exiting script."
    exit 1
fi

# Check if mode is valid
if [ "$mode" != "U" ] && [ "$mode" != "E" ]; then
    echo "Error: Invalid mode. Mode must be 'U' for URLs or 'E' for endpoints. Exiting script."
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

# Process input file based on mode
if [ "$mode" = "U" ]; then
    #
    echo "Running GetJS..."
    getJS --input "$input_file" --complete --output "$output_directory/getjs.txt" --insecure
    echo "JS files enumeration completed. Results saved in:"
    echo "$output_directory/getjs.txt."

    #
    echo "Running jsfinder..."
    jsfinder -l "$input_file" -o "$output_directory/jsfinder.txt" -s
    echo "JS files enumeration completed. Results saved in:"
    echo "$output_directory/jsfinder.txt."

    #
    echo "Running subjs..."
    subjs -i "$input_file" | anew "$output_directory/subjs.txt"
    echo "JS files enumeration completed. Results saved in:"
    echo "$output_directory/subjs.txt."
elif [ "$mode" = "E" ]; then
    echo "Finding JS files in the crawled URLs..."
    grep '\.js$' "$input_file" > "$output_directory/urlstojs.txt"
    echo "JS files enumeration completed. Results saved in:"
    echo "$output_directory/urlstojs.txt."

    echo "Finding JS files in the crawled URLs using subjs..."
    subjs -i "$input_file" -c 50 -t 20 | anew "$output_directory/subjs2.txt"
fi

# Combine results if both processing options were selected
if [ -f "$output_directory/urlstojs.txt" ] && [ -f "$output_directory/getjs.txt" ]; then
    echo "Gathering the files..."
    cat "$output_directory/urlstojs.txt" "$output_directory/getjs.txt" | sort -u > "$output_directory/jsfiles.txt"
    echo "Combined JS files enumeration completed. Results saved in:"
    echo "$output_directory/jsfiles.txt."
fi

# Pendo Track: javascript_files_enumerated
js_total=$(wc -l < "$output_directory/jsfiles.txt" 2>/dev/null || echo "0")
getjs_count=$(wc -l < "$output_directory/getjs.txt" 2>/dev/null || echo "0")
jsfinder_count=$(wc -l < "$output_directory/jsfinder.txt" 2>/dev/null || echo "0")
subjs_count=$(wc -l < "$output_directory/subjs.txt" 2>/dev/null || echo "0")
pendo_track "javascript_files_enumerated" "{\"target_url\":\"${input_file}\",\"total_js_files_found\":\"${js_total}\",\"getjs_count\":\"${getjs_count}\",\"jsfinder_count\":\"${jsfinder_count}\",\"subjs_count\":\"${subjs_count}\",\"mode\":\"${mode}\"}"

echo "Script completed successfully."
