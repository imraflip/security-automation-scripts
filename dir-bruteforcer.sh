#!/bin/bash

##################################
##### Directory Bruteforcer #####
##################################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
echo ""
figlet -f future "dir-bruteforcer.sh" | lolcat -p 1
echo ""
echo "Directory bruteforcing tool by @TheF0rerunner"

# Display usage information
display_usage() {
    display_usage() {
        echo "Usage: dir-bruteforcer.sh [-u <target_url> | -i <input_file>] [-o <output_directory>]"
        echo "Options:"
        echo "  -u <target_url>        Specify the target URL (e.g. https://example.com)"
        echo "  -i <input_file>        Specify the input file containing target URLs"
        echo "  -o <output_directory>  Specify the output directory (e.g. /path/to/output_directory or output_directory)"
        echo "                         If not specified, the results will be saved in the current directory"
        echo "  -h                     Display this help message"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check if required tools are installed
required_tools=("figlet" "lolcat" "anew")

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
while getopts ":u:i:o:h" opt; do
    case ${opt} in
        u )
            target_url=$OPTARG
            ;;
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

# Check if both single URL and file are provided
if [ -n "$target_url" ] && [ -n "$input_file" ]; then
    echo "Please specify either a single URL or a file containing URLs, not both."
    display_usage
    exit 1
fi

# Check if neither single URL nor file are provided
if [ -z "$target_url" ] && [ -z "$input_file" ]; then
    echo "Please specify a single URL or a file containing URLs."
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

# Read user agents from file into array
mapfile -t user_agents < /usr/share/seclists/Fuzzing/User-Agents/user-agents-whatismybrowserdotcom-small.txt

# Define an array containing all wordlists
wordlists=(
    "/usr/share/seclists/Discovery/Web-Content/raft-large-directories.txt"
    "/usr/share/seclists/Discovery/Web-Content/common.txt"
    "/usr/share/seclists/Discovery/Web-Content/directory-list-1.0.txt"
)

# If single URL is provided, handle single URL
if [ -n "$target_url" ]; then
    echo "Running directory bruteforcing on single target URL: $input..."

    dirsearch -u "$target_url" 

    # Running dirsearch
    echo "Running dirsearch..."
    dirsearch -m HEAD --cert-file="/root/client_cer.crt" --key-file="/root/client_key.key" -u "$input" -o "$output_directory/dirsearch.txt" -t 50 --recursive --deep-recursive --force-recursive --recursion-status=200,301,302,401,403 --exclude-subdirs cgi-bin,css,styles,fonts -i 200-299,301,302 -F --random-agent --proxy-list --full-url -q

    # Running anonymous dirsearch
    echo "Running dirsearch..."
    dirsearch -m HEAD --cert-file="/root/client_cer.crt" --key-file="/root/client_key.key" -u "$input" -o "$output_directory/anon-dirsearch.txt" -t 50 --recursive --deep-recursive --force-recursive --recursion-status=200,301,302,401,403 --exclude-subdirs cgi-bin,css,styles,fonts -i 200-299,301,302 -F --random-agent --tor --proxy-list --full-url -q

    # Running authenticated dirsearch
    echo "Running authenticated dirsearch..."
    dirsearch -m HEAD --cert-file="/root/client_cer.crt" --key-file="/root/client_key.key" -u "$input" -o "$output_directory/auth-dirsearch.txt" -t 50 --recursive --deep-recursive --force-recursive --recursion-status=200,301,302,401,403 --exclude-subdirs cgi-bin,css,styles,fonts -i 200-299,301,302 -F --random-agent --cookie="cookies" --proxy-list --full-url -q

    # Running anonymous authenticated dirsearch
    echo "Running authenticated dirsearch..."
    dirsearch -m HEAD --cert-file="/root/client_cer.crt" --key-file="/root/client_key.key" -u "$input" -o "$output_directory/anon-auth-dirsearch.txt" -t 50 --recursive --deep-recursive --force-recursive --recursion-status=200,301,302,401,403 --exclude-subdirs cgi-bin,css,styles,fonts -i 200-299,301,302 -F --random-agent --cookie="cookies" --tor --proxy-list --full-url -q

    # Running feroxbuster
    echo "Running feroxbuster..."
    feroxbuster --url "$input" -m HEAD -s 200,301,302 -A -k -r --depth 0 --force-recursion -q -t 70 --parallel 5 -o "$output_directory/feroxbuster.txt" --silent

    # Running feroxbuster with slash
    echo "Running feroxbuster with slash..."
    feroxbuster --url "$input" -m HEAD -s 200,301,302 -A -f -k -r --depth 0 --force-recursion -q -t 70 --parallel 5 -o "$output_directory/slash-feroxbuster.txt" --silent

    # Running authenticated feroxbuster
    echo "Running feroxbuster..."
    feroxbuster --url "$input" -m HEAD --cookies "cookies" -s 200,301,302 -A -k -r --depth 0 --force-recursion -q -t 70 --parallel 5 -o "$output_directory/auth-feroxbuster.txt" --silent

    # Running authenticated feroxbuster
    echo "Running feroxbuster..."
    feroxbuster --url "$input" -m HEAD --cookies "cookies" -s 200,301,302 -A -f -k -r --depth 0 --force-recursion -q -t 70 --parallel 5 -o "$output_directory/auth-slash-feroxbuster.txt" --silent

    # Running ffuf
    # Loop through each wordlist and perform fuzzing
    for wordlist in "${wordlists[@]}"; do
        echo "Running fuzzing with $wordlist..."
        ffuf -ignore-body -r -recursion -recursion-strategy greedy -scrapers -cc "/root/client_cer.crt" -ck "/root/client_key.key" -u "$input/FUZZ" -w "$wordlist" -mc 200-299 -ac -t 50 -v -sf -or -o "$output_directory/$(basename "$wordlist").txt" -s
    done

    # Running authenticated ffuf
    # Loop through each wordlist and perform fuzzing
    for wordlist in "${wordlists[@]}"; do
        echo "Running fuzzing with $wordlist..."
        ffuf -b "cookies" -ignore-body -r -recursion -recursion-strategy greedy -scrapers -cc "/root/client_cer.crt" -ck "/root/client_key.key" -u "$input/FUZZ" -w "$wordlist" -mc 200-299 -ac -t 50 -v -sf -or -o "$output_directory/auth-$(basename "$wordlist").txt" -s
    done
else
    echo "Running directory bruteforcing on URLs from file: $input..."

    # Running dirsearch
    echo "Running dirsearch..."
    dirsearch -l "$input" -o "$output_directory/dirsearch.txt" -t 50 -r --exclude-subdirs image/,media/,css/ -i 200-299 --random-agent --full-url -q

    # Running feroxbuster
    echo "Running feroxbuster..."
    cat "$input" | feroxbuster --stdin -s 200 -A -f -k -d 5 -q -o "$output_directory/feroxbuster.txt" --silent

    # Read each line in the input file and perform directory bruteforcing
    while IFS= read -r target_url; do
        echo "Running directory bruteforcing on URL: $target_url..."

        # Loop through each wordlist and perform fuzzing
        for wordlist in "${wordlists[@]}"; do
            echo "Running fuzzing with $wordlist..."
            ffuf -u "$target_url/FUZZ" -w "$wordlist" -mc 200-299 -ac -t 50 -v -sf -or -o "$output_directory/$(basename "$target_url")_$(basename "$wordlist").txt" -s
        done
    done < "$input"
fi

# Pendo Track: directory_bruteforce_completed
dir_found_count=0
for f in "$output_directory"/*.txt; do
    [ -f "$f" ] && dir_found_count=$((dir_found_count + $(wc -l < "$f" 2>/dev/null || echo "0")))
done
is_auth="false"
pendo_track "directory_bruteforce_completed" "{\"target_url\":\"${target_url:-${input_file}}\",\"tools_used\":\"dirsearch,feroxbuster,ffuf\",\"wordlists_count\":\"${#wordlists[@]}\",\"directories_found_count\":\"${dir_found_count}\",\"authenticated\":\"${is_auth}\"}"

echo "Directory bruteforcing completed. Results saved in $output_directory"