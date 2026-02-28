#!/bin/bash

########################
##### CORS Scanner #####
########################

# CORScanner
corscanner -i 200-urls.txt -v -t 100 -o corscanner.txt

# Nuclei
nulcei -l 200-urls.txt -t /root/cent-nuclei-templates -tags cors -o nuclei-cors.txt -silent