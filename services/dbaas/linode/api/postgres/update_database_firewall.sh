#!/bin/sh
#: Name:        update_database_firewall.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (update_database_firewall.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       update_database_firewall.sh [options]
#:              update_database_firewall.sh [-h|--help]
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
############################################################################
set -e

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
	echo "Application root configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"

if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: database_id and allow_list are required." >&2
	"${ECHO}" "Usage: $0 <database_id> <allow_list>" >&2
	exit 1
fi

database_id="${1}"
allow_list="${2}"

set +e
TOKEN="$("${extract_config_value_script}" 'TOKEN')"
set -e

if [ -z "${TOKEN}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variables (TOKEN)." >&2
	exit 1
fi

# Construct a valid JSON payload {"allow_list": [...]} safely using jq
if "${PRINTF}" '%s' "${allow_list}" | "${JQ}" -e . >/dev/null 2>&1
then
	if "${PRINTF}" '%s' "${allow_list}" | "${JQ}" -e 'type == "array"' >/dev/null 2>&1
	then
		JSON_PAYLOAD="$(${PRINTF} '%s' "${allow_list}" | "${JQ}" -c '{allow_list: .}')"
	else
		JSON_PAYLOAD="$(${PRINTF} '%s' "${allow_list}" | "${JQ}" -c '.')"
	fi
else
	# Strip any legacy --allow_list flags and convert space-delimited CIDRs to a JSON array
	CLEAN_IPS="$(${PRINTF} '%s' "${allow_list}" | "${SED}" 's/--allow_list//g' | "${TR}" -s ' ' '\n' | "${GREP}" -v '^$')"
	JSON_PAYLOAD="$(${PRINTF} '%s\n' "${CLEAN_IPS}" | "${JQ}" -R -s -c 'split("\n") | map(select(length > 0)) | {allow_list: .}')"
fi

if [ -z "${JSON_PAYLOAD}" ]
then
	"${ECHO}" "Error: Failed to construct valid JSON allow_list payload." >&2
	exit 1
fi

set +e
# Safely route authorized PUT actions via curl stdin config (-K -) to prevent token exposure in process trees
RESPONSE=$("${PRINTF}" 'header = "Authorization: Bearer %s"\n' "${TOKEN}" | "${CURL}" -K - -s -X PUT -H "Content-Type: application/json" -d "${JSON_PAYLOAD}" "https://api.linode.com/v4/databases/postgresql/instances/${database_id}" -w "\nHTTP_STATUS:%{http_code}")
set -e

unset TOKEN

# Extract the HTTP status code (e.g., 200, 404, 401) using strict POSIX filtering
HTTP_CODE=$("${ECHO}" "$RESPONSE" | "${GREP}" "HTTP_STATUS:" | "${CUT}" -d':' -f2)

# Extract the raw JSON response body by dropping the status delimiter line
RESPONSE_BODY=$("${ECHO}" "$RESPONSE" | "${SED}" '/HTTP_STATUS:/d')

# Evaluate the API response code using strict POSIX structural matching
case "${HTTP_CODE}" in
	200)
		"${ECHO}" "Success: Linode Database PostgreSQL Update for ${database_id} applied correctly."
		exit 0
		;;
	400)
		"${ECHO}" "Error 400: Bad Request. Check allow_list CIDR syntax or endpoint schema." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	401)
		"${ECHO}" "Error 401: Unauthorized. Your authentication TOKEN is invalid or has expired." >&2
		exit 1
		;;
	403)
		"${ECHO}" "Error 403: Forbidden. Token lacks read_write permissions for managed databases." >&2
		exit 1
		;;
	404)
		"${ECHO}" "Error 404: Not Found. Linode PostgreSQL database ${database_id} does not exist." >&2
		exit 1
		;;
	429)
		"${ECHO}" "Error 429: Rate Limit Exceeded. Back off request frequency." >&2
		exit 1
		;;
	5*)
		"${ECHO}" "Error ${HTTP_CODE}: Linode Gateway or Remote Server Exception." >&2
		exit 1
		;;
	*)
		"${ECHO}" "Error ${HTTP_CODE}: Remote endpoint refused connection or threw an unexpected code." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
esac

exit 0
