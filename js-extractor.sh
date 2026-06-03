#!/bin/bash

########################################
##### JavaScript Secrets Extractor #####
########################################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "JavaScript Secrets Extractor" | lolcat -p 1

# Display usage information
display_usage() {
    echo "Usage: js-extractor.sh [-i <input_file>] [-o <output_directory>]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing JavaScript URLs"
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
output_directory="."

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

# Check if input_file is provided
if [ -z "$input_file" ]; then
    echo "Error: Input file not provided. Exiting script."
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

# Create a temporary directory to store extracted secrets
temp_dir=$(mktemp -d)

# Extract endpoints from JavaScript URLs
echo "Extracting endpoints from JavaScript URLs..."
declare -a endpoints_array
while IFS= read -r js_url; do
    # Check if the URL ends with .js extension
    if [[ "$js_url" != *.js ]]; then
        echo "Skipping URL '$js_url': Not a JavaScript file."
        continue
    fi

    # Extract the base URL from the JavaScript URL
    base_url=$(echo "$js_url" | sed 's|\(https\?://[^/]*\)/.*|\1|')

    # Retrieve the JavaScript file and extract endpoints
    curl_output=$(curl -s "$js_url")
    if [ $? -ne 0 ]; then
        echo "Failed to retrieve JavaScript file from '$js_url'. Skipping."
        continue
    fi

    endpoints=$(echo "$curl_output" | grep -oh "\"\/[a-zA-Z0-9_/?=&]*\"" | sed -e 's/^"//' -e 's/"$//' -e "s|^|$base_url|")

    # Add extracted endpoints to the endpoints array
    endpoints_array+=("$endpoints")
done < "$input_file"

echo "Extracting endpoints from JavaScript URLs using jsluice..."
# iteriation per one line in a file
jsluice urls -c 5 -i -S | anew "$temp_dir/jsluice.txt"

echo "Extracting endpoints from JavaScript URLs using authenticated jsluice..."
# iteriation per one line in a file
jsluice urls -C "cookies" -c 5 -i -S | anew "$temp_dir/jsluice2.txt"

# Combine all endpoints into a single file
echo "${endpoints_array[@]}" > "$temp_dir/js-endpoints.txt"

# Pendo Track: javascript_endpoints_extracted
js_input_count=$(wc -l < "$input_file" 2>/dev/null || echo "0")
js_ep_count=$(wc -w <<< "${endpoints_array[@]}" 2>/dev/null || echo "0")
pendo_track "javascript_endpoints_extracted" "{\"input_js_files_count\":\"${js_input_count}\",\"total_endpoints_extracted\":\"${js_ep_count}\"}"

# Extract secrets from JavaScript URLs
echo "Extracting secrets from JavaScript URLs..."
while IFS= read -r js_url; do
    curl_output=$(curl -s "$js_url")
    if [ $? -ne 0 ]; then
        echo "Failed to retrieve JavaScript file from '$js_url'. Skipping."
        continue
    fi

    secrets=$(echo "$curl_output" | grep -E "aws_access_key|aws_secret_key|api key|passwd|pwd|heroku|slack|firebase|swagger|aws key|password|ftp password|jdbc|db|sql|secret jet|config|admin|pwd|json|gcp|htaccess|.env|ssh key|.git|access key|secret token|oauth_token|oauth_token_secret|api.googlemaps AIza|apidocs|apikey|apiSecret|app_debug|app_id|app_key|app_log_level|app_secret|appkey|appkeysecret|application_key|appsecret|appspot|auth_token|authorizationToken|authsecret|b2_app_key|bashrc password|bintray_apikey|bintray_gpg_password|bintray_key|bintraykey|bluemix_api_key|bluemix_pass|browserstack_access_key|bucket_password|bucketeer_aws_access_key_id|bucketeer_aws_secret_access_key|built_branch_deploy_key|bx_password|cache_driver|cache_s3_secret_key|cattle_access_key|cattle_secret_key|certificate_password|ci_deploy_password|client_secret|client_zpk_secret_key|clojars_password|cloud_api_key|cloud_watch_aws_access_key|cloudant_password|cloudflare_api_key|cloudflare_auth_key|cloudinary_api_secret|cloudinary_name|codecov_token|config|conn.login|connectionstring|consumer_key|consumer_secret|credentials|cypress_record_key|database_password|database_schema_test|datadog_api_key|datadog_app_key|db_password|db_server|db_username|dbpasswd|dbpassword|dbuser|deploy_password|digitalocean_ssh_key_body|digitalocean_ssh_key_ids|docker_hub_password|docker_key|docker_pass|docker_passwd|docker_password|dockerhub_password|dockerhubpassword|dot-files|dotfiles|droplet_travis_password|dynamoaccesskeyid|dynamosecretaccesskey|elastica_host|elastica_port|elasticsearch_password|encryption_key|encryption_password|env.heroku_api_key|env.sonatype_password|eureka.awssecretkey)[a-z0-9_ .\-,]{0,25})(=|>|:=|\|\|:|<=|=>|:).{0,5}'\"['\"]")
    if [ -n "$secrets" ]; then
        echo "=== Secrets Found in: $js_url ===" >> "$temp_dir/js-secrets.txt"
        secrets_count=$(echo "$secrets" | wc -l)
        echo "$secrets" | while IFS= read -r secret; do
            echo "[Secret Found] $secret in $js_url" >> "$temp_dir/js-secrets.txt"
        done
        # Pendo Track: javascript_secrets_extracted
        pendo_track "javascript_secrets_extracted" "{\"js_url\":\"${js_url}\",\"secrets_count\":\"${secrets_count}\"}"
    fi
done < "$input_file"

# Search for exposures in the JavaScript file using Nuclei
echo "Searching for exposures in JavaScript files using Nuclei..."
nuclei -l "$input_file" -t ~/cent-nuclei-templates -tags js,javascript,exposure,token -o "$temp_dir/js-nuclei.txt" -ss host-spray -c 30 -bs 40 -rl 120 -silent

# Pendo Track: nuclei_exposure_scan_completed
nuclei_input_count=$(wc -l < "$input_file" 2>/dev/null || echo "0")
nuclei_exposures=$(wc -l < "$temp_dir/js-nuclei.txt" 2>/dev/null || echo "0")
pendo_track "nuclei_exposure_scan_completed" "{\"input_js_files_count\":\"${nuclei_input_count}\",\"exposures_found\":\"${nuclei_exposures}\",\"template_tags_used\":\"js,javascript,exposure,token\"}"

# Search for exposures in the JavaScript file using Mantra
echo "Searching for exposures in JavaScript files using Mantra..."
cat "$input_file" | mantra -d -s > "$temp_dir/js-mantra.txt"

# Search for exposures in the JavaScript file using nipejs
echo "Searching for exposures in JavaScript files using nipejs..."
nipejs -u "$input_file" -s | anew "$temp_dir/js-nipejs.txt"

# Move temporary directory contents to the output directory
mv "$temp_dir"/* "$output_directory/"

# Remove the temporary directory
rmdir "$temp_dir"

# Output completion message
echo "JavaScript secrets and exposures extraction completed. Results saved in:" 
echo "$output_directory/js-endpoints.txt" 
echo "$output_directory/js-secrets.txt" 
echo "$output_directory/js-nuclei.txt"
echo "$output_directory/js-mantra.txt."
