#!/bin/sh
#: Name:        get_zone_id.sh
#: Purpose:     Resolves the unique Cloudflare DNS zone ID for a domain name via REST API v4.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       get_zone_id.sh <zone_name>
#:              get_zone_id.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target DNS zone domain name (e.g., "domain.com")
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - External binaries: cat, echo, printf, grep, cut, sed, tr, curl, jq
#:              Exit Codes:
#:              0          Matching Cloudflare DNS zone ID printed to stdout
#:              1          Missing /home/homedir.dat, missing arguments, missing zone, or API failure
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
####################################################################################
set -e

# Resolve HOME baseline layout securely
if [ -r /home/homedir.dat ]
then
	HOME="$(cat /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

else
	"${ECHO}" "Application framework configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"

# Input validation
if [ -z "${1}" ]
then
	"${ECHO}" "Error: zone_name parameter is required." >&2
	"${ECHO}" "Usage: $0 <zone_name>" >&2
	exit 1
fi

# Strip any accidental whitespace/newlines from zone_name to prevent curl exit code 3
zone_name="$(printf '%s' "${1}" | "${TR}" -d '[:space:]')"

if [ -z "${zone_name}" ]
then
	"${ECHO}" "Error: zone_name is empty after whitespace removal." >&2
	exit 1
fi

set +e
DNS_USERNAME="$("${extract_config_value_script}" 'DNSUSERNAME')"
DNS_SECURITY_KEY="$("${extract_config_value_script}" 'DNSSECURITYKEY')"
set -e

if [ -z "${DNS_SECURITY_KEY}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variable (DNSSECURITYKEY)." >&2
	exit 1
fi

API_URL="https://api.cloudflare.com/client/v4/zones?name=${zone_name}"

# Build authentication headers via stdin and execute request
set +e
case "${DNS_SECURITY_KEY}" in
	*::*)
		api_token="${DNS_SECURITY_KEY#*:::}"
		RESPONSE="$(printf 'Authorization: Bearer %s\n' "${api_token}" | "${CURL}" -H @- -sS -G --data-urlencode "name=${zone_name}" -w "\nHTTP_STATUS:%{http_code}" "${API_URL}" -H "Content-Type: application/json" 2>&1)"
		;;
	*)
		RESPONSE="$(printf 'X-Auth-Email: %s\nX-Auth-Key: %s\n' "${DNS_USERNAME}" "${DNS_SECURITY_KEY}" | "${CURL}" -H @- -sS -G --data-urlencode "name=${zone_name}" -w "\nHTTP_STATUS:%{http_code}" "${API_URL}" -H "Content-Type: application/json" 2>&1)"
		;;
esac
CURL_EXIT="$?"
set -e

if [ "${CURL_EXIT}" -ne 0 ]
then
	"${ECHO}" "Error: curl failed with exit code ${CURL_EXIT} while querying zone ID for ${zone_name}." >&2
	"${ECHO}" "Detail: ${RESPONSE}" >&2
	exit 1
fi

# Extract HTTP status code and response body using strict POSIX filtering
HTTP_CODE="$(printf '%s\n' "${RESPONSE}" | "${GREP}" '^HTTP_STATUS:' | "${CUT}" -d':' -f2)"
RESPONSE_BODY="$(printf '%s\n' "${RESPONSE}" | "${SED}" '/^HTTP_STATUS:/d')"

# Evaluate the API response code
case "${HTTP_CODE}" in
	200|201)
		zone_id="$(printf '%s\n' "${RESPONSE_BODY}" | "${JQ}" -r '.result[].id // empty')"
		if [ -z "${zone_id}" ]
		then
			"${ECHO}" "Error: No active zones found matching name '${zone_name}' in the DNS system." >&2
			exit 1
		fi
		printf '%s\n' "${zone_id}"
		exit 0
		;;
	400)
		"${ECHO}" "Error 400: Bad Request. Check zone_name (${zone_name}) parameter syntax." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	401)
		"${ECHO}" "Error 401: Unauthorized. Your Cloudflare API token or credentials are invalid." >&2
		exit 1
		;;
	403)
		"${ECHO}" "Error 403: Forbidden. Credentials lack permission to list zones." >&2
		exit 1
		;;
	404)
		"${ECHO}" "Error 404: Not Found. The requested Cloudflare API endpoint could not be found." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	429)
		"${ECHO}" "Error 429: Rate Limit Exceeded. Back off request frequency." >&2
		exit 1
		;;
	5*)
		"${ECHO}" "Error ${HTTP_CODE}: Cloudflare API or Upstream Server Exception." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	*)
		"${ECHO}" "Error ${HTTP_CODE:-UNKNOWN}: Unexpected response from Cloudflare API." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
esac
