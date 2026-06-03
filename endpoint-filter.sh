#!/bin/bash

#######################################
#========== Endpoint Filter ==========#
#######################################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet "Endpoint Filter" | lolcat -p 5

# Display usage information
display_usage() {
    echo "Usage: endpoint-filter.sh [-i <input_file>] [-m U|E] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing target URLs (e.g. https://example.com) for mode U or endpoints (e.g. https://example.com/dir/subdir?user=1) for mode E"
    echo "  -m U|E                 Specify mode U (URLs as input) or E (endpoints as input)"
    echo "  -o <output_directory>  Specify the output directory (e.g. /path/to/output_directory or output_directory)"
    echo "                         If not specified, the results will be saved in the current directory"
    echo "  -h                     Display this help message"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check if required tools are installed
required_tools=("figlet" "lolcat" "anew" "mapfile" "nuclei" "httpx" "hakcheckurl")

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
if [[ ! "$mode" =~ ^(U|E)$ ]]; then
    echo "Invalid mode specified. Use U for URLs as input or E for endpoints as input."
    exit 1
fi

# Set default output directory if not provided
output_directory=${output_directory:-"."}

# Create the output directory if it doesn't exist
mkdir -p "$output_directory" || { echo "Failed to create directory: $output_directory"; exit 1; }

# Read user agents from file into array
mapfile -t user_agents < /usr/share/seclists/Fuzzing/User-Agents/user-agents-whatismybrowserdotcom-small.txt

# Process input file based on the mode

# Perform Nuclei scan if mode is N
if [ "$mode" = "U" ]; then
    # Perform Nuclei scan for important endpoints
    echo "Performing Nuclei scan to find important endpoints..."

    # Getting authentication endpoints with Nuclei
    echo "Finding authentication endpoints with Nuclei..."
    # Select a random user agent
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
    nuclei -l "$input_file" -t ~/cent-nuclei-templates -tags dashboard,panel,login,login-check,default-login -o "$output_directory/nuclei-auth-endpoints.txt" -silent -fr -fhr -H "'User-Agent: $random_user_agent'" -timeout 30 -retries 5 -ss host-spray 
    echo "Authentication endpoints found using Nuclei and saved in $output_directory/nuclei-auth-endpoints.txt."
    sleep 120

    # Detecting technologies with Nuclei
    echo "Detecting technologies with Nuclei..."
    # Select a random user agent
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
    nuclei -l "$input_file" -t ~/cent-nuclei-templates -tags tech,detect,honeypot,cms,waf -o "$output_directory/nuclei-tech.txt" -silent -fr -fhr -H "'User-Agent: $random_user_agent'" -timeout 30 -retries 5 -ss host-spray
    echo "Technologies found using Nuclei and saved in $output_directory/nuclei-tech.txt."
    sleep 120

    # Detecting s3 buckets with Nuclei
    echo "Detecting s3 buckets with Nuclei..."
    # Select a random user agent
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
    nuclei -l "$input_file" -t ~/cent-nuclei-templates -tags s3,aws,bucket -o "$output_directory/nuclei-s3bucket.txt" -silent -fr -fhr -H "'User-Agent: $random_user_agent'" -timeout 30 -retries 5 -ss host-spray
    echo "Technologies found using Nuclei and saved in $output_directory/nuclei-s3bucket.txt."
    sleep 120

    # Getting api endpoints with Nuclei
    echo "Finding api endpoints with Nuclei..."
    # Select a random user agent
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
    nuclei -l "$input_file" -t ~/cent-nuclei-templates -tags api,api-server,strapi,apikey,api-key,swagger -o "$output_directory/nuclei-apis.txt" -silent -fr -fhr -H "'User-Agent: $random_user_agent'" -timeout 30 -retries 5 -ss host-spray
    echo "API endpoints found using Nuclei and saved in $output_directory/nuclei-apis.txt."
    sleep 120

    # Getting api endpoints with Nuclei using default templates
    echo "Finding api endpoints with Nuclei using default templates..."
    # Select a random user agent
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
    nuclei -l "$input_file" -t ~/nuclei-templates/http/exposures/apis -o "$output_directory/nuclei-apis.txt" -silent -fr -fhr -H "'User-Agent: $random_user_agent'" -timeout 30 -retries 5 -ss host-spray
    echo "API endpoints found using Nuclei and saved in $output_directory/nuclei-apis-def.txt."

# Perform filtering of crawled URLs if mode is F
elif [ "$mode" = "E" ]; then
    # Perform filtering of endpoints for important endpoints
    echo "Performing filtering of endpoints to find important endpoints..."

    # Getting root directories
    echo "Filtering root directories..."
    root_dirs=$(cat "$input_file" | grep -oP '^https?://(?:[^/]*/){2}' | sort -u | httpx -mc 200)
    if [ ! -z "$root_dirs" ]; then
        echo "$root_dirs" > "$output_directory/root-dirs.txt"
        echo "Root directories filtered and saved in $output_directory/root-dirs.txt"
    else
        echo "No root directories found. No output file created."
    fi

    # Extracting and filtering parameters for custom parameter wordlist
    echo "Extracting and filtering parameters for custom parameter wordlist..."
    filtered_parameters=$(cat "$input_file" | unfurl keys | sort -u | grep -vE '_|/|\?|\\')
    if [ ! -z "$filtered_parameters" ]; then
        echo "$filtered_parameters" >> "$output_directory/custom_param_wordlist"
        echo "Filtered parameters saved in $output_directory/custom_param_wordlist"
    else
        echo "No parameters found after filtering. No output file created."
    fi

    # Getting status codes of endpoints
    echo "Getting status codes of endpoints..."
    cat "$input_file" | hakcheckurl -retry 5 -retry-sleep 5 -t 20 -timeout 30 | anew "$output_directory/endpoint-status-codes.txt"

    # Filtering by extensions
    echo "Filtering endpoints by extensions..."
    filter_by_extension() {
        local extension="$1"
        endpoints=$(cat "$input_file" | grep -E "\.$extension" | sort -u | httpx -mc 200)
        if [ ! -z "$endpoints" ]; then
            echo "$endpoints" > "$output_directory/$extension.txt"
            echo "Endpoints filtered by .$extension and saved in $output_directory/$extension.txt"
        else
            echo "No endpoints found for .$extension. No output file created."
        fi
    }

    extensions=("pdf" "doc" "docx" "xls" "xlsx" "psp" "asp" "jsp" "py" "rb" "do" "action")
    for ext in "${extensions[@]}"; do
        filter_by_extension "$ext"
    done

    # Getting authentication endpoints
    echo "Filtering authentication endpoints..."
    auth_endpoints=$(cat "$input_file" | grep -Ei 'login|register|signup|signin|sign-up|sign-in|sign up|sign in|dashboard|admin' | httpx -mc 200)
    if [ ! -z "$auth_endpoints" ]; then
        echo "$auth_endpoints" > "$output_directory/auth-endpoints.txt"
        echo "Authentication endpoints filtered and saved in $output_directory/auth-endpoints.txt."
    else
        echo "No authentication endpoints found. No output file created."
    fi
fi

# Pendo Track: endpoint_filtering_completed
auth_ep_count=$(wc -l < "$output_directory/nuclei-auth-endpoints.txt" 2>/dev/null || echo "0")
api_ep_count=$(wc -l < "$output_directory/nuclei-apis.txt" 2>/dev/null || echo "0")
s3_count=$(wc -l < "$output_directory/nuclei-s3bucket.txt" 2>/dev/null || echo "0")
root_dir_count=$(wc -l < "$output_directory/root-dirs.txt" 2>/dev/null || echo "0")
params_count=$(wc -l < "$output_directory/custom_param_wordlist" 2>/dev/null || echo "0")
pendo_track "endpoint_filtering_completed" "{\"input_file\":\"${input_file}\",\"auth_endpoints_count\":\"${auth_ep_count}\",\"api_endpoints_count\":\"${api_ep_count}\",\"s3_buckets_count\":\"${s3_count}\",\"root_dirs_count\":\"${root_dir_count}\",\"parameters_count\":\"${params_count}\",\"scan_modes_used\":\"${mode}\"}"

# Display end message
echo "Endpoint filtering completed. Results saved in the specified output directory."