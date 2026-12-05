#!/bin/sh
#: Name:        create_record.sh
#: Purpose:     Creates a new DNS zone or DNS record on Linode via REST API v4.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       create_record.sh <domain_id|zone> <json_payload>
#:              create_record.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target Linode domain ID, or literal "zone" to create a new master zone
#:              $2         [Required] JSON payload defining the DNS zone or record attributes
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - External binaries: cat, echo, grep, cut, sed, curl, jq
#:              Exit Codes:
#:              0          DNS zone or record created cleanly
#:              1          Missing /home/homedir.dat, missing arguments, missing TOKEN, or API/network failure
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
	"${ECHO}" "Error: Domain ID (or 'zone') and JSON payload arguments are required." >&2
	"${ECHO}" "Usage: $0 <domain_id|zone> <json_payload>" >&2
	exit 1
fi

domain_id="${1}"
json_payload="${2}"

api_host="https://api.linode.com"
api_path="v4/domains"

if [ "${domain_id}" = "zone" ]
then
	endpoint="${api_host}/${api_path}"
else
	endpoint="${api_host}/${api_path}/${domain_id}/records"
fi

set +e
TOKEN="$("${extract_config_value_script}" 'TOKEN')"
set -e

if [ -z "${TOKEN}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variables (TOKEN)." >&2
	exit 1
fi

set +e
RESPONSE="$(${ECHO} "Authorization: Bearer ${TOKEN}" | ${CURL} -H @- -sS -X POST -H "Content-Type: application/json" -d "${json_payload}" "${endpoint}" -w "\nHTTP_STATUS:%{http_code}" 2>&1)"
CURL_EXIT="$?"
set -e

if [ "${CURL_EXIT}" -ne 0 ]
then
	"${ECHO}" "Error: curl transport failed with exit code ${CURL_EXIT}: ${RESPONSE}" >&2
	exit 1
fi

HTTP_CODE="$(${ECHO} "${RESPONSE}" | ${GREP} '^HTTP_STATUS:' | "${CUT}" -d':' -f2)"
RESPONSE_BODY="$(${ECHO} "${RESPONSE}" | ${SED} '/^HTTP_STATUS:/d')"

case "${HTTP_CODE}" in
	200|201)
		"${ECHO}" "${RESPONSE_BODY}" | "${JQ}" '.'
		exit 0
		;;
	400)
		"${ECHO}" "Error 400: Bad Request. Check JSON payload syntax or schema." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	401)
		"${ECHO}" "Error 401: Unauthorized. Your authentication TOKEN is invalid or has expired." >&2
		exit 1
		;;
	403)
		"${ECHO}" "Error 403: Forbidden. Token lacks permissions for this DNS operation." >&2
		exit 1
		;;
	404)
		"${ECHO}" "Error 404: Not Found. Target Linode domain does not exist." >&2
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
