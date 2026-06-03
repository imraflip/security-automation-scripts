#!/bin/bash

############################################
#========== Subdomain Enumerator ==========#
############################################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Define script variables
working_dir="/root/Recon/subdomain-enumeration"
resolvers_file="/root/Wordlists/Subdomain/resolvers.txt"
trusted_resolvers_file="/root/Wordlists/Subdomain/resolvers-trusted.txt"
github_tokens_file="/root/Wordlists/Credentials/github.tokens"
user_agents_file="/usr/share/seclists/Fuzzing/User-Agents/user-agents-whatismybrowserdotcom-small.txt"
proxies_file="/root/Wordlists/Proxy/http.txt"
DB_USER="root"
DB_NAME="recon_db"
notify_config_file="/root/.config/notify/subdomain-monitor.yaml"

# Define an array to hold the alterx patterns
alterx_patterns=(
    "{{sub}}-{{word}}.{{suffix}}"
    "{{word}}-{{sub}}.{{suffix}}"
    "{{sub}}.{{word}}.{{suffix}}"
    "{{word}}.{{sub}}.{{suffix}}"
    "{{word}}{{sub}}.{{suffix}}"
    "{{sub}}{{word}}.{{suffix}}"

    "{{sub}}{{number}}-{{word}}.{{suffix}}"
    "{{word}}{{number}}-{{sub}}.{{suffix}}"
    "{{sub}}-{{word}}{{number}}.{{suffix}}"
    "{{word}}-{{sub}}{{number}}.{{suffix}}"

    "{{sub}}{{number}}.{{word}}.{{suffix}}"
    "{{word}}{{number}}.{{sub}}.{{suffix}}"
    "{{sub}}.{{word}}{{number}}.{{suffix}}"
    "{{word}}.{{sub}}{{number}}.{{suffix}}"

    "{{word}}{{number}}{{sub}}.{{suffix}}"
    "{{sub}}{{number}}{{word}}.{{suffix}}"
    "{{word}}{{sub}}{{number}}.{{suffix}}"
    "{{sub}}{{word}}{{number}}.{{suffix}}"
)

# Function to display welcome message
display_welcome() {
    echo ""
    figlet -f pagga "Subdomain Enumerator" | lolcat -p 1
    echo ""
}

# Function to display usage information
display_usage() {
    echo "Usage:"
    echo "  sub-enumerator.sh [flags]"
    echo ""
    echo "Options:"
    echo "  --root-domain     Specify the target root domain (e.g. example.com)"
    echo "  --program         Specify the bug bounty program name. Enumerates all root domains associated with this program."
    echo "  --all             Enumerate all root domains in the database"
    echo "  --help            Display this help message"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Function to check if required tools are installed
check_tools() {
    local required_tools=("figlet" "lolcat" "anew" "subfinder" "chaos" "assetfinder" "venv/bin/knockpy" "findomain" \
        "github-subdomains" "ctfr.py" "curl" "jq" "shuffledns" "dnsx" "wget" "httpx" "wafw00f" "notify")

    for tool in "${required_tools[@]}"; do
        if ! command_exists "$tool"; then
            echo "[-] $tool is not installed. Please install it before running this script."
            exit 1
        fi
    done
}

# Function to check if required files are present
check_files() {
    local required_files=("$resolvers_file" "$trusted_resolvers_file" "$github_tokens_file" \
        "$user_agents_file" "$proxies_file")

    for file in "${required_files[@]}"; do
        if [ ! -f "$file" ]; then
            echo "[-] Required file $file not found."
            exit 1
        fi
    done
}

# Function to parse command-line arguments
parse_arguments() {
    while [[ "$#" -gt 0 ]]; do
        case "$1" in
            --root-domain)
                root_domain="$2"
                shift 2
                ;;
            --program)
                program_name="$2"
                shift 2
                ;;
            --all)
                all=1
                shift
                ;;
            --help|-h)
                display_usage
                exit 0
                ;;
            *)
                echo "[-] Invalid option: $1"
                echo ""
                display_usage
                exit 1
                ;;
        esac
    done
}

# Function to ensure the working directory is correct
ensure_directory() {
    if [ ! -d "$working_dir" ]; then
        echo "[-] Directory $working_dir does not exist."
        exit 1
    fi

    # Change to the specified directory to execute the script
    cd "$working_dir" || { echo "[-] Failed to change directory to $working_dir."; exit 1; }
}

# Function to fetch root domain(s) from the database
fetch_root_domains() {
    # Check if a bug bounty program name is specified
    if [ -n "$program_name" ]; then
        echo "[*] Fetching root domains for bug bounty program: $program_name"
        mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT root_domain FROM bug_bounty_programs WHERE LOWER(program_name) = LOWER('$program_name')"

    # Check if a specific root domain is specified
    elif [ -n "$root_domain" ]; then
        echo "[*] Using specified root domain: $root_domain"
        echo "$root_domain"

    # Check if the --all flag is set
    elif [ -n "$all" ]; then
        echo "[*] Fetching all root domains from the database."
        mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT root_domain FROM bug_bounty_programs"

    # If no specific options are provided, show an error
    else
        echo "[-] You must specify a root domain, a program, or use the --all flag."
        display_usage
        exit 1
    fi
}

# Function to update resolvers
update_resolvers() {
    local resolvers_url="https://raw.githubusercontent.com/trickest/resolvers/main/resolvers.txt"
    local tmp_resolvers="/tmp/resolvers.txt"

    echo "[*] Updating resolvers..."
    wget -q "$resolvers_url" -O "$tmp_resolvers"
    if [ $? -eq 0 ]; then
        cat "$tmp_resolvers" | anew -q "$resolvers_file"
        rm "$tmp_resolvers"
        echo "[+] Resolvers updated successfully."
    else
        echo "[-] Failed to update resolvers from $resolvers_url"
    fi
}

# Function to update proxies
update_proxies() {
    local proxies_url="https://raw.githubusercontent.com/TheSpeedX/SOCKS-List/master/http.txt"
    local tmp_proxies="/tmp/proxies.txt"
    local tmp_checked_proxies="/tmp/checked-proxies.txt"

    echo "[*] Updating proxies..."
    wget -q "$proxies_url" -O "$tmp_proxies"
    if [ $? -eq 0 ]; then
        python3 /root/Tools/proxy-checker/proxy-checker.py --input "$tmp_proxies" --threads 25 --timeout 10 --retries 5 --output "$tmp_checked_proxies"
        if [ $? -eq 0 ]; then
            cat "$tmp_checked_proxies" | anew -q "$proxies_file"
            echo "[+] Proxies updated successfully."
        else
            echo "[-] Proxy checker script failed."
        fi
        rm "$tmp_proxies" "$tmp_checked_proxies"
    else
        echo "[-] Failed to update proxies from $proxies_url"
    fi
}

# Function to select a random user agent
get_user_agent() {
    # Read user agents from file into array
    mapfile -t user_agents < "$user_agents_file"
    
    random_user_agent=${user_agents[RANDOM % ${#user_agents[@]}]}
}

# Function to select a random proxy
get_proxy() {
    # Read proxies from file into array
    mapfile -t proxies < "$proxies_file"
    
    random_proxy="${proxies[RANDOM % ${#proxies[@]}]}"
}

# Function to perform passive enumeration
perform_passive_enumeration() {
    echo "[*] Starting Passive Enumeration for $root_domain..."

    # Shrewdeye
    get_user_agent
    wget https://shrewdeye.app/domains/${root_domain}.txt?valid=true -O "$working_dir/shrewdeye.txt" --user-agent="$random_user_agent"

    # Subfinder
    get_proxy
    subfinder -d "$root_domain" -o "$working_dir/subfinder.txt" -all -rL "$resolvers_file" -proxy "$random_proxy" -silent

    # Chaos
    chaos -d "$root_domain" -key 6e062cf1-8b55-41bf-adc6-4538cba44aa5 -o "$working_dir/chaos.txt" -silent

    # Assetfinder
    assetfinder -subs-only "$root_domain" | anew -q "$working_dir/assetfinder.txt"

    # Knock
    get_user_agent
    knockpy -d "$root_domain" --threads 15 --recon --timeout 10 --useragent "$random_user_agent"
    jq -r '.[] | .domain | match("^(.+\\..+\\..+)$").captures[0].string' < "$working_dir"/*.json | anew -q "$working_dir/knockpy.txt"
    rm "$working_dir"/*.json

    # Findomain
    findomain -t "$root_domain" -u "$working_dir/findomain.txt" --resolvers "$resolvers_file" --resolver-timeout 10 --http-retries 3 --http-timeout 10 -ua "$user_agents_file" -q

    # github-subdomains
    github-subdomains -d "$root_domain" -t "$github_tokens_file" -e -raw -o "$working_dir/github-subdomains.txt"

    # CTFR
    ctfr.py -d "$root_domain" -o "$working_dir/ctfr.txt"

    # Bufferover
    get_user_agent
    curl  --user-agent "$random_user_agent" -H "x-api-key: 6nBuS2nlBV1v7wSENY0nM1ZhiFH6i2FXCTdMfqbg" https://tls.bufferover.run/dns?q=.$root_domain | jq -r .Results[] | cut -d ',' -f5 | grep -F ".$root_domain" | sort -u | anew -q "$working_dir/bufferover.txt"

    # Anubis
    get_user_agent
    curl  --user-agent "$random_user_agent" https://jldc.me/anubis/subdomains/$root_domain | grep -Po "([a-zA-Z0-9.-]+)\.[a-zA-Z]{2,}" | anew -q "$working_dir/anubis.txt"

    # crt.sh 
    get_user_agent
    curl -s --user-agent "$random_user_agent" https://crt.sh/\?q\=\%."$root_domain"\&output\=json | jq -r '.[].name_value' | sed 's/\*\.//g' | sort -u | anew -q "$working_dir/crtsh-name-value.txt"
    get_user_agent
    curl -s --user-agent "$random_user_agent" https://crt.sh/\?q\=\%."$root_domain"\&output\=json | jq -r '.[].common_name' | sed 's/\*\.//g' | sort -u | anew -q "$working_dir/crtsh-common-name.txt"
    cat "$working_dir/crtsh-common-name.txt" "$working_dir/crtsh-name-value.txt" | sort -u | anew -q "$working_dir/crtsh.txt"
    rm "$working_dir/crtsh-common-name.txt" "$working_dir/crtsh-name-value.txt"
}

# Function to gather and filter subdomains from passive enumeration
gather_and_filter_passive() {
    cat "$working_dir/shrewdeye.txt" "$working_dir/subfinder.txt" "$working_dir/chaos.txt" \
    "$working_dir/assetfinder.txt" "$working_dir/knockpy.txt" "$working_dir/findomain.txt" \
    "$working_dir/github-subdomains.txt" "$working_dir/ctfr.txt" "$working_dir/bufferover.txt" \
    "$working_dir/anubis.txt" "$working_dir/crtsh.txt"\
        | grep -oP "(?:[a-zA-Z0-9-]+\.)+$root_domain$" \
        | sed 's/^\*\.//g' \
        | sort -u \
        > "$working_dir/pre-dnsx-subdomains.txt"

    cat "$working_dir/pre-dnsx-subdomains.txt" \
        | dnsx -t 20 -retry 5 -wd "$root_domain" -r "$resolvers" -nc -silent \
        | sort -u \
        | anew -q "$working_dir/passive-subdomains.txt"

    # Save unresolvable subdomains
    grep -Fxvf "$working_dir/passive-subdomains.txt" "$working_dir/pre-dnsx-subdomains.txt" > "potential-vhost.txt"

    rm -f "$working_dir/shrewdeye.txt" "$working_dir/subfinder.txt" "$working_dir/chaos.txt" \
    "$working_dir/assetfinder.txt" "$working_dir/knockpy.txt" "$working_dir/findomain.txt" \
    "$working_dir/github-subdomains.txt" "$working_dir/ctfr.txt" "$working_dir/bufferover.txt" \
    "$working_dir/anubis.txt" "$working_dir/crtsh.txt" "$working_dir/pre-dnsx-subdomains.txt"
}

# Function to perform shuffledns
perform_shuffledns() {
    local subdomain_wordlist_dir="/root/Wordlists/Subdomain"

    # Loop through each wordlist file, run shuffledns with adjusted settings, and pause for 15 minutes.
    for wordlist in "$subdomain_wordlist_dir"/part_*.txt; do
        base_name=$(basename "$wordlist" .txt)  # Extract the base name of the wordlist file without the .txt extension.
        shuffledns -d "$root_domain" -w "$wordlist" -r "$resolvers_file" -tr "$trusted_resolvers_file" -mode bruteforce -t 5000 -mcmd "-i 1500 --resolve-count 10" -o "$working_dir/${base_name}.shuffledns.txt" -sw -silent
        sleep 900  # Pause for 15 minutes to avoid overloading the network or server.
    done

    # Combine results of shuffledns into a single file
    cat "$working_dir"/*.shuffledns.txt | sort -u | anew "$working_dir/shuffledns.txt"
    rm "$working_dir"/*.shuffledns.txt

    # Combine results of passive enumeration and shuffledns into a single file to find possible permutations
    gather_and_filter_passive
    cat "$working_dir/passive-subdomains.txt" "$working_dir/shuffledns.txt" | sort -u | anew "$working_dir/temp-subdomains.txt"
    rm "$working_dir/passive-subdomains.txt" "$working_dir/shuffledns.txt"
}

# Function to perform alterx
perform_alterx() {
    # Iterate over each pattern, generate permutations using alterx, and save the output to appropriately named files.

    # Initialize the index
    index=1

    # Loop over the patterns
    for pattern in "${alterx_patterns[@]}"; do
        # Execute the alterx command with the pattern and save output with a unique filename
        alterx -l "$working_dir/temp-subdomains.txt" -p "$pattern" -o "$working_dir/pattern_${index}_${pattern//[^a-zA-Z0-9]/}.alterx.txt"
        
        # Increment the index for the next pattern
        index=$((index + 1))
        
        # Pause for 15 minutes between each pattern
        sleep 900
    done

    # Combine results of alterx into a single file
    cat "$working_dir"/*.alterx.txt | sort -u | anew "$working_dir/alterx.txt"
    rm "$working_dir"/*.alterx.txt
}

# Function to perform active enumeration
perform_active_enumeration() {
    echo "[*] Starting Active Enumeration for $root_domain..."

    perform_shuffledns
    perform_alterx
}

# Function to gather and filter subdomains from passive enumeration and active enumeratin (including bruteforce and permutation)
gather_and_filter_subdomains() {
    cat "$working_dir/temp-subdomains.txt" "$working_dir/alterx.txt" \
        | sort -u \
        | grep -oP "(?:[a-zA-Z0-9-]+\.)+$root_domain$" \
        | dnsx -t 20 -retry 5 -wd "$root_domain" -r "$resolvers" -nc -silent \
        | anew -q "$working_dir/subdomains.txt"

    rm "$working_dir/temp-subdomains.txt" "$working_dir/alterx.txt"
}

# Function to find new subdomains and handle potential vhosts
find_new_subdomains() {
    # Fetch all existing subdomains of the particular root domain from the database
    db_subdomains_record=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT subdomain FROM subdomains WHERE subdomain LIKE '%$root_domain%'")

    # Save existing subdomains to a temporary file
    echo "$db_subdomains_record" > "$working_dir/db-subdomains.txt"

    # Find new subdomains that are not in db-subdomains.txt
    grep -Fxvf "$working_dir/db-subdomains.txt" "$working_dir/subdomains.txt" > "$working_dir/new-subdomains.txt"

    # Process each new subdomain
    while read -r new_subdomain; do
        mysql -u "$DB_USER" -D "$DB_NAME" -e "INSERT INTO subdomains (subdomain) VALUES ('$new_subdomain')"
        # Pendo Track: new_subdomain_discovered
        pendo_track "new_subdomain_discovered" "{\"subdomain\":\"${new_subdomain}\",\"root_domain\":\"${root_domain}\",\"discovery_source\":\"passive_and_active\"}"
        # echo "[+] Inserted new subdomain: $new_subdomain" | notify -pc "$notify_config_file"
    done < "$working_dir/new-subdomains.txt"

    # Handle potential vhosts
    # Fetch all potential vhosts from the database
    db_vhosts_record=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT vhost FROM vhosts WHERE vhost LIKE '%$root_domain%'")

    # Save existing potential vhosts to a temporary file
    echo "$db_vhosts_record" > "$working_dir/db-vhosts.txt"

    # Find new potential vhosts that are not in DB-vhosts.txt
    cat "$working_dir/potential-vhost.txt" | anew "$working_dir/db-vhosts.txt" > "$working_dir/new-vhosts.txt"

    # Process each new potential vhost
    while read -r new_vhost; do
        mysql -u "$DB_USER" -D "$DB_NAME" -e "INSERT INTO vhosts (vhost, root_domain, status) VALUES ('$new_vhost', '$root_domain', 'pending')"
        # Pendo Track: new_vhost_discovered
        pendo_track "new_vhost_discovered" "{\"vhost\":\"${new_vhost}\",\"root_domain\":\"${root_domain}\",\"status\":\"pending\"}"
        # echo "[+] Inserted new potential vhost: $new_vhost with status 'pending'" | notify -pc "$notify_config_file"
    done < "$working_dir/new-vhosts.txt"
}

# Function to probe subdomains and perform WAF detection
probe_and_waf_detection() {
    echo "[*] Checking Alive Subdomains and WAF Detection for $root_domain..."

    echo "[*] Probing Subdomains for $root_domain..."
    httpx -l "$working_dir/new-subdomains.txt" -p 80,8080,8000,8888,8081,443,4433,8443,8444 -status-code -content-length -title -nc -silent | sed 's/\[\|\]//g' | anew "$working_dir/probed-subdomains.txt"

    while read -r probed_subdomain; do
        alive_subdomain=$(echo "$probed_subdomain" | awk '{print $1}')
        status_code=$(echo "$probed_subdomain" | awk '{print $2}')
        content_length=$(echo "$probed_subdomain" | awk '{print $3}')
        title=$(echo "$probed_subdomain" | awk '{$1=$2=$3=""; print $0}' | sed 's/^ *//;s/ *$//')

        db_alive_record=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT status_code, size, title FROM alive_subdomains WHERE url = '$alive_subdomain'")
        
        if [ -n "$db_alive_record" ]; then
            db_status_code=$(echo "$db_alive_record" | awk '{print $1}')
            db_size=$(echo "$db_alive_record" | awk '{print $2}')
            db_title=$(echo "$db_alive_record" | awk '{$1=$2=""; print $0}')
            
            changes=0
            message="[+] Changes detected for $alive_subdomain:"

            if [[ "$status_code" != "$db_status_code" ]]; then
                message+="\n- Status code changed: $db_status_code -> $status_code"
                changes=1
            fi

            if [[ "$content_length" != "$db_size" ]]; then
                message+="\n- Content length changed: $db_size -> $content_length"
                changes=1
            fi

            if [[ "$title" != "$db_title" ]]; then
                message+="\n- Title changed: '$db_title' -> '$title'"
                changes=1
            fi

            if [ "$changes" -eq 1 ]; then
                mysql -u "$DB_USER" -D "$DB_NAME" -e "UPDATE alive_subdomains SET status_code='$status_code', size='$content_length', title='$title' WHERE url = '$alive_subdomain'"
                echo -e "$message" | notify -pc "$notify_config_file"
                # Pendo Track: subdomain_status_change_detected
                pendo_track "subdomain_status_change_detected" "{\"alive_subdomain\":\"${alive_subdomain}\",\"previous_status_code\":\"${db_status_code}\",\"new_status_code\":\"${status_code}\",\"previous_content_length\":\"${db_size}\",\"new_content_length\":\"${content_length}\",\"root_domain\":\"${root_domain}\"}"
            fi
        else
            mysql -u "$DB_USER" -D "$DB_NAME" -e "INSERT INTO alive_subdomains (url, status_code, size, title) VALUES ('$alive_subdomain', '$status_code', '$content_length', '$title')"
            echo -e "[+] Inserted new subdomain $alive_subdomain with: \nStatus code: $status_code, \nSize: $content_length, and \nTitle: $title" | notify -pc "$notify_config_file"
            # Pendo Track: alive_subdomain_detected
            pendo_track "alive_subdomain_detected" "{\"alive_subdomain\":\"${alive_subdomain}\",\"status_code\":\"${status_code}\",\"content_length\":\"${content_length}\",\"root_domain\":\"${root_domain}\",\"is_new\":\"true\"}"
        fi

        # WAF Detection
        wafw00f "$alive_subdomain" -v -o "$working_dir/waf-info.json"
        waf_info=$(jq -r '.[].firewall' "$working_dir/waf-info.json")
        db_waf_record=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT waf FROM alive_subdomains WHERE url = '$alive_subdomain'")

        if [ -n "$db_waf_record" ]; then
            if [[ "$waf_info" != "$db_waf_record" ]]; then
                mysql -u "$DB_USER" -D "$DB_NAME" -e "UPDATE alive_subdomains SET waf = '$waf_info' WHERE url = '$alive_subdomain'"
                echo -e "[+] WAF information changed for $alive_subdomain: $db_waf_record -> $waf_info" | notify -pc "$notify_config_file"
                # Pendo Track: waf_detected
                pendo_track "waf_detected" "{\"alive_subdomain\":\"${alive_subdomain}\",\"waf_name\":\"${waf_info}\",\"previous_waf\":\"${db_waf_record}\",\"root_domain\":\"${root_domain}\"}"
            fi
        else
            mysql -u "$DB_USER" -D "$DB_NAME" -e "INSERT INTO alive_subdomains (url, waf) VALUES ('$alive_subdomain', '$waf_info')"
            # Pendo Track: waf_detected
            pendo_track "waf_detected" "{\"alive_subdomain\":\"${alive_subdomain}\",\"waf_name\":\"${waf_info}\",\"previous_waf\":\"\",\"root_domain\":\"${root_domain}\"}"
        fi
    done < "$working_dir/probed-subdomains.txt"
}

# Function to perform technology detection
technology_detection() {
    echo "[*] Performing Technology Detection for $root_domain..."
    httpx -l "$working_dir/new-subdomains.txt" -p 80,8080,8000,8888,8081,443,4433,8443,8444 -tech-detect -nc -silent | sed 's/\[\|\]//g' | anew "$working_dir/tech-info.txt"

    while read -r tech_info; do
        alive_subdomain=$(echo "$tech_info" | awk '{print $1}')
        tech=$(echo "$tech_info" | awk '{$1=""; print $0}' | sed 's/^[ \t]*//; s/[ \t]*$//')

        db_tech_record=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT technology FROM alive_subdomains WHERE url = '$alive_subdomain'")
        
        if [ -n "$db_tech_record" ]; then
            db_tech=$(echo "$db_tech_record")
            if [[ "$tech" != "$db_tech" ]]; then
                mysql -u "$DB_USER" -D "$DB_NAME" -e "UPDATE alive_subdomains SET technology='$tech' WHERE url = '$alive_subdomain'"
                echo -e "[+] Technology information changed for $alive_subdomain: $db_tech -> $tech" | notify -pc "$notify_config_file"
                # Pendo Track: technology_detected
                pendo_track "technology_detected" "{\"alive_subdomain\":\"${alive_subdomain}\",\"technologies\":\"${tech}\",\"previous_technologies\":\"${db_tech}\",\"root_domain\":\"${root_domain}\"}"
            fi
        else
            mysql -u "$DB_USER" -D "$DB_NAME" -e "INSERT INTO alive_subdomains (url, technology) VALUES ('$alive_subdomain', '$tech')"
            # Pendo Track: technology_detected
            pendo_track "technology_detected" "{\"alive_subdomain\":\"${alive_subdomain}\",\"technologies\":\"${tech}\",\"previous_technologies\":\"\",\"root_domain\":\"${root_domain}\"}"
        fi
    done < "$working_dir/tech-info.txt"
}

# Function to update protocols in the database
update_protocols() {
    echo "[*] Updating URLs to use HTTPS..."

    # Get all URLs that do not use HTTPS
    urls=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT url FROM alive_subdomains WHERE url LIKE 'http://%'")

    # Update each URL to use HTTPS
    for url in $urls; do
        updated_url="${url/http:\/\//https:\/\/}"

        # Verify if the HTTPS URL is accessible
        status_code=$(curl -o /dev/null -s -w "%{http_code}\n" "$updated_url")

        if [ "$status_code" -eq 200 ] || [ "$status_code" -eq 301 ] || [ "$status_code" -eq 302 ]; then
            mysql -u "$DB_USER" -D "$DB_NAME" -e "UPDATE alive_subdomains SET url = '$updated_url' WHERE url = '$url'"
            echo "[+] Updated $url to $updated_url"
        else
            echo "[-] $updated_url is not accessible. Keeping the original URL."
        fi
    done
}

# Function to clean up temporary files
clean_up() {
    rm -f "$working_dir/subdomains.txt" "$working_dir/db-subdomains.txt" "$working_dir/new-subdomains.txt" "$working_dir/probed-subdomains.txt" "$working_dir/waf-info.json" "$working_dir/tech-info.txt"
}

# Function to perform enumeration
perform_enumeration() {
    # Fetch root domains from the database
    root_domains=$(fetch_root_domains)

    if [ -z "$(echo "$root_domains" | tr -d '[:space:]')" ]; then
        echo "[*] No root domains found for the given criteria in the database."
        exit 1
    fi

    # Iterate over each root domain
    for root_domain in $root_domains; do
        echo "[*] Processing root domain: $root_domain"

        # Set file timestamp path for the current root domain
        local log_dir="$working_dir/logs"
        local domain_timestamp_file="${log_dir}/${root_domain//./_}_timestamp.txt"

        # Perform operations for each root domain
        perform_passive_enumeration

        # Check if active enumeration needs to be performed
        if [ ! -f "$domain_timestamp_file" ]; then
            perform_active_enumeration
            date +%s > "$domain_timestamp_file"
        else
            current_time=$(date +%s)
            file_mod_time=$(stat -c %Y "$domain_timestamp_file")
            time_diff=$((current_time - file_mod_time))
            if [ "$time_diff" -ge 604800 ]; then
                perform_active_enumeration
                touch "$domain_timestamp_file"
            else
                echo "[*] Skipping active enumeration. Last run was less than 1 week ago."
            fi
        fi

        gather_and_filter_subdomains
        find_new_subdomains
        probe_and_waf_detection
        technology_detection
        update_protocols
        clean_up

        # Pendo Track: subdomain_enumeration_completed
        local total_subs new_subs alive_subs vhosts_count
        total_subs=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM subdomains WHERE subdomain LIKE '%${root_domain}%'" 2>/dev/null || echo "0")
        new_subs=$(wc -l < "$working_dir/new-subdomains.txt" 2>/dev/null || echo "0")
        alive_subs=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM alive_subdomains WHERE url LIKE '%${root_domain}%'" 2>/dev/null || echo "0")
        vhosts_count=$(wc -l < "$working_dir/new-vhosts.txt" 2>/dev/null || echo "0")
        pendo_track "subdomain_enumeration_completed" "{\"root_domain\":\"${root_domain}\",\"total_subdomains_found\":\"${total_subs}\",\"new_subdomains_count\":\"${new_subs}\",\"alive_subdomains_count\":\"${alive_subs}\",\"vhosts_count\":\"${vhosts_count}\"}"

        # Pause for a while before processing the next root domain
        sleep 1800
    done
}

# Main script execution
main() {
    # Display welcome message
    display_welcome

    # Check if required tools and files are installed
    check_tools
    check_files

    # Parse command-line arguments
    parse_arguments "$@"

    # Change directory
    ensure_directory

    while true; do
        # Update resolvers and proxies
        update_resolvers
        update_proxies

        # Perform enumeration
        perform_enumeration

        echo "[*] Subdomain enumeration completed."

        # Pendo Track: full_enumeration_cycle_completed
        local total_domains total_new_subs total_alive total_vhosts
        total_domains=$(echo "$root_domains" | wc -w)
        total_new_subs=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM subdomains" 2>/dev/null || echo "0")
        total_alive=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM alive_subdomains" 2>/dev/null || echo "0")
        total_vhosts=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM vhosts" 2>/dev/null || echo "0")
        pendo_track "full_enumeration_cycle_completed" "{\"root_domains_processed\":\"${total_domains}\",\"total_new_subdomains\":\"${total_new_subs}\",\"total_alive_hosts\":\"${total_alive}\",\"total_vhosts\":\"${total_vhosts}\"}"

        sleep $((3600 * 12))  # Sleep for 12 hours
    done
}

# Run the main function
main "$@"