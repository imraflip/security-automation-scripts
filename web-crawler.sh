#!/bin/bash

###################################
#========== Web Crawler ==========#
###################################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Define script variables
working_dir="/root/Recon/web-crawling"
resolvers_file="/root/Wordlists/Subdomain/resolvers.txt"
user_agents_file="/usr/share/seclists/Fuzzing/User-Agents/user-agents-whatismybrowserdotcom-small.txt"
DB_USER="root"
DB_NAME="recon_db"

# Function to display welcome message
display_welcome() {
    echo ""
    figlet "Web Crawler & Spider" | lolcat -p 5
    echo ""
}

# Function to display usage information
display_usage() {
    echo "Usage:"
    echo "  web-crawler.sh [flags]"
    echo ""
    echo "Options:"
    echo "  --url, -u      Specify the target URL (e.g. https://example.com)"
    echo "  --list, -l     Specify the input file containing list of target URLs"
    echo "  --help, -h     Display this help message"
    echo "  Note: If neither --url nor --list is specified, the script will crawl all alive subdomain urls in the database."
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Function to check if required tools are installed
check_tools() {
    local required_tools=("figlet" "lolcat" "anew" "waybackurls" "katana" "gau" "waymore" "xnLinkFinder" "hakrawler" "gospider" "paramspider")

    for tool in "${required_tools[@]}"; do
        if ! command_exists "$tool"; then
            echo "[-] $tool is not installed. Please install it before running this script."
            exit 1
        fi
    done
}

# Function to check if required files are present
check_files() {
    local required_files=("$resolvers_file" "$user_agents_file" "$proxies_file")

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
            --url|-u)
                target_url="$2"
                shift 2
                ;;
            --list|-l)
                input_file="$2"
                shift 2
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

# Function to ensure only one argument is specified
validate_arguments() {
    if [ -n "$target_url" ] && [ -n "$input_file" ]; then
        echo "[-] You must specify either --url or --list, not both."
        echo ""
        display_usage
        exit 1
    fi

    if [ -z "$target_url" ] && [ -z "$input_file" ]; then
        echo "[-] You must specify --url or --list."
        echo ""
        display_usage
        exit 1
    fi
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

# Function to fetch alive subdomain urls from the database
fetch_target_urls() {
    echo "[*] No specific target url or input file provided. Crawling all subdomain urls in the database."
    # Fetch all root domains
    mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT url FROM alive_subdomains"
}

# Function to update resolvers
update_resolvers() {
    local resolvers_url="https://raw.githubusercontent.com/trickest/resolvers/main/resolvers.txt"
    local tmp_resolvers="/tmp/resolvers.txt"

    echo "[+] Updating resolvers..."
    wget -q "$resolvers_url" -O "$tmp_resolvers"
    if [ $? -eq 0 ]; then
        cat "$tmp_resolvers" | anew -q "$resolvers_file"
        rm "$tmp_resolvers"
        echo "Resolvers updated successfully."
    else
        echo "Failed to update resolvers from $resolvers_url"
    fi
}

# Function to select a random user agent
get_user_agent() {
    # Read user agents from file into array
    mapfile -t user_agents < "$user_agents_file"
    
    random_user_agent="${user_agents[RANDOM % ${#user_agents[@]}]}"
}

# Function to prompt for authenticated crawling
prompt_authenticated_crawling() {
    if [ -n "$target_url" ]; then
        read -p "Do you want to perform authenticated crawling as well? (Y/n): " choice
        case "$choice" in
            y|Y )
                read -p "Please enter the cookie value: " cookies
                ;;
            n|N )
                echo "Non-authenticated crawling will be performed."
                ;;
            * )
                echo "Invalid choice. Non-authenticated crawling will be performed."
                ;;
        esac
    else
        echo "Authenticated crawling will not be performed for file input."
    fi
}

# Function to perform unauthenticated crawling
perform_unauthenticated_crawling() {
    echo "[*] Performing non-authenticated crawling for $target_url..."

    # Run waybackurls
    echo "$target_url" | waybackurls | grep -vE "\.(tif|tiff|ttf|woff|woff2|ico|txt|svg|gif|css|mp3|mp4|etf|eot|eof|otf)$" > "$working_dir/waybackurls.txt"

    # Run katana (depth-first)
    get_user_agent
    get_proxy
    katana -u "$target_url" -r "$resolvers_file" -d 50 -jc -kf -timeout 30 -aff -retry 5 -proxy "$random_proxy" -H "User-Agent: $random_user_agent" -s depth-first -fs fqdn -dr -ps -pss waybackarchive,commoncrawl,alienvault -ef tif,tiff,ttf,woff,woff2,ico,txt,svg,gif,css,mp3,mp4,etf,eot,eof,otf -mdc 'status_code != 404 && status_code != 301 && status_code != 302' -o "$working_dir/katana-df.txt" -nc -silent

    # Run katana (breadth-first)
    get_user_agent
    get_proxy
    katana -u "$target_url" -r "$resolvers_file" -d 50 -jc -kf -timeout 30 -aff -retry 5 -proxy "$random_proxy" -H "User-Agent: $random_user_agent" -s breadth-first -fs fqdn -dr -ps -pss waybackarchive,commoncrawl,alienvault -ef tif,tiff,ttf,woff,woff2,ico,txt,svg,gif,css,mp3,mp4,etf,eot,eof,otf -mdc 'status_code != 404 && status_code != 301 && status_code != 302' -o "$working_dir/katana-bf.txt" -nc -silent

    # Run gau
    echo "$target_url" | gau --blacklist tif,tiff,ttf,woff,woff2,ico,txt,svg,gif,css,mp3,mp4,etf,eot,eof,otf --fc 404,301,302 --providers wayback,commoncrawl,otx,urlscan -proxy "$random_proxy" --retries 5 --threads 5 --timeout 30 --o "$working_dir/gau.txt"

    # Run waymore
    waymore -i "$target_url" -mode U -oU "$working_dir/tmp-waymore.txt" -n -fc 404,301,302 -p 5 -r 5 -wrlr 5 -urlr 5

    # Run xnlinkfinder
    get_user_agent
    xnLinkFinder -i "$target_url" -o "$working_dir/xnlinkfinder.txt" -op "$working_dir/xnlinkfinder-params.txt" -sp "$target_url" -sf "$target_domain" -d 50 -p 15 -t 30 -uc "$random_user_agent" -insecure -s429 -s403 -sTO -sCE --config /root/xnLinkFinder/config.yml -nb

    # Run hakrawler
    get_user_agent
    get_proxy
    echo "$target_url" | hakrawler -d 50 -dr -h "User-Agent: $random_user_agent" -insecure -proxy "$random_proxy" -t 5 -timeout 30 | anew -q "$working_dir/hakrawler.txt"

    # Run gospider
    get_user_agent
    gospider -s "$target_url" -p "$random_proxy" --user-agent "$random_user_agent" --blacklist ".(tif|tiff|ttf|woff|woff2|ico|txt|svg|gif|css|mp3|mp4|etf|eot|eof|otf)" -t 5 -c 5 -d 0 -k 3 -K 5 -m 30 --sitemap --robots -a -r -o "$working_dir/GoSpider" -R -q --no-redirect

    # Combine gospider output into one file
    find "$working_dir/GoSpider" -type f -exec cat {} + | sort -u > "$working_dir/gospider-tmp.txt"
    cat "$working_dir/gospider-tmp.txt" | grep -Eo 'https?://[^ ]+' > "$working_dir/gospider.txt"
    rm -rf "$working_dir/GoSpider" "$working_dir/gospider-tmp.txt"
}

# Function to perform authenticated crawling
perform_authenticated_crawling() {
    echo "[*] Performing authenticated crawling for $target_url..."

    # Run waybackurls
    echo "$target_url" | waybackurls | grep -vE "\.(tif|tiff|ttf|woff|woff2|ico|txt|svg|gif|css|mp3|mp4|etf|eot|eof|otf)$" > "$working_dir/waybackurls.txt"

    # Run katana (depth-first)
    get_user_agent
    get_proxy
    katana -u "$target_url" -r "$resolvers_file" -d 50 -jc -kf -timeout 30 -aff -retry 5 -proxy "$random_proxy" -H "User-Agent: $random_user_agent" -H "Cookie: $cookies" -s depth-first -fs fqdn -dr -ps -pss waybackarchive,commoncrawl,alienvault -ef tif,tiff,ttf,woff,woff2,ico,txt,svg,gif,css,mp3,mp4,etf,eot,eof,otf -mdc 'status_code != 404 && status_code != 301 && status_code != 302' -o "$working_dir/katana-df.txt" -nc -silent

    # Run katana (breadth-first)
    get_user_agent
    get_proxy
    katana -u "$target_url" -r "$resolvers_file" -d 50 -jc -kf -timeout 30 -aff -retry 5 -proxy "$random_proxy" -H "User-Agent: $random_user_agent" -H "Cookie: $cookies" -s breadth-first -fs fqdn -dr -ps -pss waybackarchive,commoncrawl,alienvault -ef tif,tiff,ttf,woff,woff2,ico,txt,svg,gif,css,mp3,mp4,etf,eot,eof,otf -mdc 'status_code != 404 && status_code != 301 && status_code != 302' -o "$working_dir/katana-bf.txt" -nc -silent

    # Run gau
    echo "$target_url" | gau --blacklist tif,tiff,ttf,woff,woff2,ico,txt,svg,gif,css,mp3,mp4,etf,eot,eof,otf --fc 404,301,302 --providers wayback,commoncrawl,otx,urlscan --proxy "$random_proxy" --retries 5 --threads 5 --timeout 30 --o "$working_dir/gau.txt"

    # Run waymore
    waymore -i "$target_url" -mode U -oU "$working_dir/tmp-waymore.txt" -n -fc 404,301,302 -p 5 -r 5 -wrlr 5 -urlr 5

    # Run xnlinkfinder
    get_user_agent
    xnLinkFinder -i "$target_url" -o "$working_dir/xnlinkfinder.txt" -op "$working_dir/xnlinkfinder-params.txt" -sp "$target_url" -sf "$target_domain" -c "$cookies" -d 50 -p 15 -t 30 -uc "$random_user_agent" -insecure -s429 -s403 -sTO -sCE --config /root/xnLinkFinder/config.yml -nb

    # Run hakrawler
    get_user_agent
    get_proxy
    echo "$target_url" | hakrawler -d 50 -dr -h "User-Agent: $random_user_agent" -h "Cookie: $cookies" -insecure -proxy "$random_proxy" -t 5 -timeout 30 | anew -q "$working_dir/hakrawler.txt"

    # Run gospider
    get_user_agent
    gospider -s "$target_url" -p "$random_proxy" --user-agent "$random_user_agent" --cookie "$cookies" --blacklist ".(tif|tiff|ttf|woff|woff2|ico|txt|svg|gif|css|mp3|mp4|etf|eot|eof|otf)" -t 5 -c 5 -d 0 -k 3 -K 5 -m 30 --sitemap --robots -a -r -o "$working_dir/GoSpider" -R -q --no-redirect

    # Combine gospider output into one file
    find "$working_dir/GoSpider" -type f -exec cat {} + | sort -u > "$working_dir/gospider-tmp.txt"
    cat "$working_dir/gospider-tmp.txt" | grep -Eo 'https?://[^ ]+' > "$working_dir/gospider.txt"
    rm -rf "$working_dir/GoSpider" "$working_dir/gospider-tmp.txt"
}

# Function to gather and filter endpoints
gather_and_filter_endpoints() {
    echo "[+] Gathering and Filtering Endpoints for $target_url..."
    cat "$working_dir"/*.txt | sort -u | anew -q "$working_dir/endpoints.txt"
    cat "$working_dir/endpoints.txt" | uro | anew -q "$working_dir/filtered-endpoints.txt"
}

# Function to find new and add endpoints to the database
find_new_endpoints() {
    # Fetch all existing endpoints of the particular target URL from the database
    existing_endpoints=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT url FROM endpoints WHERE url LIKE '$target_url%'")

    # Fetch all new endpoints from the file
    new_endpoints=$(cat "$working_dir/endpoints.txt")

    # Find and insert new endpoints
    for endpoint in $new_endpoints; do
        if ! echo "$existing_endpoints" | grep -qx "$endpoint"; then
            mysql -u "$DB_USER" -D "$DB_NAME" -e "INSERT INTO endpoints (url) VALUES ('$endpoint')"
            # Pendo Track: new_endpoint_discovered
            pendo_track "new_endpoint_discovered" "{\"endpoint_url\":\"${endpoint}\",\"target_url\":\"${target_url}\"}"
            # echo "[+] Inserted new endpoint: $endpoint" | notify -pc "$notify_config_file"
        fi
    done

    # Fetch all existing filtered endpoints of the particular target URL from the database
    existing_filtered_endpoints=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT url FROM filtered_endpoints WHERE url LIKE '$target_url%'")

    # Fetch all new filtered endpoints from the file
    new_filtered_endpoints=$(cat "$working_dir/filtered-endpoints.txt")

    # Find and insert new filtered endpoints
    for filtered_endpoint in $new_filtered_endpoints; do
        if ! echo "$existing_filtered_endpoints" | grep -qx "$filtered_endpoint"; then
            mysql -u "$DB_USER" -D "$DB_NAME" -e "INSERT INTO filtered_endpoints (url) VALUES ('$filtered_endpoint')"
            # echo "[+] Inserted new filtered endpoint: $filtered_endpoint" | notify -pc "$notify_config_file"
        fi
    done
}

# Function to clean up temporary files
clean_up() {
    rm -rf "$working_dir/waybackurls.txt" "$working_dir/katana-df.txt" "$working_dir/katana-hl-df.txt" "$working_dir/katana-bf.txt" "$working_dir/katana-hl-bf.txt" "$working_dir/gau.txt" "$working_dir/waymore.txt" "$working_dir/xnlinkfinder.txt" "$working_dir/xnlinkfinder-params.txt" "$working_dir/hakrawler.txt" "$working_dir/gospider.txt" "$working_dir/endpoints.txt" "$working_dir/filtered-endpoints.txt"
}

# Function to perform crawling based on input
perform_crawling() {
    # Define a function to handle the crawling process
    crawl() {
        update_resolvers
        update_proxies
        
        if [ -n "$cookies" ]; then
            perform_authenticated_crawling
        else
            perform_unauthenticated_crawling
        fi

        gather_and_filter_endpoints
        find_new_endpoints

        # Pendo Track: web_crawling_completed
        local total_eps new_eps filtered_eps is_authenticated
        total_eps=$(wc -l < "$working_dir/endpoints.txt" 2>/dev/null || echo "0")
        new_eps=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM endpoints WHERE url LIKE '${target_url}%'" 2>/dev/null || echo "0")
        filtered_eps=$(wc -l < "$working_dir/filtered-endpoints.txt" 2>/dev/null || echo "0")
        is_authenticated="false"
        [ -n "$cookies" ] && is_authenticated="true"
        pendo_track "web_crawling_completed" "{\"target_url\":\"${target_url}\",\"total_endpoints_found\":\"${total_eps}\",\"new_endpoints_count\":\"${new_eps}\",\"filtered_endpoints_count\":\"${filtered_eps}\",\"authenticated\":\"${is_authenticated}\"}"

        clean_up
    }

    # Check if target_url is provided
    if [ -n "$target_url" ]; then
        # Prompt for cookies only if there's a single target URL
        prompt_authenticated_crawling
        crawl

    # Check if input_file is provided
    elif [ -n "$input_file" ]; then
        while IFS= read -r target_url; do
            crawl
        done < "$input_file"

    # If neither target_url nor input_file is provided
    else
        target_urls=$(fetch_target_urls)
        while IFS= read -r target_url; do
            crawl
        done <<< "$target_urls"
    fi
}

# Main script execution
main() {
    while true; do
        # Display welcome message
        display_welcome

        # Check if required tools and files are installed
        check_tools
        check_files

        # Parse command-line arguments
        parse_arguments "$@"

        # Validate arguments
        # validate_arguments

        # Change directory
        ensure_directory

        # Perform crawling
        perform_crawling

        echo "[*] Web crawling completed."

        # Pendo Track: web_crawling_cycle_completed
        local total_crawled total_new_ep total_filtered_ep
        total_crawled=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(DISTINCT url) FROM endpoints" 2>/dev/null || echo "0")
        total_new_ep=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM endpoints" 2>/dev/null || echo "0")
        total_filtered_ep=$(mysql -u "$DB_USER" -D "$DB_NAME" -N -B -se "SELECT COUNT(*) FROM filtered_endpoints" 2>/dev/null || echo "0")
        pendo_track "web_crawling_cycle_completed" "{\"total_urls_crawled\":\"${total_crawled}\",\"total_new_endpoints\":\"${total_new_ep}\",\"total_filtered_endpoints\":\"${total_filtered_ep}\"}"

        sleep $((3600 * 12))  # Sleep for 12 hours
    done
}

# Run the main function
main "$@"