#!/bin/bash

######################################
##### Sensitive Document Scanner #####
######################################

# Source Pendo tracking utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/pendo-track.sh"

# Display welcome message
figlet -f mini "Sensitive Document Scanner" | lolcat -p 1

# Display usage information
display_usage() {
    echo "Usage: $0 [-i <input_file>] [-o <output_directory>] [--pdf] [--word] [--excel]"
    echo "Options:"
    echo "  -i <input_file>        Specify the input file containing URLs"
    echo "  -o <output_directory>  Specify the output directory (default is current directory)"
    echo "  --pdf                  Scan PDF files"
    echo "  --word                 Scan Word files (doc and docx)"
    echo "  --excel                Scan Excel files (xls and xlsx)"
    echo "  -h                     Display this help message"
}

# Check if no arguments are provided
if [ $# -eq 0 ]; then
    display_usage
    exit 1
fi

# Initialize flags for file types
scan_pdf=false
scan_word=false
scan_excel=false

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

# Parse long options
for arg in "$@"; do
    case $arg in
        --pdf)
            scan_pdf=true
            shift
            ;;
        --word)
            scan_word=true
            shift
            ;;
        --excel)
            scan_excel=true
            shift
            ;;
        *)
            echo "Invalid option: $arg" >&2
            display_usage
            exit 1
            ;;
    esac
done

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

# Define sensitive keywords
keywords=("Internal use only" "Confidential" "Proprietary" "Restricted" "Private" "Do not distribute" "For your eyes only" "Sensitive" "Not for public release" "Classified" "Confidential and proprietary" "For internal use only" "Highly confidential" "Privileged and confidential" "Strictly confidential" "Not for circulation" "Private and confidential" "Confidential information" "Highly restricted" "Not to be disclosed" "Confidential and sensitive" "Restricted access" "Private information" "Proprietary information" "Privileged information" "Highly sensitive" "Confidential and privileged" "Not to be shared" "Confidential and restricted" "Highly confidential and sensitive" "Eyes only" "Need to know" "Limited distribution" "Controlled access" "Secure information" "Protected data" "High clearance" "Top secret" "Ultra confidential" "Extremely sensitive" "Not for external use" "Internal circulation only" "Confidential disclosure" "Restricted knowledge" "Secure communication" "Protected communication" "Confidential memo" "Internal use restriction" "Sensitive information only" "Authorized personnel only")

# Function to scan PDF files
scan_pdf() {
    local input_file="$1"
    local output_dir="$2"

    # Check if the input file exists
    if [ ! -f "$input_file" ]; then
        echo "Input file $input_file not found."
        exit 1
    fi

    # Scanning PDF files
    echo "Scanning PDF files..."

    # Download the PDF content
    while IFS= read -r url; do
        content=$(curl -s "$url" | pdftotext -q - -)
        # Initialize a flag to indicate whether any keyword is found
        found=false
        # Loop through each keyword
        for keyword in "${keywords[@]}"; do
            # Search for the keyword in the PDF content
            if echo "$content" | grep -Eaiq "$keyword"; then
                # Save the URL to the output file
                echo "[Sensitive file found] at $url" >> "$output_dir/pdf-secret.txt"
                # Pendo Track: sensitive_document_found
                pendo_track "sensitive_document_found" "{\"document_url\":\"${url}\",\"document_type\":\"pdf\",\"matched_keyword\":\"${keyword}\"}"
                # Set the flag to true
                found=true
                # Break the loop after finding the first match
                break
            fi
        done
    done < "$input_file"
}

# Function to scan Word documents (doc and docx)
scan_word() {
    local input_file="$1"
    local output_dir="$2"

    # Check if the input file exists
    if [ ! -f "$input_file" ]; then
        echo "Input file $input_file not found."
        exit 1
    fi

    # Scanning Word documents
    echo "Scanning Word documents..."

    # Download the documents and convert to text
    while IFS= read -r url; do
        # Download the document
        curl -s "$url" > "temp.doc"

        # Check if the document is a .doc file
        if [[ "$url" =~ \.doc$ ]]; then
            # Convert .doc to plain text
            catdoc "temp.doc" > "temp.txt"
        fi

        # Check if the document is a .docx file
        if [[ "$url" =~ \.docx$ ]]; then
            # Convert .docx to plain text
            docx2txt "temp.doc" "temp.txt"
        fi

        # Read the text content of the document
        content=$(cat "temp.txt")

        # Initialize a flag to indicate whether any keyword is found
        found=false

        # Loop through each keyword
        for keyword in "${keywords[@]}"; do
            # Search for the keyword in the document content
            if echo "$content" | grep -Eaiq "$keyword"; then
                # Save the URL to the output file
                echo "[Sensitive file found] at $url" >> "$output_dir/doc-secret.txt"
                # Pendo Track: sensitive_document_found
                pendo_track "sensitive_document_found" "{\"document_url\":\"${url}\",\"document_type\":\"word\",\"matched_keyword\":\"${keyword}\"}"
                # Set the flag to true
                found=true
                # Break the loop after finding the first match
                break
            fi
        done

        # Remove temporary files
        rm "temp.doc" "temp.txt"
    done < "$input_file"
}

# Function to scan Excel files (xls and xlsx)
scan_excel() {
    local input_file="$1"
    local output_dir="$2"

    # Check if the input file exists
    if [ ! -f "$input_file" ]; then
        echo "Input file $input_file not found."
        exit 1
    fi

    # Scanning Excel files
    echo "Scanning Excel files..."

    # Download the documents and convert to CSV
    while IFS= read -r url; do
        # Download the document
        curl -s "$url" > "temp"

        # Check if the document is a .xls file
        if [[ "$url" =~ \.xls$ ]]; then
            # Convert .xls to CSV
            xls2csv "temp" > "temp.csv"
        fi

        # Check if the document is a .xlsx file
        if [[ "$url" =~ \.xlsx$ ]]; then
            # Convert .xlsx to CSV
            xlsx2csv "temp" > "temp.csv"
        fi

        # Read the text content of the CSV
        content=$(cat "temp.csv")

        # Initialize a flag to indicate whether any keyword is found
        found=false

        # Loop through each keyword
        for keyword in "${keywords[@]}"; do
            # Search for the keyword in the CSV content
            if echo "$content" | grep -Eaiq "$keyword"; then
                # Save the URL to the output file
                echo "[Sensitive file found] at $url" >> "$output_dir/xls-secret.txt"
                # Pendo Track: sensitive_document_found
                pendo_track "sensitive_document_found" "{\"document_url\":\"${url}\",\"document_type\":\"excel\",\"matched_keyword\":\"${keyword}\"}"
                # Set the flag to true
                found=true
                # Break the loop after finding the first match
                break
            fi
        done

        # Remove temporary files
        rm "temp" "temp.csv"
    done < "$input_file"
}

# Run the appropriate scans based on user options
if [ "$scan_pdf" = true ]; then
    echo "Running PDF scanning..."
    scan_pdf "$input_file" "$output_directory"
fi

if [ "$scan_word" = true ]; then
    echo "Running Word document scanning..."
    scan_word "$input_file" "$output_directory"
fi

if [ "$scan_excel" = true ]; then
    echo "Running Excel file scanning..."
    scan_excel "$input_file" "$output_directory"
fi

if [ "$scan_pdf" = false ] && [ "$scan_word" = false ] && [ "$scan_excel" = false ]; then
    echo "No scan type selected. Exiting."
    display_usage
    exit 1
fi

# Pendo Track: sensitive_document_scan_completed
docs_scanned=$(wc -l < "$input_file" 2>/dev/null || echo "0")
sensitive_pdfs=$(wc -l < "$output_directory/pdf-secret.txt" 2>/dev/null || echo "0")
sensitive_docs=$(wc -l < "$output_directory/doc-secret.txt" 2>/dev/null || echo "0")
sensitive_xls=$(wc -l < "$output_directory/xls-secret.txt" 2>/dev/null || echo "0")
doc_types=""
[ "$scan_pdf" = true ] && doc_types="pdf"
[ "$scan_word" = true ] && doc_types="${doc_types:+${doc_types},}word"
[ "$scan_excel" = true ] && doc_types="${doc_types:+${doc_types},}excel"
pendo_track "sensitive_document_scan_completed" "{\"documents_scanned_count\":\"${docs_scanned}\",\"sensitive_pdfs_found\":\"${sensitive_pdfs}\",\"sensitive_docs_found\":\"${sensitive_docs}\",\"sensitive_xls_found\":\"${sensitive_xls}\",\"document_types_scanned\":\"${doc_types}\"}"

echo "File scanning completed. Results saved in the specified output directory."
