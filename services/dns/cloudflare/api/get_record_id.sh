#!/bin/sh
#: Name:        get_record_id.sh
#: Purpose:     Resolves the unique Cloudflare DNS record ID matching an FQDN and IP via REST API v4.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       get_record_id.sh <website_url> <ip>
#:              get_record_id.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target Fully Qualified Domain Name (e.g., "://domain.com")
#:              $2         [Required] Target IPv4/IPv6 address to match against DNS records
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/dns/GetZoneID.sh
#:              - External binaries: cat, echo, printf, grep, cut, sed, tr, curl, jq
#:              Exit Codes:
#:              0          Matching Cloudflare DNS record ID(s) printed to stdout
#:              1          Missing /home/homedir.dat, missing arguments, missing zone/record, or API failure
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
get_zone_id_script="${HOME}/services/dns/GetZoneID.sh"

# Input validation
if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: website_url and ip parameters are required." >&2
	"${ECHO}" "Usage: $0 <website_url> <ip>" >&2
	exit 1
fi

# Strip any accidental whitespace/newlines from parameters to prevent curl exit code 3
website_url="$(printf '%s' "${1}" | "${TR}" -d '[:space:]')"
ip="$(printf '%s' "${2}" | "${TR}" -d '[:space:]')"

if [ -z "${website_url}" ] || [ -z "${ip}" ]
then
	"${ECHO}" "Error: website_url or ip is empty after whitespace removal." >&2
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

zone_name="$(printf '%s\n' "${website_url}" | "${CUT}" -d'.' -f2-)"

set +e
zone_id="$("${get_zone_id_script}" "${zone_name}")"
ZONE_EXIT="$?"
set -e

zone_id="$(printf '%s' "${zone_id}" | "${TR}" -d '[:space:]')"

if [ "${ZONE_EXIT}" -ne 0 ] || [ -z "${zone_id}" ]
then
	"${ECHO}" "Error: Failed to get zone_id for domain ${zone_name} from DNS system." >&2
	exit 1
fi

API_URL="https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records?type=A&name=${website_url}&content=${ip}"

# Build authentication headers via stdin and execute request
set +e
case "${DNS_SECURITY_KEY}" in
	*::*)
		api_token="${DNS_SECURITY_KEY#*:::}"
		RESPONSE="$(printf 'Authorization: Bearer %s\n' "${api_token}" | "${CURL}" -H @- -sS -G --data-urlencode "type=A" --data-urlencode "name=${website_url}" --data-urlencode "content=${ip}" -w "\nHTTP_STATUS:%{http_code}" "${API_URL}" -H "Content-Type: application/json" 2>&1)"
		;;
	*)
		RESPONSE="$(printf 'X-Auth-Email: %s\nX-Auth-Key: %s\n' "${DNS_USERNAME}" "${DNS_SECURITY_KEY}" | "${CURL}" -H @- -sS -G --data-urlencode "type=A" --data-urlencode "name=${website_url}" --data-urlencode "content=${ip}" -w "\nHTTP_STATUS:%{http_code}" "${API_URL}" -H "Content-Type: application/json" 2>&1)"
		;;
esac
CURL_EXIT="$?"
set -e

if [ "${CURL_EXIT}" -ne 0 ]
then
	"${ECHO}" "Error: curl failed with exit code ${CURL_EXIT} while fetching record IDs for ${website_url} (${ip})." >&2
	"${ECHO}" "Detail: ${RESPONSE}" >&2
	exit 1
fi

# Extract HTTP status code and response body using strict POSIX filtering
HTTP_CODE="$(printf '%s\n' "${RESPONSE}" | "${GREP}" '^HTTP_STATUS:' | "${CUT}" -d':' -f2)"
RESPONSE_BODY="$(printf '%s\n' "${RESPONSE}" | "${SED}" '/^HTTP_STATUS:/d')"

# Evaluate the API response code
case "${HTTP_CODE}" in
	200|201)
		record_ids="$(printf '%s\n' "${RESPONSE_BODY}" | "${JQ}" -r '.result[].id // empty')"
		if [ -z "${record_ids}" ]
		then
			"${ECHO}" "Error: No active A-records found matching name '${website_url}' and IP '${ip}' inside zone '${zone_id}'." >&2
			exit 1
		fi
		printf '%s\n' "${record_ids}"
		exit 0
		;;
	400)
		"${ECHO}" "Error 400: Bad Request. Check website_url (${website_url}), ip (${ip}), or zone_id (${zone_id}) parameters." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	401)
		"${ECHO}" "Error 401: Unauthorized. Your Cloudflare API token or credentials are invalid." >&2
		exit 1
		;;
	403)
		"${ECHO}" "Error 403: Forbidden. Credentials lack permission to list DNS records for this zone." >&2
		exit 1
		;;
	404)
		"${ECHO}" "Error 404: Not Found. Verify that zone_id (${zone_id}) exists." >&2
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
