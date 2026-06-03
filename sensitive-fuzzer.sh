#!/bin/bash

############################
##### Sensitive Fuzzer #####
############################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "Sensitive Fuzzer" | lolcat -p 1

# Display usage information
display_usage() {
    echo "Usage: sensitive-fuzzer.sh [-i <input_file>] [-m U|E] [-o <output_directory>]"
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
required_tools=("figlet" "lolcat" "anew" "mapfile" "nuclei" "fuzzuli")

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
while getopts ":i:o:h-:" opt; do
    case "${opt}" in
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

# Function to clean wordlist
clean_wordlist() {
    local wordlist=$1
    local cleaned_wordlist="$output_directory/cleaned_$(basename "$wordlist")"
    sed 's|^/||' "$wordlist" > "$cleaned_wordlist"
    echo "$cleaned_wordlist"
}

# Process input file based on the mode

# 
if [ "$mode" = "U" ]; then
    #
    target_domains=$(cat "$input_file")

    #
    for target_domain in $target_domains; do

        # Select a random user agent
        random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}

        # Clean wordlist and run ffuf for various types of sensitive files
        wordlists=(
            "~/Wordlists/1"
            "~/Wordlists/2"
            "~/Wordlists/3"
        )

        for wordlist in "${wordlists[@]}"; do
            cleaned_wordlist=$(clean_wordlist "$wordlist")
            echo "Running ffuf for $(basename "$wordlist") on $target_domain..."
            ffuf -H "User-Agent: $random_user_agent" -r -recursion -timeout 30 -u "$target_domain/FUZZ" -ac -ach -c -json -s -sa -w "$cleaned_wordlist" -o "$output_directory/${domain_base}_$(basename "$wordlist" .txt).result.txt" -of json -or
        done
    done

    #
    echo "Running nuclei..."

    # 
    # Select a random user agent
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
    nuclei -u "$target_domain" -t ~/cent-nuclei-templates -tags keys,backup,config,osint,file,files,logs,token,tokens,token-spray,backdoor,info,info-leak.db,juicy-info,misc,miscellaneous,misconfig,misconfiguration -o "$output_directory/nuclei-exposures.txt" -silent -fr -fhr -H "'User-Agent: $random_user_agent'" -timeout 30 -retries 5 -ss host-spray 
    sleep 120

    #
    # Select a random user agent
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
    nuclei -u "$target_domain" -t ~/cent-nuclei-templates -tags cve,cves -o "$output_directory/nuclei-cves.txt" -silent -fr -fhr -H "'User-Agent: $random_user_agent'" -timeout 30 -retries 5 -ss host-spray

    # Pendo Track: sensitive_endpoint_fuzzing_completed
    sensitive_files=0
    for f in "$output_directory"/*.result.txt; do
        [ -f "$f" ] && sensitive_files=$((sensitive_files + $(wc -l < "$f" 2>/dev/null || echo "0")))
    done
    nuclei_exp_count=$(wc -l < "$output_directory/nuclei-exposures.txt" 2>/dev/null || echo "0")
    nuclei_cve_count=$(wc -l < "$output_directory/nuclei-cves.txt" 2>/dev/null || echo "0")
    pendo_track "sensitive_endpoint_fuzzing_completed" "{\"target_domain\":\"${target_domain}\",\"wordlists_used\":\"${#wordlists[@]}\",\"sensitive_files_found\":\"${sensitive_files}\",\"nuclei_exposures_count\":\"${nuclei_exp_count}\",\"nuclei_cves_count\":\"${nuclei_cve_count}\",\"mode\":\"${mode}\"}"
fi

#
if [ "$mode" = "E" ]; then
    #
    echo "Processing input file as endpoints..."
    grep -Ei "\
    \.(txt|log|cache|secret|db|backup|yml|json|gz|rar|zip|config|7z|bz2|lz|tar\.gz|tar\.bz2|xz|bak|old|release|sql)\b | \
    /(htdocs|www|html|web|webapps|public|public_html|uploads|website|api|test|app|backup|bin)\b | \
    (\.bak|\.backup|\.bkp|\._bkp|\.bk|\.BAK)('\"'|\") | \
    (\.php|\.asp)\b(\.~|\.bk|\.bak|\.bkp|\.BAK|\.swp|\.swo|\.swn|\.tmp|\.save|\.old|\.new|\.orig|\.dist|\.txt|\.disabled|\.original|\.backup|\._back|\._1\.bak|~|!|\.0|\.1|\.2|\.3)('\"'|\") | \
    (\.sh|\.bashrc|\.zshrc|\.agilekeychain|\.asa|\.keychain|\.cscfg)\b('\"'|\") | \
    (\.zip|\.gz|\.tar|\.rar|\.tgz)\b('\"'|\") | \
    (\.ini|\.config|\.conf|\.dayone|\.gnucash|\.inc|\.xml|\.java|\.xls|\.xlsx|\.csv)\b('\"'|\") | \
    (\.cer|\.crt|\.p7b|\.jks|\.kwallet|\.xpl|\.tpm|\.bek|\.mdf|\.sdf|\.pcap|\.ovpn|\.pdf|\.psafe3|\.yml)\b('\"'|\") | \
    (\.pkcs12|\.p12|\.pfx|\.asc|\.pem)\b('\"'|\") | \
    (\.ppt|\.pptx|\.py|\.rdp|\.rb|\.sqlite|\.sqlitedb|\.sqlite3|\.plist|\.exports|\.functions|\.extra|\.tmp|\.tfvars)\b('\"'|\") \
    " "$input_file" > "$output_directory/filtered_urls.txt"
    echo "Filtered sensitive extensions saved to $output_directory/sensitive-ext.txt"

elif [ "$host_mode" = true ]; then
    echo "Processing input file as live hosts..."
    
else
    echo "No mode specified. Exiting."
    display_usage
    exit 1
fi

# Remove temporary files
echo "Removing temporary files..."
# This part is left for implementation as needed.
